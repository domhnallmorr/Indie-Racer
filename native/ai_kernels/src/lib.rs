use godot::prelude::*;
use std::collections::VecDeque;

struct IndyAiExtension;
#[gdextension]
unsafe impl ExtensionLibrary for IndyAiExtension {}

fn smoothstep(from: f64, to: f64, value: f64) -> f64 {
    let x = ((value - from) / (to - from)).clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

fn lerp(from: f64, to: f64, weight: f64) -> f64 {
    from + (to - from) * weight
}

// Godot's standard build uses f32 vectors and f64 script scalars. Keep that
// boundary, operation order and zero-vector behaviour; do not enable fast math.
fn dot(a: Vector3, b: Vector3) -> f64 {
    (a.x * b.x + a.y * b.y + a.z * b.z) as f64
}

fn normalized(v: Vector3) -> Vector3 {
    let squared = (v.x * v.x + v.y * v.y) + v.z * v.z;
    if squared == 0.0 {
        return Vector3::ZERO;
    }
    let length = squared.sqrt();
    Vector3::new(v.x / length, v.y / length, v.z / length)
}

fn wake_strength(
    follower_origin: Vector3,
    follower_forward: Vector3,
    follower_speed: f64,
    leader: &[Vector3],
    leader_speed: f64,
    dirty_air: bool,
) -> f64 {
    let speed_factor = smoothstep(20.0, 45.0, follower_speed.min(leader_speed));
    if speed_factor <= 0.0 {
        return 0.0;
    }
    let forward = -normalized(leader[3]);
    let alignment = dot(follower_forward, forward);
    if alignment <= 0.85 {
        return 0.0;
    }
    let offset = follower_origin - leader[0];
    let behind = -dot(offset, forward);
    if behind <= if dirty_air { 0.0 } else { 4.5 } || behind >= 75.0 {
        return 0.0;
    }
    let lateral = dot(offset, normalized(leader[1])).abs();
    let height = dot(offset, normalized(leader[2])).abs();
    let half_width = 1.6 + behind * 0.015;
    let release = 1.0 - smoothstep(10.0, 75.0, behind);
    let longitudinal = if dirty_air {
        release
    } else {
        smoothstep(4.5, 7.0, behind) * release
    };
    longitudinal
        * (1.0 - smoothstep(0.0, half_width, lateral))
        * (1.0 - smoothstep(1.0, 3.0, height))
        * smoothstep(0.85, 0.98, alignment)
        * speed_factor
}

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct IndyAiKernels {}

#[godot_api]
impl IndyAiKernels {
    /// One native call for the complete live candidate set, never one per pair.
    /// Each leader occupies four vectors: origin and the x/y/z basis columns.
    #[func]
    #[allow(clippy::too_many_arguments)] // Typed FFI inputs avoid per-query dictionaries.
    fn sample_slipstream(
        &self,
        origin: Vector3,
        basis_z: Vector3,
        speed: f64,
        leaders: PackedVector3Array,
        speeds: PackedFloat64Array,
        leader_count: i64,
        dirty_air: bool,
    ) -> f64 {
        let vectors = leaders.as_slice();
        let speeds = speeds.as_slice();
        if leader_count < 0
            || leader_count as usize > speeds.len()
            || vectors.len() < leader_count as usize * 4
            || speed <= 20.0
        {
            return 0.0;
        }
        let forward = -normalized(basis_z);
        vectors[..leader_count as usize * 4]
            .chunks_exact(4)
            .zip(speeds)
            .fold(0.0_f64, |strongest, (leader, &leader_speed)| {
                strongest.max(wake_strength(
                    origin,
                    forward,
                    speed,
                    leader,
                    leader_speed,
                    dirty_air,
                ))
            })
    }
}

/// Per-source history and projection; controllers retain eligibility/cadence.
#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct IndyDirtyAirTrail {
    points: VecDeque<(Transform3D, f64)>,
    last_pose: Transform3D,
    last_frame: i64,
    track: i64,
}

#[godot_api]
impl IndyDirtyAirTrail {
    #[func]
    fn record(&mut self, pose: Transform3D, frame: i64, hz: f64, speed: f64, track: i64) {
        if !self.points.is_empty() {
            let seconds = (frame - self.last_frame) as f64 / hz.max(1.0);
            let maximum_step = 10.0_f64.max(speed * seconds.max(0.0) * 3.0 + 5.0);
            if !(0.0..=0.5).contains(&seconds)
                || self.track != track
                || pose.origin.distance_to(self.last_pose.origin) as f64 > maximum_step
            {
                self.points.clear();
            }
        }
        if let Some(&(previous, distance)) = self.points.back() {
            let step = pose.origin.distance_to(previous.origin) as f64;
            if step >= 1.5 {
                let total = distance + step;
                self.points.push_back((pose, total));
                while self.points.len() > 2 && total - self.points[1].1 > 90.0 {
                    self.points.pop_front();
                }
            }
        } else {
            self.points.push_back((pose, 0.0));
        }
        self.last_pose = pose;
        self.last_frame = frame;
        self.track = track;
    }

    #[func]
    fn sample_count(&self) -> i64 {
        self.points.len() as i64
    }

    #[func]
    fn source_pose(&self, current: Transform3D, follower: Vector3) -> Transform3D {
        if self.points.len() < 2 {
            return current;
        }
        let &(tail, distance) = self.points.back().unwrap();
        let total = distance + current.origin.distance_to(tail.origin) as f64;
        let mut best = f64::INFINITY;
        let mut selected = None;
        for (i, &(a, distance)) in self.points.iter().enumerate() {
            let b = self.points.get(i + 1).map_or(current, |p| p.0);
            let segment = b.origin - a.origin;
            let length = segment.length() as f64;
            if length < 0.001 {
                continue;
            }
            let fraction = (dot(follower - a.origin, segment) / (length * length)).clamp(0.0, 1.0);
            let centre = a.origin + segment * fraction as f32;
            let error = follower.distance_squared_to(centre) as f64;
            if error >= best {
                continue;
            }
            best = error;
            selected = Some((a, segment, length, fraction, centre, distance));
        }
        // Only the nearest segment's basis contributes to the result.
        if let Some((a, segment, length, fraction, centre, distance)) = selected {
            let forward = segment / length as f32;
            let right = normalized(forward.cross(a.basis.col_b()));
            let up = normalized(right.cross(forward));
            let behind = total - (distance + length * fraction);
            Transform3D::new(
                Basis::from_cols(right, up, -forward),
                centre + forward * behind as f32,
            )
        } else {
            current
        }
    }
}

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct IndySpeedProfile {
    reference: Vec<f64>,
    tactical: Vec<f64>,
    straight_weights: Vec<f64>,
    pace_weights: Vec<f64>,
    tactical_weights: Vec<f64>,
    segment_lengths: Vec<f64>,
    profile_range: bool,
    minimum: f64,
    peak: f64,
    groove_weights: Vec<f64>,
    groove_outside_delta: Vec<f64>,
    groove_free_m: f64,
    groove_full_m: f64,
    groove_loss: f64,
    groove_inside_weights: Vec<f64>,
    groove_inside_loss: f64,
    attack_race: Vec<Vector3>,
    attack_inside: Vec<Vector3>,
    attack_outside: Vec<Vector3>,
    attack_outward: Vec<Vector3>,
    attack_distances: Vec<f64>,
}

fn move_toward(value: f64, target: f64, amount: f64) -> f64 {
    if (target - value).abs() <= amount {
        target
    } else {
        value + amount.copysign(target - value)
    }
}

fn attack_acceleration(
    speed: f64,
    scale: f64,
    ramp: &[f64],
    wake_coefficient: f64,
    wake: f64,
    limit: f64,
) -> f64 {
    let curve = [
        (0.0, 8.0),
        (100.0, 8.0),
        (160.0, 7.0),
        (200.0, 6.0),
        (240.0, 5.0),
        (280.0, 4.0),
        (320.0, 2.7_f32 as f64),
        (360.0, 1.2_f32 as f64),
        (400.0, 0.4_f32 as f64),
    ];
    let kph = speed.max(0.0) * 3.6;
    let mut acceleration = curve[curve.len() - 1].1;
    for pair in curve.windows(2) {
        if kph <= pair[1].0 {
            acceleration = lerp(
                pair[0].1,
                pair[1].1,
                ((kph - pair[0].0) / (pair[1].0 - pair[0].0)).clamp(0.0, 1.0),
            );
            break;
        }
    }
    acceleration *= lerp(1.0, scale, smoothstep(ramp[0], ramp[1], kph));
    (acceleration + wake_coefficient * speed * speed * wake).min(limit)
}

#[godot_api]
impl IndySpeedProfile {
    /// Geometry is transferred once, never inside the forecast's integration loop.
    #[func]
    fn configure_attack_geometry(
        &mut self,
        race: PackedVector3Array,
        inside: PackedVector3Array,
        outside: PackedVector3Array,
        outward: PackedVector3Array,
        distances: PackedFloat64Array,
    ) -> bool {
        let n = self.reference.len();
        if race.len() != n
            || inside.len() != n
            || outside.len() != n
            || outward.len() != n
            || distances.len() != n + 1
        {
            return false;
        }
        self.attack_race = race.as_slice().to_vec();
        self.attack_inside = inside.as_slice().to_vec();
        self.attack_outside = outside.as_slice().to_vec();
        self.attack_outward = outward.as_slice().to_vec();
        self.attack_distances = distances.as_slice().to_vec();
        true
    }

    fn attack_index(&self, distance: f64) -> usize {
        let length = self.attack_distances[self.reference.len()];
        let at = distance.rem_euclid(length);
        self.attack_distances
            .partition_point(|&d| d <= at)
            .saturating_sub(1)
            .min(self.reference.len() - 1)
    }

    fn attack_point(&self, at: usize, choice: f64) -> Vector3 {
        let path = if choice < 0.0 {
            &self.attack_inside
        } else {
            &self.attack_outside
        };
        self.attack_race[at].lerp(path[at], choice.abs() as f32)
    }

    fn attack_path_ratio(&self, at: usize, choice: f64) -> f64 {
        let next = (at + 1) % self.reference.len();
        self.attack_point(at, choice)
            .distance_to(self.attack_point(next, choice)) as f64
            / (self.attack_distances[at + 1] - self.attack_distances[at]).max(0.001)
    }

    fn attack_reference(&self, at: usize, pace: f64, fuel: f64) -> f64 {
        self.reference[at] * lerp(pace, pace.clamp(0.98, 1.02), self.pace_weights[at]) * fuel
    }

    fn attack_groove_factor(&self, at: usize, choice: f64) -> f64 {
        if choice < 0.0 {
            1.0 - self.groove_inside_loss
                * self.groove_inside_weights[at]
                * smoothstep(0.0, 1.0, -choice)
        } else {
            1.0 - self.groove_loss
                * self.groove_weights[at]
                * smoothstep(
                    self.groove_free_m,
                    self.groove_full_m,
                    choice.max(0.0) * self.groove_outside_delta[at],
                )
        }
    }

    /// Snapshot layout: start, speed, pace, fuel scale, tow pace, wake drag,
    /// acceleration limit, acceleration scale, wake acceleration coefficient,
    /// braking limit, braking margin, then own blend distance / rival traffic cap.
    /// Result: viable, gain, time, closing.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn attack_forecast(
        &self,
        rival: Gd<IndySpeedProfile>,
        own: PackedFloat64Array,
        other: PackedFloat64Array,
        candidate: f64,
        lane: f64,
        rival_choice: f64,
        gap: f64,
        hold: f64,
        preview: f64,
        horizon: f64,
        alongside: f64,
        reserve: f64,
        traffic_braking: f64,
        rival_groove: bool,
    ) -> PackedFloat64Array {
        let rival = rival.bind();
        let a = own.as_slice();
        let b = other.as_slice();
        let n = self.reference.len();
        if n < 2
            || rival.reference.len() != n
            || a.len() != 14
            || b.len() != 14
            || self.attack_race.len() != n
            || rival.attack_race.len() != n
            || self.attack_distances.len() != n + 1
            || rival.attack_distances.len() != n + 1
        {
            return PackedFloat64Array::from(&[0.0, 0.0, 0.0, 0.0][..]);
        }
        let mut own_speed = a[1];
        let mut rival_speed = b[1];
        let blend = (candidate - lane).abs() * a[11] / own_speed.max(8.0);
        let mut own_distance = 0.0;
        let mut rival_distance = 0.0;
        let mut elapsed = 0.0;
        let mut best_gain = 0.0_f64;
        let mut closing = own_speed - rival_speed;
        while elapsed < preview + 2.0 {
            if own_distance >= horizon || (horizon.is_infinite() && elapsed >= preview) {
                break;
            }
            let at = self.attack_index(a[0] + own_distance);
            let rival_at = rival.attack_index(b[0] + rival_distance);
            let choice = lerp(
                lane,
                candidate,
                ((elapsed - hold) / blend.max(0.001)).clamp(0.0, 1.0),
            );
            let base =
                self.attack_reference(at, a[2], a[3]) * self.attack_groove_factor(at, choice);
            let brake_cap = if choice.abs() > 0.00001 {
                self.groove_speed_limit(at as i64, 0.0, a[2], a[3], choice, own_speed, a[9], a[10])
            } else {
                f64::INFINITY
            };
            let release = (elapsed - hold - blend * 0.5).max(0.0);
            let pace_tow = a[4] * (-release / 4.0).exp() * self.straight_weights[at];
            let own_target = (base * (1.0 + pace_tow)).min(brake_cap);
            let groove = if rival_groove {
                rival.attack_groove_factor(rival_at, rival_choice)
            } else {
                1.0
            };
            let mut rival_target = rival.attack_reference(rival_at, b[2], b[3]) * groove;
            rival_target *= 1.0 + b[4] * rival.straight_weights[rival_at];
            rival_target = rival_target.min(b[11]);
            let wake = a[5] * (-release / 0.25).exp();
            own_speed = move_toward(
                own_speed,
                own_target,
                0.25 * if own_target > own_speed {
                    attack_acceleration(own_speed, a[7], &a[12..], a[8], wake, a[6])
                } else {
                    a[9]
                },
            );
            rival_speed = move_toward(
                rival_speed,
                rival_target,
                0.25 * if rival_target > rival_speed {
                    attack_acceleration(rival_speed, b[7], &b[12..], b[8], b[5], b[6])
                } else {
                    b[9]
                },
            );
            own_distance += own_speed / self.attack_path_ratio(at, choice).max(0.5) * 0.25;
            rival_distance +=
                rival_speed / rival.attack_path_ratio(rival_at, rival_choice).max(0.5) * 0.25;
            elapsed += 0.25;
            let gain = own_distance - rival_distance;
            best_gain = best_gain.max(gain);
            closing = own_speed - rival_speed;
            if hold > 0.0 {
                let difference =
                    self.attack_point(at, choice) - self.attack_point(at, rival_choice);
                let side = (difference.x * self.attack_outward[at].x
                    + difference.z * self.attack_outward[at].z)
                    .abs() as f64;
                let positive_closing = closing.max(0.0);
                let clearance = reserve
                    + positive_closing * 0.25
                    + positive_closing * positive_closing / (2.0 * traffic_braking);
                if side < 3.1 && gap - gain < clearance {
                    return PackedFloat64Array::from(&[0.0, gain, elapsed, positive_closing][..]);
                }
            }
            if gap - gain <= alongside && closing > 0.2 {
                return PackedFloat64Array::from(&[1.0, gain, elapsed, closing][..]);
            }
        }
        PackedFloat64Array::from(&[0.0, best_gain, elapsed, closing][..])
    }

    #[func]
    #[allow(clippy::too_many_arguments)]
    fn configure_groove(
        &mut self,
        weights: PackedFloat64Array,
        outside_delta: PackedFloat64Array,
        free_m: f64,
        full_m: f64,
        loss: f64,
        inside_weights: PackedFloat64Array,
        inside_loss: f64,
    ) -> bool {
        if weights.len() != self.reference.len()
            || outside_delta.len() != self.reference.len()
            || inside_weights.len() != self.reference.len()
            || !free_m.is_finite()
            || !full_m.is_finite()
            || !loss.is_finite()
            || free_m < 0.0
            || full_m <= free_m
            || !(0.0..0.25).contains(&loss)
            || !inside_loss.is_finite()
            || !(0.0..0.1).contains(&inside_loss)
            || inside_weights
                .as_slice()
                .iter()
                .any(|v| !v.is_finite() || !(0.0..=1.0).contains(v))
            || weights
                .as_slice()
                .iter()
                .any(|v| !v.is_finite() || !(0.0..=1.0).contains(v))
            || outside_delta.as_slice().iter().any(|v| !v.is_finite())
        {
            return false;
        }
        self.groove_weights = weights.as_slice().to_vec();
        self.groove_outside_delta = outside_delta.as_slice().to_vec();
        self.groove_free_m = free_m;
        self.groove_full_m = full_m;
        self.groove_loss = loss;
        self.groove_inside_weights = inside_weights.as_slice().to_vec();
        self.groove_inside_loss = inside_loss;
        true
    }

    // Additional envelope only; normal-groove speeds and straight-line tow
    // remain exactly those of planned_speed. Never apply tow above this cap.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn groove_speed_limit(
        &self,
        index: i64,
        fraction: f64,
        pace: f64,
        fuel_scale: f64,
        choice: f64,
        speed: f64,
        braking_limit: f64,
        braking_margin: f64,
    ) -> f64 {
        let n = self.reference.len();
        if index < 0
            || index as usize >= n
            || self.groove_weights.len() != n
            || choice.abs() < 0.000001
            || braking_limit <= 0.0
        {
            return f64::INFINITY;
        }
        let index = index as usize;
        let next = (index + 1) % n;
        let cap = |at: usize, next: usize, t: f64| {
            let excess = choice
                * lerp(
                    self.groove_outside_delta[at],
                    self.groove_outside_delta[next],
                    t,
                );
            let loss = if choice < 0.0 {
                self.groove_inside_loss
                    * lerp(
                        self.groove_inside_weights[at],
                        self.groove_inside_weights[next],
                        t,
                    )
                    * smoothstep(0.0, 1.0, -choice)
            } else {
                self.groove_loss
                    * lerp(self.groove_weights[at], self.groove_weights[next], t)
                    * smoothstep(self.groove_free_m, self.groove_full_m, excess)
            };
            if loss <= 0.0 {
                return f64::INFINITY;
            }
            let reference = lerp(self.reference[at], self.reference[next], t);
            let weight = if self.profile_range {
                smoothstep(
                    0.2,
                    0.85,
                    (reference - self.minimum) / (self.peak - self.minimum).max(0.001),
                )
            } else {
                smoothstep(0.85, 0.98, reference / self.peak.max(1.0))
            };
            reference * lerp(pace, pace.clamp(0.98, 1.02), weight) * fuel_scale * (1.0 - loss)
        };
        let current = cap(index, next, fraction);
        let mut result_squared = current * current;
        let margin = braking_margin + speed * 0.5;
        let horizon = speed * speed / (2.0 * braking_limit) + margin;
        let mut distance = -fraction * self.segment_lengths[next];
        for step in 1..n {
            let at = (index + step) % n;
            distance += self.segment_lengths[at];
            if distance > horizon {
                break;
            }
            let future = cap(at, at, 0.0);
            result_squared = result_squared
                .min(future * future + 2.0 * braking_limit * (distance - margin).max(0.0));
        }
        result_squared.sqrt()
    }

    /// Static data crosses the extension boundary once when a driver loads.
    #[func]
    #[allow(clippy::too_many_arguments)] // Track data is configured in one boundary call.
    fn configure(
        &mut self,
        reference: PackedFloat64Array,
        tactical: PackedFloat64Array,
        straight_weights: PackedFloat64Array,
        pace_weights: PackedFloat64Array,
        tactical_weights: PackedFloat64Array,
        segment_lengths: PackedFloat64Array,
        profile_range: bool,
        minimum: f64,
        peak: f64,
    ) -> bool {
        let n = reference.len();
        if n < 2
            || straight_weights.len() != n
            || pace_weights.len() != n
            || segment_lengths.len() != n
            || (!tactical.is_empty() && tactical.len() != n)
            || tactical_weights.len() != tactical.len()
        {
            return false;
        }
        self.reference = reference.as_slice().to_vec();
        self.tactical = tactical.as_slice().to_vec();
        self.straight_weights = straight_weights.as_slice().to_vec();
        self.pace_weights = pace_weights.as_slice().to_vec();
        self.tactical_weights = tactical_weights.as_slice().to_vec();
        self.segment_lengths = segment_lengths.as_slice().to_vec();
        self.profile_range = profile_range;
        self.minimum = minimum;
        self.peak = peak;
        true
    }

    #[func]
    #[allow(clippy::too_many_arguments)]
    fn planned_speed(
        &self,
        index: i64,
        fraction: f64,
        segment_length: f64,
        pace: f64,
        base_lap_target: f64,
        lap_target: f64,
        lane_factor: f64,
        tactical: bool,
        racing: bool,
        tow: f64,
        dirty_loss: f64,
        speed: f64,
        braking_limit: f64,
        braking_margin: f64,
    ) -> f64 {
        let n = self.reference.len();
        if index < 0 || index as usize >= n || braking_limit <= 0.0 {
            return 0.0;
        }
        let index = index as usize;
        let next = (index + 1) % n;
        let lap_target = lap_target.max(0.001);
        let fuel_scale = base_lap_target / lap_target;
        let straight_pace = pace.clamp(0.98, 1.02);
        let scaled = |reference: f64| {
            let weight = if self.profile_range {
                smoothstep(
                    0.2,
                    0.85,
                    (reference - self.minimum) / (self.peak - self.minimum).max(0.001),
                )
            } else {
                smoothstep(0.85, 0.98, reference / self.peak.max(1.0))
            };
            reference * lerp(pace, straight_pace, weight) * fuel_scale
        };
        let mut result =
            scaled(lerp(self.reference[index], self.reference[next], fraction)) * lane_factor;
        let tactical = tactical && !self.tactical.is_empty();
        let cap = if tactical {
            scaled(lerp(self.tactical[index], self.tactical[next], fraction))
        } else {
            f64::INFINITY
        };
        result = result.min(cap);
        if !racing || (tow < 0.00001 && dirty_loss <= 0.0 && self.tactical.is_empty()) {
            return result;
        }
        let baseline = result;
        let mut clean_squared = result * result;
        result *= 1.0 + tow * self.straight_weights[index];
        result = result.min(cap);
        // Use the existing curvature mask and braking preview. Lines are unchanged.
        let legacy_skips_preview = self.tactical.is_empty();
        let dirty_loss = dirty_loss.clamp(0.0, 0.1);
        result *= 1.0
            - dirty_loss
                * (1.0
                    - lerp(
                        self.straight_weights[index],
                        self.straight_weights[next],
                        fraction,
                    ));
        let horizon = speed * speed / (2.0 * braking_limit) + speed * 0.5 + braking_margin;
        let mut distance = -fraction * segment_length;
        let scale = lane_factor * base_lap_target / lap_target;
        let pace_delta = straight_pace - pace;
        let braking = 2.0 * braking_limit;
        let margin = braking_margin + speed * 0.5;
        let mut result_squared = result * result;
        for step in 1..n {
            let at = (index + step) % n;
            distance += self.segment_lengths[at];
            if distance > horizon {
                break;
            }
            let mut future =
                self.reference[at] * (pace + pace_delta * self.pace_weights[at]) * scale;
            let mut clean_future = future;
            future *= 1.0 + tow * self.straight_weights[at];
            if tactical {
                future = future.min(
                    self.tactical[at]
                        * lerp(pace, straight_pace, self.tactical_weights[at])
                        * fuel_scale,
                );
                clean_future = clean_future.min(
                    self.tactical[at]
                        * lerp(pace, straight_pace, self.tactical_weights[at])
                        * fuel_scale,
                );
            }
            clean_squared = clean_squared
                .min(clean_future * clean_future + braking * (distance - margin).max(0.0));
            future *= 1.0 - dirty_loss * (1.0 - self.straight_weights[at]);
            result_squared =
                result_squared.min(future * future + braking * (distance - margin).max(0.0));
        }
        if legacy_skips_preview && clean_squared > 0.0 {
            // Apply only the relative wake effect to the legacy clean baseline.
            // Entering a tow must not switch on extra clean-air braking.
            baseline * (result_squared / clean_squared).sqrt()
        } else {
            result_squared.sqrt()
        }
    }
}
