extends "res://game/ai/icr2_driver.gd"
## Uncached braking preview retained as an independent numerical oracle.
func direct_speed() -> float:
	var result := _direct_base_speed()
	if groove_speed.enabled and mode == Mode.RACING:
		var position: Vector3 = car.track.to_local(car.global_position)
		var segment := race[(index+1)%race.size()]-race[index]
		var fraction := clampf((position-race[index]).dot(segment)/maxf(segment.length_squared(),.001),0,1)
		var cap: float = preload("res://tools/fixtures/gdscript_ai_reference.gd").groove_speed_limit(self,fraction,groove_speed.effective_choice(self))
		result = minf(result,cap)
	return result

func _direct_base_speed() -> float:
	if mode == Mode.PIT_EXIT:
		# Authored route phases; acceleration/braking limits make continuous ramps.
		var remaining := route_distances[-1]-route_distances[index]
		var join_speed := _scaled_reference_speed(reference_speeds[route_join_index])
		var cruise: float = pit_profile.cruise_kph/3.6
		var request := lerpf(cruise,join_speed,clampf(1-remaining/float(pit_profile.merge_acceleration_m),0,1))
		if index < 21:
			request = minf(request,float(pit_profile.departure_kph)/3.6)
		return request
	var position: Vector3 = car.track.to_local(car.global_position)
	var segment := race[(index+1)%race.size()]-race[index]
	var fraction := clampf((position-race[index]).dot(segment)/maxf(segment.length_squared(),.001),0,1)
	var clean_air_speed := _scaled_reference_speed(lerpf(reference_speeds[index],reference_speeds[(index+1)%race.size()],fraction))
	var lane_factor := racecraft.speed_factor()
	var result := clean_air_speed*lane_factor
	# Side-room protection can displace RACE even with lane == 0. It needs
	# the same conservative envelope as an explicitly selected passing path.
	var tactical: bool = not tactical_speeds.is_empty() and (maxf(absf(racecraft.lane),absf(racecraft.target_lane)) > .01 or racecraft.launch_weight > 0.0 or racecraft._side_room_bounds(self).z > 0.0)
	if tactical:
		result = minf(result,_scaled_reference_speed(lerpf(tactical_speeds[index],tactical_speeds[(index+1)%race.size()],fraction)))
	if mode != Mode.RACING or (car.slipstream_speed_fraction < .00001 and tactical_speeds.is_empty()):
		return result
	# Only increase straight-line pace. Preview the same profile ahead so the
	# tow cannot delay braking for a bend or override lane-change speed factors.
	var tow: float = car.slipstream_speed_fraction
	result *= 1.0+tow*tow_straight_weights[index]
	if tactical:
		result = minf(result,_scaled_reference_speed(lerpf(tactical_speeds[index],tactical_speeds[(index+1)%race.size()],fraction)))
	var horizon: float = car.speed_mps*car.speed_mps/(2.0*car.braking_limit)+car.speed_mps*.5+braking_margin_m
	var distance := -fraction*segment.length()
	# Fuel, tyre condition and lane commitment are constant across this lookup.
	# Static curvature/profile weights were computed once when loading the track.
	var scale := lane_factor*base_lap_target_s/maxf(.001,target_lap_s())
	var pace_delta := clampf(pace_scale,.98,1.02)-pace_scale
	var braking: float = 2.0*car.braking_limit
	var margin: float = braking_margin_m+car.speed_mps*.5
	var result_squared := result*result
	for step in range(1,race.size()):
		var at := (index+step)%race.size()
		distance += tow_segment_lengths[at]
		if distance > horizon:
			break
		var future := reference_speeds[at]*(pace_scale+pace_delta*tow_pace_weights[at])*scale*(1.0+tow*tow_straight_weights[at])
		if tactical:
			future = minf(future,_scaled_reference_speed(tactical_speeds[at]))
		result_squared = minf(result_squared,future*future+braking*maxf(0.0,distance-margin))
	return sqrt(result_squared)


