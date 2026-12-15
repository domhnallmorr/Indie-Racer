extends RefCounted
## Original numerical forecast, loaded only for explicit native verification.
const ATTACK_STEP_S := .25
const MIN_ATTACK_CLOSING_MPS := .2

static func _index_at(driver, distance: float) -> int:
	var at := fposmod(distance,driver.race_length_m)
	var low := 0
	var high: int = driver.race.size()
	while low+1 < high:
		var middle := (low+high)/2
		if driver.race_distances[middle] <= at:
			low = middle
		else:
			high = middle
	return low

static func _path_ratio(driver, at: int, choice: float) -> float:
	var next: int = (at+1)%driver.race.size()
	var alternative: PackedVector3Array = driver.racecraft.inside if choice < 0 else driver.racecraft.outside
	var a: Vector3 = driver.race[at].lerp(alternative[at],absf(choice))
	var b: Vector3 = driver.race[next].lerp(alternative[next],absf(choice))
	return a.distance_to(b)/maxf(.001,driver.race_distances[at+1]-driver.race_distances[at])

static func attack_forecast(driver, candidate: float, leader: Node3D, gap: float, tow_hold_s: float = 0.0) -> Dictionary:
	var groove = driver.groove_speed
	# A small open-loop forecast, not a guarantee of a pass. Require overlap
	# within the preview, or by the first third of the next corner. Preserve
	# momentum already earned, but release the wake after the lateral blend.
	var rival = leader.get_node_or_null("Driver")
	if rival == null or not rival.has_method("_scaled_reference_speed"):
		return {"viable":false,"gain_m":0.0,"seconds":0.0,"closing_mps":0.0}
	var craft = driver.racecraft
	var goal: float = craft.alongside_gap_m
	var entry: int = craft.next_corner_indices[driver.index]
	var to_entry := fposmod(driver.race_distances[entry]-craft.own.x,driver.race_length_m)
	var horizon_m := INF
	if groove.corners.has(entry) and craft.is_quad_oval_approach(driver):
		horizon_m = to_entry+groove.corners[entry].length*.75
	elif groove.corners.has(entry) and to_entry/maxf(8,driver.car.speed_mps) <= groove.pass_preview_s:
		horizon_m = to_entry+groove.corners[entry].length*.35
	var own_start: float = craft.own.x
	var rival_start: float = own_start+gap
	var own_distance := 0.0
	var rival_distance := 0.0
	var own_speed: float = driver.car.speed_mps
	var rival_speed: float = leader.speed_mps
	var blend_s: float = absf(candidate-craft.lane)*craft.lane_blend_distance_m/maxf(8,own_speed)
	var elapsed := 0.0
	var gain := 0.0
	var best_gain := 0.0
	while elapsed < groove.pass_preview_s+2.0:
		# Distant turns use a bounded straight preview; nearby turns include
		# their early section, where entry overlap can reasonably develop.
		if own_distance >= horizon_m or (horizon_m == INF and elapsed >= groove.pass_preview_s):
			break
		var at := _index_at(driver,own_start+own_distance)
		var rival_at := _index_at(rival,rival_start+rival_distance)
		var choice := lerpf(craft.lane,candidate,clampf((elapsed-tow_hold_s)/maxf(.001,blend_s),0,1))
		# Use a braking preview into the selected groove, including its future
		# entry cost. This read-only native query does not mutate live planning.
		var base: float = driver._scaled_reference_speed(driver.reference_speeds[at])*groove.speed_factor(at,choice)
		var braking_limit: float = driver.native_speed_profile.groove_speed_limit(at,0,driver.pace_scale,driver.base_lap_target_s/maxf(.001,driver.target_lap_s()),choice,own_speed,driver.car.braking_limit,driver.braking_margin_m) if not is_zero_approx(choice) else INF
		# Tow-assisted pace coasts down over the production controller's four
		# seconds; acceleration loses the wake much faster after pulling out.
		var release_s := maxf(0,elapsed-tow_hold_s-blend_s*.5)
		var pace_tow: float = driver.car.slipstream_speed_fraction*exp(-release_s/4.0)*driver._tow_straight_weight(at)
		var own_target := minf(base*(1.0+pace_tow),braking_limit)
		var rival_choice: float = rival.groove_speed.effective_choice(rival)
		var rival_target: float = rival._scaled_reference_speed(rival.reference_speeds[rival_at])*rival.groove_speed.speed_factor(rival_at,rival_choice)
		rival_target *= 1.0+leader.slipstream_speed_fraction*rival._tow_straight_weight(rival_at)
		# Existing traffic ahead may constrain the leader, but never propagate
		# our own following guard into the attacking car's free-lane forecast.
		if rival.traffic_reason.begins_with("collision_guard_") and rival.requested_speed > 0:
			rival_target = minf(rival_target,rival.requested_speed)
		var wake: float = driver.car.slipstream_drag_reduction*exp(-release_s/.25)
		own_speed = move_toward(own_speed,own_target,(driver.car.available_acceleration(own_speed,wake) if own_target > own_speed else driver.car.braking_limit)*ATTACK_STEP_S)
		rival_speed = move_toward(rival_speed,rival_target,(leader.available_acceleration(rival_speed) if rival_target > rival_speed else leader.braking_limit)*ATTACK_STEP_S)
		own_distance += own_speed/maxf(.5,_path_ratio(driver,at,choice))*ATTACK_STEP_S
		rival_distance += rival_speed/maxf(.5,_path_ratio(rival,rival_at,rival_choice))*ATTACK_STEP_S
		elapsed += ATTACK_STEP_S
		gain = own_distance-rival_distance
		best_gain = maxf(best_gain,gain)
		if tow_hold_s > 0:
			# Keep room throughout the tow and unseparated part of the move.
			var across: Vector3 = craft.outer[at]-craft.inner[at]
			var outward := Vector2(across.x,across.z).normalized()
			var path: PackedVector3Array = craft.inside if choice < 0 else craft.outside
			var point: Vector3 = driver.race[at].lerp(path[at],absf(choice))
			var rival_path: PackedVector3Array = craft.inside if rival_choice < 0 else craft.outside
			var rival_point: Vector3 = driver.race[at].lerp(rival_path[at],absf(rival_choice))
			var side := absf(Vector2(point.x-rival_point.x,point.z-rival_point.z).dot(outward))
			var closing := maxf(0,own_speed-rival_speed)
			var reserve: float = craft.passing_tow_reserve_m+closing*.25+closing*closing/(2.0*craft._traffic_braking(driver))
			if side < 3.1 and gap-gain < reserve:
				return {"viable":false,"gain_m":gain,"seconds":elapsed,"closing_mps":closing}
		if gap-gain <= goal and own_speed > rival_speed+MIN_ATTACK_CLOSING_MPS:
			return {"viable":true,"gain_m":gain,"seconds":elapsed,"closing_mps":own_speed-rival_speed}
	return {"viable":false,"gain_m":best_gain,"seconds":elapsed,"closing_mps":own_speed-rival_speed}

