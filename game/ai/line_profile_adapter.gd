extends RefCounted
## Indianapolis experiment: SI profiles for three authored, station-aligned grooves.
## This adapts the existing calibrated speed caps, not NR2003's vehicle constants.
## It never writes to a driver, vehicle, source arrays or a production planner.
var ready := false
var error := "not_configured"
var station_count := 0
var reference_length_m := 0.0
var reference_distances := PackedFloat64Array()
var profiles: Dictionary = {}
var _inside_separation := PackedFloat64Array()
var _outside_separation := PackedFloat64Array()

func configure(race: PackedVector3Array, inside: PackedVector3Array, outside: PackedVector3Array, reference_speeds: PackedFloat64Array, inside_factors: PackedFloat64Array, outside_factors: PackedFloat64Array, braking_mps2: float) -> bool:
	ready = false
	error = "invalid_profile"
	station_count = 0
	reference_length_m = 0.0
	reference_distances.clear()
	profiles.clear()
	_inside_separation.clear()
	_outside_separation.clear()
	var count := race.size()
	if count < 3 or inside.size() != count or outside.size() != count or reference_speeds.size() != count or inside_factors.size() != count or outside_factors.size() != count:
		error = "station_count_mismatch"
		return false
	if not is_finite(braking_mps2) or braking_mps2 <= 0:
		error = "invalid_braking"
		return false
	for at in range(count):
		for point in [race[at],inside[at],outside[at]]:
			if not point.is_finite():
				error = "nonfinite_geometry"
				return false
		for value in [reference_speeds[at],inside_factors[at],outside_factors[at]]:
			if not is_finite(value) or value <= 0:
				error = "invalid_speed_or_factor"
				return false
		if inside_factors[at] > 1.0 or outside_factors[at] > 1.0:
			error = "groove_factor_exceeds_reference"
			return false
		for factor in [inside_factors[at],outside_factors[at]]:
			var cap: float = reference_speeds[at]*factor
			if not is_finite(cap) or cap <= 0:
				error = "invalid_derived_speed"
				return false
		for points in [race,inside,outside]:
			var length: float = points[at].distance_to(points[(at+1)%count])
			if not is_finite(length) or length <= .0001:
				error = "degenerate_segment"
				return false
	station_count = count
	reference_distances.append(0.0)
	for at in range(count):
		reference_distances.append(reference_distances[-1]+race[at].distance_to(race[(at+1)%count]))
		_inside_separation.append(race[at].distance_to(inside[at]))
		_outside_separation.append(race[at].distance_to(outside[at]))
	reference_length_m = reference_distances[-1]
	var neutral := PackedFloat64Array()
	neutral.resize(count)
	neutral.fill(1.0)
	profiles[-1] = _build(inside,reference_speeds,inside_factors,braking_mps2)
	profiles[0] = _build(race,reference_speeds,neutral,braking_mps2)
	profiles[1] = _build(outside,reference_speeds,outside_factors,braking_mps2)
	for profile in profiles.values():
		if profile.is_empty():
			profiles.clear()
			error = "nonfinite_derived_profile"
			return false
	error = ""
	ready = true
	return true

func _build(points: PackedVector3Array, reference_speeds: PackedFloat64Array, factors: PackedFloat64Array, braking_mps2: float) -> Dictionary:
	var lengths := PackedFloat64Array()
	var speeds := PackedFloat64Array()
	for at in range(station_count):
		lengths.append(points[at].distance_to(points[(at+1)%station_count]))
		speeds.append(reference_speeds[at]*factors[at])
	# Two backwards laps propagate every cap across the seam. Constant positive
	# deceleration bounds constrain a station by the distance to the next one.
	for step in range(station_count*2-1,-1,-1):
		var at := step%station_count
		var next := (at+1)%station_count
		speeds[at] = minf(speeds[at],sqrt(speeds[next]*speeds[next]+2.0*braking_mps2*lengths[at]))
	var cumulative := PackedFloat64Array([0.0])
	var length_m := 0.0
	for at in range(station_count):
		# Endpoint-mean speed gives segment travel time, including the closing
		# segment. These are static estimates, not an acceleration/tow forecast.
		cumulative.append(cumulative[-1]+2.0*lengths[at]/(speeds[at]+speeds[(at+1)%station_count]))
		if not is_finite(cumulative[-1]) or cumulative[-1] <= cumulative[-2]:
			return {}
		length_m += lengths[at]
	return {"length_m":length_m,"lap_time_s":cumulative[-1],"cumulative_s":cumulative,"speed_mps":speeds}

func forward_time(choice: float, index: int, distance_m: float, speed_scale: float = 1.0) -> float:
	if not ready or index < 0 or index >= station_count or choice not in [-1.0,0.0,1.0] or not is_finite(distance_m) or distance_m < 0 or not is_finite(speed_scale) or speed_scale <= 0:
		return INF
	var profile: Dictionary = profiles[int(choice)]
	var cumulative: PackedFloat64Array = profile.cumulative_s
	var start := reference_distances[index]
	return (_time_at(profile,start+distance_m)-cumulative[index])/speed_scale

func _time_at(profile: Dictionary, distance_m: float) -> float:
	var laps := floori(distance_m/reference_length_m)
	var remaining := distance_m-float(laps)*reference_length_m
	var low := 0
	var high := station_count
	while low+1 < high:
		var middle := (low+high)/2
		if reference_distances[middle] <= remaining:
			low = middle
		else:
			high = middle
	var fraction := (remaining-reference_distances[low])/(reference_distances[low+1]-reference_distances[low])
	var cumulative: PackedFloat64Array = profile.cumulative_s
	return float(laps)*float(profile.lap_time_s)+lerpf(cumulative[low],cumulative[low+1],fraction)

func upcoming_conditions(index: int, distance_m: float, required_separation_m: float) -> Dictionary:
	if not ready or index < 0 or index >= station_count or not is_finite(distance_m) or distance_m < 0 or not is_finite(required_separation_m) or required_separation_m <= 0:
		return {"valid":false}
	# Caller supplies a car/clearance-derived margin in metres. The research's
	# native lateral literal is deliberately not a Godot tuning default.
	var result := {"valid":true,"required_separation_m":required_separation_m,"inside_narrow_index":-1,"outside_narrow_index":-1,"inside_min_separation_m":INF,"outside_min_separation_m":INF}
	var travelled := 0.0
	for step in range(station_count):
		var at := (index+step)%station_count
		result.inside_min_separation_m = minf(result.inside_min_separation_m,_inside_separation[at])
		result.outside_min_separation_m = minf(result.outside_min_separation_m,_outside_separation[at])
		if result.inside_narrow_index < 0 and _inside_separation[at] < required_separation_m:
			result.inside_narrow_index = at
		if result.outside_narrow_index < 0 and _outside_separation[at] < required_separation_m:
			result.outside_narrow_index = at
		travelled += reference_distances[at+1]-reference_distances[at]
		if travelled > distance_m:
			break
	return result

func summary() -> Dictionary:
	var result := {"ready":ready,"error":error,"station_count":station_count,"reference_length_m":reference_length_m,"units":"metres_seconds","model":"calibrated_caps_with_circular_braking","grooves":{}}
	if ready:
		for choice in [-1,0,1]:
			result.grooves[str(choice)] = {"length_m":profiles[choice].length_m,"lap_time_s":profiles[choice].lap_time_s}
	return result
