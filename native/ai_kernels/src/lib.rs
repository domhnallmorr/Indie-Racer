use godot::prelude::*;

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
}

#[godot_api]
impl IndySpeedProfile {
    #[func]
    fn configure_groove(
        &mut self,
        weights: PackedFloat64Array,
        outside_delta: PackedFloat64Array,
        free_m: f64,
        full_m: f64,
        loss: f64,
    ) -> bool {
        if weights.len() != self.reference.len()
            || outside_delta.len() != self.reference.len()
            || !free_m.is_finite()
            || !full_m.is_finite()
            || !loss.is_finite()
            || free_m < 0.0
            || full_m <= free_m
            || !(0.0..0.25).contains(&loss)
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
            || choice <= 0.0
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
            let loss = self.groove_loss
                * lerp(self.groove_weights[at], self.groove_weights[next], t)
                * smoothstep(self.groove_free_m, self.groove_full_m, excess);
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
        result *= 1.0 + tow * self.straight_weights[index];
        result = result.min(cap);
        // Use the existing curvature mask and braking preview. Lines are unchanged.
        let baseline = result;
        let legacy_skips_preview = tow < 0.00001 && self.tactical.is_empty();
        let mut clean_squared = result * result;
        let dirty_loss = dirty_loss.clamp(0.0, 0.1);
        result *= 1.0 - dirty_loss * (1.0 - lerp(self.straight_weights[index], self.straight_weights[next], fraction));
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
            let mut future = self.reference[at]
                * (pace + pace_delta * self.pace_weights[at])
                * scale
                * (1.0 + tow * self.straight_weights[at]);
            if tactical {
                future = future.min(
                    self.tactical[at]
                        * lerp(pace, straight_pace, self.tactical_weights[at])
                        * fuel_scale,
                );
            }
            clean_squared = clean_squared.min(future * future + braking * (distance - margin).max(0.0));
            future *= 1.0 - dirty_loss * (1.0 - self.straight_weights[at]);
            result_squared =
                result_squared.min(future * future + braking * (distance - margin).max(0.0));
        }
        if legacy_skips_preview && clean_squared > 0.0 {
            // Preserve legacy clean-air pace; introduce only the relative wake cost.
            baseline * (result_squared / clean_squared).sqrt()
        } else {
            result_squared.sqrt()
        }
    }
}
