@static_unload
extends RefCounted
## Frozen GDScript calculation oracle. Loaded only for numerical verification.
const WAKE_LENGTH_M := 75.0

static func planned_speed(driver) -> float:
	var position: Vector3 = driver.car.track.to_local(driver.car.global_position)
	var segment = driver.race[(driver.index+1)%driver.race.size()]-driver.race[driver.index]
	var fraction = clampf((position-driver.race[driver.index]).dot(segment)/maxf(segment.length_squared(),.001),0,1)
	# Fuel and tyre state cannot change within a single preview. Keep the
	# authored profile weights cached, but apply live pace/difficulty each time.
	var lap_target = maxf(.001,driver.target_lap_s())
	var fuel_scale = driver.base_lap_target_s/lap_target
	var clean_air_speed = driver._scaled_reference_speed(lerpf(driver.reference_speeds[driver.index],driver.reference_speeds[(driver.index+1)%driver.race.size()],fraction),fuel_scale)
	var lane_factor = driver.racecraft.speed_factor()
	var result = clean_air_speed*lane_factor
	# Side-room protection can displace RACE even with lane == 0. It needs
	# the same conservative envelope as an explicitly selected passing path.
	var tactical: bool = not driver.tactical_speeds.is_empty() and (maxf(absf(driver.racecraft.lane),absf(driver.racecraft.target_lane)) > .01 or driver.racecraft.launch_weight > 0.0 or driver.racecraft._side_room_bounds(driver).z > 0.0)
	var tactical_cap = INF
	if tactical:
		tactical_cap = driver._scaled_reference_speed(lerpf(driver.tactical_speeds[driver.index],driver.tactical_speeds[(driver.index+1)%driver.race.size()],fraction),fuel_scale)
		result = minf(result,tactical_cap)
	var dirty_loss: float = driver.car.dirty_air_speed_loss()
	if driver.mode != driver.Mode.RACING or (driver.car.slipstream_speed_fraction < .00001 and dirty_loss <= 0.0 and driver.tactical_speeds.is_empty()):
		return result
	# Only increase straight-line pace. Preview the same profile ahead so the
	# tow cannot delay braking for a bend or override lane-change speed factors.
	var tow: float = driver.car.slipstream_speed_fraction
	var baseline: float = result
	var clean_squared: float = result*result
	result *= 1.0+tow*driver.tow_straight_weights[driver.index]
	if tactical:
		result = minf(result,tactical_cap)
	result *= 1.0-dirty_loss*(1.0-lerpf(driver.tow_straight_weights[driver.index],driver.tow_straight_weights[(driver.index+1)%driver.race.size()],fraction))
	var horizon: float = driver.car.speed_mps*driver.car.speed_mps/(2.0*driver.car.braking_limit)+driver.car.speed_mps*.5+driver.braking_margin_m
	var distance = -fraction*segment.length()
	# Fuel, tyre condition and lane commitment are constant across this lookup.
	# Static curvature/profile weights were computed once when loading the track.
	var scale = lane_factor*driver.base_lap_target_s/lap_target
	var straight_pace = clampf(driver.pace_scale,.98,1.02)
	var pace_delta = straight_pace-driver.pace_scale
	var braking: float = 2.0*driver.car.braking_limit
	var margin: float = driver.braking_margin_m+driver.car.speed_mps*.5
	var result_squared = result*result
	for step in range(1,driver.race.size()):
		var at = (driver.index+step)%driver.race.size()
		distance += driver.tow_segment_lengths[at]
		if distance > horizon:
			break
		var clean_future = driver.reference_speeds[at]*(driver.pace_scale+pace_delta*driver.tow_pace_weights[at])*scale
		var future = clean_future*(1.0+tow*driver.tow_straight_weights[at])
		if tactical:
			future = minf(future,driver.tactical_speeds[at]*lerpf(driver.pace_scale,straight_pace,driver.tactical_pace_weights[at])*fuel_scale)
			clean_future = minf(clean_future,driver.tactical_speeds[at]*lerpf(driver.pace_scale,straight_pace,driver.tactical_pace_weights[at])*fuel_scale)
		clean_squared = minf(clean_squared,clean_future*clean_future+braking*maxf(0.0,distance-margin))
		future *= 1.0-dirty_loss*(1.0-driver.tow_straight_weights[at])
		result_squared = minf(result_squared,future*future+braking*maxf(0.0,distance-margin))
	if driver.tactical_speeds.is_empty() and clean_squared > 0.0:
		return baseline*sqrt(result_squared/clean_squared)
	return sqrt(result_squared)


static func groove_speed_limit(driver, fraction: float, choice: float) -> float:
	var groove = driver.groove_speed
	if not groove.enabled or is_zero_approx(choice) or driver.mode != driver.Mode.RACING:
		return INF
	var margin: float = driver.braking_margin_m+driver.car.speed_mps*.5
	var horizon: float = driver.car.speed_mps*driver.car.speed_mps/(2*driver.car.braking_limit)+margin
	var next: int = (driver.index+1)%driver.race.size()
	var distance: float = -fraction*driver.tow_segment_lengths[next]
	var result := INF
	for step in range(driver.race.size()):
		var at: int = (driver.index+step)%driver.race.size()
		var to: int = next if step == 0 else at
		var blend := fraction if step == 0 else 0.0
		if step > 0:
			distance += driver.tow_segment_lengths[at]
			if distance > horizon:
				break
		var excess: float = choice*lerpf(groove.outside_delta_m[at],groove.outside_delta_m[to],blend)
		var loss: float = groove.maximum_speed_loss*lerpf(groove.weights[at],groove.weights[to],blend)*smoothstep(groove.free_outward_m,groove.full_outward_m,excess)
		if choice < 0:
			loss = groove.inside_exit_speed_loss*lerpf(groove.inside_weights[at],groove.inside_weights[to],blend)*smoothstep(0,1,-choice)
		if loss <= 0:
			continue
		var cap: float = driver._scaled_reference_speed(lerpf(driver.reference_speeds[at],driver.reference_speeds[to],blend))*(1-loss)
		result = minf(result,cap if step == 0 else sqrt(cap*cap+2*driver.car.braking_limit*maxf(0,distance-margin)))
	return result

static func strength(follower: Transform3D, follower_speed: float, leader: Transform3D, leader_speed: float, dirty_air := false) -> float:
	var speed_factor := smoothstep(20.0,45.0,minf(follower_speed,leader_speed))
	if speed_factor <= 0.0:
		return 0.0
	var forward := -leader.basis.z.normalized()
	var alignment := (-follower.basis.z.normalized()).dot(forward)
	if alignment <= 0.85:
		return 0.0
	var offset := follower.origin-leader.origin
	var behind := -offset.dot(forward)
	if behind <= (0.0 if dirty_air else 4.5) or behind >= WAKE_LENGTH_M:
		return 0.0
	var lateral := absf(offset.dot(leader.basis.x.normalized()))
	var height := absf(offset.dot(leader.basis.y.normalized()))
	var half_width := 1.6+behind*0.015
	var longitudinal := smoothstep(4.5,7.0,behind)*(1.0-smoothstep(10.0,WAKE_LENGTH_M,behind))
	# Keep the downforce penalty at the gearbox; only the tow fades near contact.
	if dirty_air:
		longitudinal = 1.0-smoothstep(10.0,WAKE_LENGTH_M,behind)
	return longitudinal*(1.0-smoothstep(0.0,half_width,lateral))*(1.0-smoothstep(1.0,3.0,height))*smoothstep(0.85,0.98,alignment)*speed_factor

static func sample(car, dirty_air: bool, tow) -> float:
	if not tow.eligible(car) or car.slipstream_forward_speed() <= 20.0:
		return 0.0
	var follower: Transform3D = car.global_transform
	var follower_speed: float = car.slipstream_forward_speed()
	var strongest := 0.0
	for other in car.get_tree().get_nodes_in_group(tow.GROUP):
		if other == car or other.track != car.track:
			continue
		# Most of the field is outside the wake. Reject it before inspecting
		# retirement/pit state and physics properties on every observer's tick.
		if follower.origin.distance_squared_to(other.global_position) > WAKE_LENGTH_M*WAKE_LENGTH_M:
			continue
		if not tow.eligible(other):
			continue
		var pose: Transform3D = other.global_transform
		if dirty_air: pose = tow.DirtyAirWake.source_pose(other,follower.origin)
		strongest = maxf(strongest,strength(follower,follower_speed,pose,other.slipstream_forward_speed(),dirty_air))
	return strongest
