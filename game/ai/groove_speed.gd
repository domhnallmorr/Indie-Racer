extends RefCounted
## Passing forecast and optional track-authored groove speed costs.
var enabled := false
var forecast_ready := false
var weights := PackedFloat64Array()
var inside_weights := PackedFloat64Array()
var outside_delta_m := PackedFloat64Array()
var free_outward_m := 1.5
var full_outward_m := 7.0
var maximum_speed_loss := .08
var inside_exit_speed_loss := 0.0
var pass_preview_s := 6.0
var corners: Dictionary = {}
var attack_forecast_enabled := true
var tow_run_enabled := true
const NativeAi = preload("res://game/ai/native_ai.gd")
var forecast_reference: Script
var forecast_contexts := {}
var planning_active := false

func begin_planning() -> void:
	# All queries in this synchronous traffic update see the same live state.
	forecast_contexts.clear()
	planning_active = true

func end_planning() -> void:
	planning_active = false
	forecast_contexts.clear()

func configure(driver, directory: String, corner_data: Dictionary) -> void:
	enabled = false
	forecast_ready = false
	weights.clear()
	inside_weights.clear()
	outside_delta_m.clear()
	corners.clear()
	var path := directory+"groove_speed.json"
	if not FileAccess.file_exists(path):
		if driver.racecraft.enabled and driver.racecraft.forecast_pass_commitment and driver.native_speed_profile != null:
			# Configure neutral groove costs for the shared forecast.
			var neutral := PackedFloat64Array()
			neutral.resize(driver.race.size())
			var native: RefCounted = driver.native_speed_profile
			var configured: bool = native.configure_groove(neutral,neutral,free_outward_m,full_outward_m,0.0,neutral,0.0)
			assert(configured,"Native planner rejected neutral groove costs")
			if not configured:
				return
			if driver.racecraft.authored_corners:
				for region in corner_data.regions:
					var entry := int(region.entry_index)
					var exit_index := int(region.exit_index)
					corners[entry] = {"length":fposmod(driver.race_distances[exit_index]-driver.race_distances[entry],driver.race_length_m)}
			_configure_attack_geometry(driver)
		return
	var config = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not config is Dictionary or config.get("schema_version") != 1 or not driver.racecraft.authored_corners:
		push_error("Groove speed profile requires valid config and authored corners: "+path)
		return
	for key in ["free_outward_m","full_outward_m","maximum_speed_loss","corner_padding_m","corner_fade_m","pass_preview_s"]:
		var value = config.get(key)
		if not (value is float or value is int) or not is_finite(value) or value < 0:
			push_error("Invalid groove speed setting: "+key)
			return
	if config.full_outward_m <= config.free_outward_m or config.maximum_speed_loss >= .25 or config.corner_fade_m <= 0 or config.pass_preview_s <= 0:
		push_error("Invalid groove speed ranges: "+path)
		return
	free_outward_m = config.free_outward_m
	full_outward_m = config.full_outward_m
	maximum_speed_loss = config.maximum_speed_loss
	inside_exit_speed_loss = float(config.get("inside_exit_speed_loss",0.0))
	var outside_release_start := float(config.get("outside_release_start",.5))
	var outside_release_end := float(config.get("outside_release_end",1.0))
	if not is_finite(inside_exit_speed_loss) or inside_exit_speed_loss < 0 or inside_exit_speed_loss >= .1 or not is_finite(outside_release_start) or not is_finite(outside_release_end) or outside_release_start < 0 or outside_release_end > 1 or outside_release_start >= outside_release_end:
		push_error("Invalid groove entry/exit balance: "+path)
		return
	pass_preview_s = config.pass_preview_s
	var count: int = driver.race.size()
	weights.resize(count)
	weights.fill(0.0)
	inside_weights.resize(count)
	inside_weights.fill(0.0)
	outside_delta_m.resize(count)
	for at in range(count):
		var across: Vector3 = driver.racecraft.outer[at]-driver.racecraft.inner[at]
		var outward := Vector2(across.x,across.z).normalized()
		var offset: Vector3 = driver.racecraft.outside[at]-driver.race[at]
		outside_delta_m[at] = Vector2(offset.x,offset.z).dot(outward)
	for region in corner_data.regions:
		var entry := int(region.entry_index)
		var exit_index := int(region.exit_index)
		var length := fposmod(driver.race_distances[exit_index]-driver.race_distances[entry],driver.race_length_m)
		var steps := posmod(exit_index-entry,count)
		var samples: Array[int] = []
		for step in range(steps):
			var at := (entry+step)%count
			var distance := fposmod(driver.race_distances[at]-driver.race_distances[entry],driver.race_length_m)
			weights[at] = smoothstep(config.corner_padding_m,config.corner_padding_m+config.corner_fade_m,distance)*smoothstep(config.corner_padding_m,config.corner_padding_m+config.corner_fade_m,length-distance)
			# The outside car lifts on entry, then opens its radius and recovers
			# earlier. The committed low groove pays for its tighter exit.
			if config.has("outside_release_start"):
				weights[at] *= 1.0-smoothstep(outside_release_start,outside_release_end,distance/length)
			inside_weights[at] = smoothstep(.35,.65,distance/length)*smoothstep(config.corner_padding_m,config.corner_padding_m+config.corner_fade_m,length-distance)
			if step%12 == 0:
				samples.append(at)
		samples.append(exit_index)
		corners[entry] = {"length":length,"samples":samples}
	enabled = driver.native_speed_profile.configure_groove(weights,outside_delta_m,free_outward_m,full_outward_m,maximum_speed_loss,inside_weights,inside_exit_speed_loss)
	assert(enabled,"Native planner rejected groove speed geometry")
	_configure_attack_geometry(driver)

func _configure_attack_geometry(driver) -> void:
	var outward := PackedVector3Array()
	outward.resize(driver.race.size())
	for at in range(outward.size()):
		var across: Vector3 = driver.racecraft.outer[at]-driver.racecraft.inner[at]
		outward[at] = Vector3(across.x,0.0,across.z).normalized()
	forecast_ready = driver.native_speed_profile.configure_attack_geometry(
		driver.race,driver.racecraft.inside,driver.racecraft.outside,outward,driver.race_distances)
	assert(forecast_ready,"Native forecast rejected track geometry")

func speed_factor(at: int, choice: float) -> float:
	if not enabled:
		return 1.0
	if choice < 0:
		return 1.0-inside_exit_speed_loss*inside_weights[at]*smoothstep(0,1,-choice)
	return 1.0-maximum_speed_loss*weights[at]*smoothstep(free_outward_m,full_outward_m,maxf(0,choice)*outside_delta_m[at])

func effective_choice(driver) -> float:
	# Include the physical line: side-room steering can move a car high even
	# when its tactical target is RACE. An accepted outside move is previewed
	# before it completes, so the car can lift ahead of the corner.
	var outward: float = maxf(0,maxf(driver.racecraft.current_lane_choice(driver),maxf(driver.racecraft.lane,driver.racecraft.target_lane)))
	if outward > 0:
		return outward
	# Predict the exit cost for a committed low path, without charging normal
	# RACE tracking corrections as an intentional inside-groove decision.
	return minf(0,minf(driver.racecraft.lane,driver.racecraft.target_lane))

func limit(driver, fraction: float, choice: float) -> float:
	if not enabled or is_zero_approx(choice) or driver.mode != driver.Mode.RACING:
		return INF
	return driver.native_speed_profile.groove_speed_limit(driver.index,fraction,driver.pace_scale,driver.base_lap_target_s/maxf(.001,driver.target_lap_s()),choice,driver.car.speed_mps,driver.car.braking_limit,driver.braking_margin_m)

func corner_time(driver, samples: Array, choice: float, pace_fraction: float = 1.0) -> float:
	var seconds := 0.0
	for step in range(1,samples.size()):
		var before: int = samples[step-1]
		var at: int = samples[step]
		var midpoint: int = (before+posmod(at-before,driver.race.size())/2)%driver.race.size()
		var path: PackedVector3Array = driver.racecraft.outside if choice > 0 else driver.racecraft.inside
		var a: Vector3 = driver.race[before].lerp(path[before],absf(choice))
		var b: Vector3 = driver.race[at].lerp(path[at],absf(choice))
		var speed: float = driver._scaled_reference_speed(driver.reference_speeds[midpoint])*pace_fraction
		if driver.groove_speed.enabled:
			speed *= driver.groove_speed.speed_factor(midpoint,choice)
		seconds += a.distance_to(b)/maxf(8,speed)
	return seconds

func pass_viable(driver, candidate: float, leader: Node3D, gap: float) -> bool:
	if not forecast_ready or not attack_forecast_enabled or gap <= driver.racecraft.alongside_gap_m:
		return outside_pass_viable(driver,candidate,leader,gap)
	# The double-apex forecast applies only between Turn 4 and Turn 1.
	var craft = driver.racecraft
	if not craft.quad_oval_turn_one.is_empty() and not craft.is_quad_oval_approach(driver):
		return outside_pass_viable(driver,candidate,leader,gap)
	# A useful run can be forecast before the chaser needs to leave the wake.
	if gap > driver.racecraft.pull_out_gap(driver,leader,candidate):
		return false
	var rival := leader.get_node_or_null("Driver")
	if rival == null or not rival.has_method("_scaled_reference_speed"):
		# A human has no pace profile. Forecasts activated by groove costs
		# also need observed closure, with the usual outside-corner veto.
		var speed: float = driver.car.speed_mps
		var preview_s := minf(pass_preview_s,_attack_horizon(driver)/maxf(8.0,speed))
		var reaches_overlap: bool = (speed-leader.speed_mps)*preview_s >= gap-driver.racecraft.alongside_gap_m
		return reaches_overlap and outside_pass_viable(driver,candidate,leader,gap)
	var forecast := attack_forecast(driver,candidate,leader,gap)
	if candidate > 0 and craft.is_quad_oval_approach(driver) and not forecast.viable:
		# A run can still be building when the preview ends. Require real
		# closure and a forecast within one car length of overlap.
		var closing: float = driver.car.speed_mps-leader.speed_mps
		if closing > craft.closing_speed_mps and forecast.closing_mps > craft.closing_speed_mps and gap-forecast.gain_m <= 2.0*craft.alongside_gap_m:
			return outside_pass_viable(driver,candidate,leader,gap)
	return forecast.viable and outside_pass_viable(driver,candidate,leader,gap)

func _attack_horizon(driver) -> float:
	if corners.is_empty():
		return INF
	var entry: int = driver.racecraft.next_corner_indices[driver.index]
	if not corners.has(entry):
		return INF
	var to_entry := fposmod(driver.race_distances[entry]-driver.racecraft.own.x,driver.race_length_m)
	# A frontstretch pull-out can reach overlap well into the banked
	# complex. Account for the extra distance of the high groove too.
	if driver.racecraft.is_quad_oval_approach(driver):
		return to_entry+corners[entry].length*.75
	if to_entry/maxf(8.0,driver.car.speed_mps) > pass_preview_s:
		return INF
	return to_entry+corners[entry].length*.35

func _attack_snapshot(driver, start: float, tail: float) -> PackedFloat64Array:
	var car = driver.car
	var values: Dictionary = car.parameters.values
	var coefficient := .5*float(values.get("air_density_kg_m3",1.225))*float(values.get("drag_area_m2",.8))/maxf(1,float(values.get("mass_kg",700.0))+car.player_state.fuel_mass_kg())
	return PackedFloat64Array([start,car.speed_mps,driver.pace_scale,driver.base_lap_target_s/maxf(.001,driver.target_lap_s()),car.slipstream_speed_fraction,car.slipstream_drag_reduction,car.acceleration_limit,car.high_speed_acceleration_scale,coefficient,car.braking_limit,driver.braking_margin_m,tail,car.acceleration_start_kph,car.acceleration_end_kph])

func attack_forecast(driver, candidate: float, leader: Node3D, gap: float, tow_hold_s: float = 0.0) -> Dictionary:
	var rival = leader.get_node_or_null("Driver")
	if rival == null or not rival.has_method("_scaled_reference_speed") or not rival.groove_speed.forecast_ready:
		return {"viable":false,"gain_m":0.0,"seconds":0.0,"closing_mps":0.0}
	var craft = driver.racecraft
	var goal: float = craft.alongside_gap_m
	var horizon_m := _attack_horizon(driver)
	var key := leader.get_instance_id()
	var context: Dictionary = forecast_contexts.get(key,{}) if planning_active else {}
	if context.is_empty():
		var cap: float = rival.requested_speed if rival.traffic_reason.begins_with("collision_guard_") and rival.requested_speed > 0 else INF
		context = {"own":_attack_snapshot(driver,craft.own.x,craft.lane_blend_distance_m),"other":_attack_snapshot(rival,craft.own.x+gap,cap),"choice":rival.groove_speed.effective_choice(rival),"results":{}}
		if planning_active: forecast_contexts[key] = context
	var result_key := [candidate,gap,tow_hold_s]
	if context.results.has(result_key):
		return context.results[result_key]
	var own: PackedFloat64Array = context.own
	var other: PackedFloat64Array = context.other
	other[0] = craft.own.x+gap
	var choice: float = context.choice
	var values: PackedFloat64Array = driver.native_speed_profile.attack_forecast(rival.native_speed_profile,own,other,candidate,craft.lane,choice,gap,tow_hold_s,pass_preview_s,horizon_m,goal,craft.passing_tow_reserve_m,craft._traffic_braking(driver),rival.groove_speed.enabled)
	var result := {"viable":values[0]>0,"gain_m":values[1],"seconds":values[2],"closing_mps":values[3]}
	if planning_active: context.results[result_key] = result
	if NativeAi.verify:
		if forecast_reference == null:
			forecast_reference = load("res://tools/fixtures/attack_forecast_reference.gd")
		NativeAi.check_attack_forecast(result,forecast_reference.attack_forecast(driver,candidate,leader,gap,tow_hold_s))
	return result

const MIN_ATTACK_CLOSING_MPS := .2

func outside_pass_viable(driver, candidate: float, leader: Node3D, gap: float) -> bool:
	if not enabled or candidate <= 0 or gap <= driver.racecraft.alongside_gap_m:
		return true
	var craft = driver.racecraft
	var entry: int = craft.next_corner_indices[driver.index]
	if not corners.has(entry):
		return true
	var distance := fposmod(driver.race_distances[entry]-craft.own.x,driver.race_length_m)
	var own_speed: float = maxf(8,maxf(driver.car.speed_mps,driver.desired_speed_kph/3.6))
	var approach_s := distance/own_speed
	if approach_s > pass_preview_s:
		return true
	var gain_before_corner: float = (own_speed-leader.speed_mps)*approach_s
	var clearance: float = gap+craft._body_end_extent(driver.car,true)+craft._body_end_extent(leader,false)+craft.rear_merge_bumper_margin_m
	if gain_before_corner > clearance:
		return true # Enough momentum to complete the pass on the straight.
	var rival = leader.get_node_or_null("Driver")
	if rival == null or not rival.has_method("_scaled_reference_speed"):
		return false # No reliable corner forecast; keep the current groove.
	var samples: Array = corners[entry].samples
	var own_time := corner_time(driver,samples,candidate)
	# Preserve an observed slow leader (including traffic), without treating
	# straight-line tow speed as a permanent corner-speed advantage.
	var rival_fraction := clampf(leader.speed_mps/maxf(8,rival._scaled_reference_speed(rival.reference_speeds[rival.index])),.2,1.0)
	var rival_choice: float = rival.groove_speed.effective_choice(rival) if rival.groove_speed.enabled else rival.racecraft.lane
	var rival_time := corner_time(rival,samples,rival_choice,rival_fraction)
	var gain_through_corner: float = corners[entry].length*(1.0-own_time/maxf(.01,rival_time))
	return gain_before_corner+gain_through_corner > clearance
