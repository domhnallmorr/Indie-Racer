extends "res://game/ai/oval_driver.gd"
## ICR2-inspired reference speeds plus collision-aware kinematic path following.
## Reuses departure geometry, merge checks and progress tracking, not tyre physics.
var reference_speeds := PackedFloat64Array()
var tactical_speeds := PackedFloat64Array()
var pace_scale := 1.0
var reference_lap_s := 0.0
var base_lap_target_s := 0.0
var baseline_speed_scale := 1.0
var performance = preload("res://game/ai/icr2_performance.gd").new()
# Provisional player-data calibration: 35 gal / 105 kg cost 0.764 s per lap.
const FUEL_PACE_PENALTY_S_PER_GAL := 0.0218
var profile_ready := false
const NativeAi = preload("res://game/ai/native_ai.gd")
var native_speed_profile: RefCounted
var lane_speed_profiles: Dictionary = {}
var lane_speed_samples: Dictionary = {}
var groove_speed = preload("res://game/ai/groove_speed.gd").new()
var pit_profile: Dictionary = {}
var profile_error := ""
var profile_speed := 0.0
var requested_speed := 0.0
var current_line_error := 0.0
var reference_peak_speed := 0.0
var reference_min_speed := INF
var driver_speed_weighting := "legacy"
var tow_straight_weights := PackedFloat64Array()
var tow_pace_weights := PackedFloat64Array()
var tactical_pace_weights := PackedFloat64Array()
var tow_segment_lengths := PackedFloat64Array()
@export_enum("15 Hz:15", "30 Hz:30", "60 Hz:60") var speed_plan_hz := 30
@export_enum("15 Hz:15", "30 Hz:30", "60 Hz:60") var steering_plan_hz := 30
var planning_full_rate_safety := false
var speed_plan_updates := 0
var steering_plan_updates := 0
var driving_plan_mode := -1
var driving_plan_ghost := false
var cached_profile_speed := 0.0
var steering_from := 0.0
var steering_target := 0.0
var steering_blend_seconds := 0.0
var driving_curvature := 0.0
var profile_planner: RefCounted
var profile_planner_directory := ""
var profile_planner_error := ""
var steering_lookahead_base_m := 4.0
var steering_lookahead_time_s := .22
var steering_lookahead_max_m := 22.0
var ai_max_dirty_air_speed_loss := preload("res://game/vehicle/slipstream.gd").DEFAULT_AI_MAX_DIRTY_AIR_SPEED_LOSS
var cold_tyre_penalty_scale := 1.0

func configure_performance(sampled: Dictionary, profile: Dictionary) -> void:
	super.configure_performance(sampled,profile)
	# Match the native planner's supported 0–10% loss range; missing/invalid
	# values reset to the default when configuring a different track.
	ai_max_dirty_air_speed_loss = preload("res://game/vehicle/slipstream.gd").DEFAULT_AI_MAX_DIRTY_AIR_SPEED_LOSS
	var dirty_loss = profile.get("ai_max_dirty_air_speed_loss",ai_max_dirty_air_speed_loss)
	if (dirty_loss is float or dirty_loss is int) and is_finite(dirty_loss) and dirty_loss >= 0.0 and dirty_loss <= 0.1:
		ai_max_dirty_air_speed_loss = float(dirty_loss)
	else:
		push_warning("Invalid ai_max_dirty_air_speed_loss; using 3% default")
	cold_tyre_penalty_scale = 1.0
	var cold_scale = profile.get("cold_tyre_penalty_scale",1.0)
	if (cold_scale is float or cold_scale is int) and is_finite(cold_scale) and cold_scale >= 0.0:
		cold_tyre_penalty_scale = float(cold_scale)
	else:
		push_warning("Invalid cold_tyre_penalty_scale; using default cold tyre penalty")
	speed_plan_hz = int(profile.get("speed_plan_hz",30))
	steering_plan_hz = int(profile.get("steering_plan_hz",30))
	planning_full_rate_safety = bool(profile.get("planning_full_rate_safety",false))
	# Tracks may override the shared hybrid cadence in their profile.
	for argument in OS.get_cmdline_user_args():
		if argument in ["--ai-plan-hz=30","--ai-plan-hz=60"]:
			speed_plan_hz = int(argument.get_slice("=",1))
			steering_plan_hz = speed_plan_hz
	if "--ai-plan-guarded" in OS.get_cmdline_user_args(): planning_full_rate_safety = true
	if "--ai-plan-strict" in OS.get_cmdline_user_args(): planning_full_rate_safety = false

func configure(vehicle: Node3D, race_data: Dictionary, delay: float, record_telemetry: bool = false) -> void:
	# Reconfiguration must not retain an observer for previous track data.
	_close_profile_planner()
	profile_planner_directory = ""
	if is_in_group("profile_ai_drivers"): remove_from_group("profile_ai_drivers")
	# Parent diagnostic columns describe pedal/tyre controls, so use our own schema.
	super.configure(vehicle,race_data,delay,false)
	lane_speed_profiles.clear()
	lane_speed_samples.clear()
	car.ai_max_dirty_air_speed_loss = ai_max_dirty_air_speed_loss
	# race.lp remains the clean-air pace reference.  The aligned PASS1/PASS2
	# geometry from the corridor supplies tactical alternatives while racing.
	# Legacy oval profiles use the full car-centre corridor. A fixed 8 m
	# limit would brake on Michigan's low racing line after centring it.
	racecraft.road_edge_speed_start_m = 8.0 if racecraft.physical_corridor_width else INF
	var path: String = race_data.profile_directory
	for argument in OS.get_cmdline_user_args():
		if argument == "--ai-draft-line-seeking=on": racecraft.draft_line_seeking_enabled = true
	var profile = JSON.parse_string(FileAccess.get_file_as_string(path+"race.lp.json"))
	var pit = JSON.parse_string(FileAccess.get_file_as_string(path+"pit_out.lp.json"))
	if not profile is Dictionary or not pit is Dictionary:
		profile_error = "Missing ICR2 profiles"
		push_error(profile_error)
		return
	if profile.get("schema_version") != 1 or pit.get("schema_version") != 1:
		profile_error = "Unsupported ICR2 profile schema"
		push_error(profile_error)
		return
	for key in ["departure_kph", "cruise_kph", "merge_acceleration_m"]:
		var value = pit.get(key)
		if not (value is float or value is int) or not is_finite(value) or value <= 0:
			profile_error = "Invalid pit-out profile: "+key
			push_error(profile_error)
			return
	var exit_curve = pit.get("exit_speed_by_remaining_m",[])
	var previous_distance := -1.0
	if not exit_curve is Array:
		profile_error = "Invalid pit-out speed curve"
		push_error(profile_error)
		return
	for sample in exit_curve:
		if not sample is Array or sample.size() != 2 or not (sample[0] is float or sample[0] is int) or not (sample[1] is float or sample[1] is int):
			profile_error = "Invalid pit-out speed sample"
			push_error(profile_error)
			return
		if not is_finite(float(sample[0])) or not is_finite(float(sample[1])) or sample[0] <= previous_distance or sample[0] <= 0 or sample[1] <= 0:
			profile_error = "Invalid pit-out speed curve order or value"
			push_error(profile_error)
			return
		previous_distance = sample[0]
	if profile.get("reference_points") != race_data.points or profile.get("speed_mps",[]).size() != race.size():
		profile_error = "ICR2 profile is stale; rebuild it for the current racing line"
		push_error(profile_error)
		return
	for value in profile.speed_mps:
		if not (value is float or value is int) or not is_finite(value) or value <= 0:
			profile_error = "Invalid ICR2 reference speed"
			push_error(profile_error)
			return
		reference_speeds.append(value)
		reference_peak_speed = maxf(reference_peak_speed,value)
		reference_min_speed = minf(reference_min_speed,value)
	if profile.has("tactical_speed_mps"):
		if profile.tactical_speed_mps.size() != race.size():
			profile_error = "Tactical speed profile does not match racing line"
			push_error(profile_error)
			return
		for value in profile.tactical_speed_mps:
			if not (value is float or value is int) or not is_finite(value) or value <= 0:
				profile_error = "Invalid tactical reference speed"
				push_error(profile_error)
				return
			tactical_speeds.append(value)
	if profile.has("lane_speed_mps"):
		if not profile.lane_speed_mps is Dictionary:
			profile_error = "Invalid lane speed profiles"
			return
		for side in ["inside","outside"]:
			var values: Variant = profile.lane_speed_mps.get(side)
			if not values is Array or values.size() != race.size():
				profile_error = "Lane speed profile does not match racing line"
				return
			var samples := PackedFloat64Array()
			for i in range(values.size()):
				var value: Variant = values[i]
				if not (value is float or value is int) or not is_finite(value) or value <= 0 or value > reference_speeds[i]+.00001:
					profile_error = "Invalid lane reference speed"
					return
				samples.append(value)
			lane_speed_samples[side] = samples
	pit_profile = pit
	for key in ["steering_lookahead_base_m","steering_lookahead_time_s","steering_lookahead_max_m"]:
		var value = profile.get(key,get(key))
		if not (value is float or value is int) or not is_finite(value) or value <= 0:
			profile_error = "Invalid steering lookahead: "+key
			push_error(profile_error)
			return
		set(key,float(value))
	var entry: Dictionary = car.get_meta("roster_entry")
	if float(profile.get("reference_lap_s",0)) <= 0 or float(entry.get("icr2_lap_s",0)) <= 0:
		profile_error = "ICR2 lap targets must be positive"
		push_error(profile_error)
		return
	reference_lap_s = float(profile.reference_lap_s)
	var baseline = profile.get("baseline_speed_scale",1.0)
	if not (baseline is float or baseline is int) or not is_finite(baseline) or baseline <= 0:
		profile_error = "Invalid baseline speed scale"
		push_error(profile_error)
		return
	baseline_speed_scale = float(baseline)
	base_lap_target_s = float(entry.get("icr2_lap_s",reference_lap_s))
	# Legacy roster times are calibrated to Mile Oval. Other tracks preserve
	# those relative driver differences around their own track profile pace.
	if float(profile.get("roster_reference_lap_s",0)) > 0:
		base_lap_target_s *= reference_lap_s/float(profile.roster_reference_lap_s)
	var spread := float(profile.get("driver_pace_spread",1.0))
	driver_speed_weighting = str(profile.get("driver_speed_weighting","legacy"))
	if not is_finite(spread) or spread < 0.0 or spread > 3.0 or driver_speed_weighting not in ["legacy","profile_range"]:
		profile_error = "Invalid driver pace calibration"
		push_error(profile_error)
		return
	var uncompressed_target := base_lap_target_s
	base_lap_target_s = lerpf(reference_lap_s,base_lap_target_s,spread)
	pace_scale = reference_lap_s/base_lap_target_s
	var track_id := path.trim_suffix("/").get_base_dir().get_file()
	var straight_path := path+"straight_speed.json"
	if FileAccess.file_exists(straight_path):
		var straight_profile = JSON.parse_string(FileAccess.get_file_as_string(straight_path))
		if not straight_profile is Dictionary or straight_profile.get("schema_version") != 1 or not car.configure_straight_performance(straight_profile,str(entry.id),float(ratings.throttle)):
			profile_error = "Invalid straight speed profile: "+straight_path
			push_error(profile_error)
			return
	# Apply the track's roster spread to qualifying and race baselines alike.
	var qualifying_scale := uncompressed_target*spread/base_lap_target_s
	performance.configure(int(ratings.variation_seed),str(entry.id),float(ratings.consistency),entry.get("icr2_performance",{}),track_id,qualifying_scale)
	_cache_tow_profile()
	groove_speed.configure(self,path,race_data.get("corner_regions",{}))
	profile_ready = true
	profile_planner_directory = path
	if racecraft.enabled: add_to_group("profile_ai_drivers")
	_configure_profile_planner_option()
	set_telemetry_recording(record_telemetry)

func _start_telemetry() -> void:
	_open_telemetry("icr2", "time_s,mode,index,x_m,y_m,z_m,speed_kph,profile_kph,target_kph,line_error_m,reason,racecraft,lane,target_lane,opponent,passes,grounded,vertical_mps,collisions,floor_normal_x,floor_normal_y,floor_normal_z,weekend_offset,aptitude_offset,stint_offset,race_form_offset,race_shape,race_distance_fraction,race_trend_offset,performance_offset")

func _configure_profile_planner_option() -> void:
	var directory := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--ai-planner-log-dir=") or argument.begins_with("--indy-planner-log-dir="):
			directory = argument.get_slice("=",1)
	set_profile_planner_mode("active",directory)

func _close_profile_planner() -> void:
	if profile_planner != null:
		profile_planner.close()
		profile_planner = null

func set_profile_planner_mode(requested: String, directory: String = "") -> bool:
	# Active profile selection is the only supported driving policy.
	# Reject retired comparison modes without disturbing a running planner.
	if requested != "active":
		return false
	_close_profile_planner()
	profile_planner_error = ""
	if not profile_ready or not racecraft.enabled:
		profile_planner_error = "requires_valid_profile_and_corridor"
		return false
	var observer = preload("res://game/ai/profile_planner_shadow.gd").new()
	observer.mode = "active"
	var configured: bool = observer.configure(self,directory)
	# Optional diagnostic storage must not prevent driving with valid profiles.
	if not configured and not observer.adapter.ready:
		profile_planner_error = observer.error
		observer.close()
		return false
	profile_planner = observer
	return true

func profile_planner_choice(legacy_choice: float, delta: float) -> float:
	return legacy_choice if profile_planner == null else profile_planner.active_choice(self,legacy_choice,delta)

func profile_outside_approach_allowed(wait_s: float = 0.0) -> bool:
	return profile_planner != null and profile_planner.outside_approach_allowed(self,wait_s)

func profile_planner_applied() -> void:
	if profile_planner != null and profile_planner.mode == "active": profile_planner.applied(self)

func get_profile_planner_status() -> Dictionary:
	return {"mode":"off","error":profile_planner_error} if profile_planner == null else profile_planner.status()

func _exit_tree() -> void:
	_close_profile_planner()
	super._exit_tree()

func _drive_step(delta: float) -> void:
	if car == null or not profile_ready:
		return
	elapsed += delta
	car.update_slipstream(delta)
	_update_performance(delta)
	if race_pit_cycle and race_plan.update(self,delta):
		return
	if _update_race_service():
		car.reference_step(delta,0,0)
		return
	_update_car_collisions()
	if mode == Mode.WAITING:
		if (not (practice_cycle or race_pit_cycle) or practice_session.status == practice_session.Status.RUNNING) and elapsed >= release_delay and _departure_clear():
			mode = Mode.PIT_EXIT
			if practice_cycle or race_pit_cycle:
				car.player_state.request_departure()
		else:
			car.reference_step(delta,0,0)
			return
	var position: Vector3 = car.track.to_local(car.global_position)
	_update_index(position)
	if _update_practice_cycle():
		return
	_advance_traffic(delta)
	_update_driving_plan(position,delta)
	if mode == Mode.FORMATION:
		desired_speed_kph = formation_speed_kph
		requested_speed = _scheduled_traffic_speed(formation_speed_kph/3.6)
		car.reference_step(delta,requested_speed,driving_curvature)
		return
	profile_speed = cached_profile_speed
	if mode == Mode.RACING:
		max_line_error_m = maxf(max_line_error_m,current_line_error)
	if current_line_error > 3:
		profile_speed *= clampf(1-(current_line_error-3)*.12,.3,1)
	desired_speed_kph = profile_speed*3.6
	requested_speed = _scheduled_traffic_speed(profile_speed)
	requested_speed = lapped_traffic.apply(self,requested_speed,delta)
	if mode == Mode.PIT_EXIT and not merge_blocker.is_empty():
		traffic_reason = "merge_yield_"+merge_blocker
	car.reference_step(delta,requested_speed,driving_curvature)
	if diagnostic != null:
		log_elapsed += delta
		log_flush_elapsed += delta
		if log_elapsed >= .1:
			log_elapsed = 0
			var support_normal: Vector3 = car.road_support_normal()
			pending_log_rows.append("%f,%d,%d,%f,%f,%f,%f,%f,%f,%f,%s,%s,%f,%f,%s,%d,%d,%f,%d,%f,%f,%f" % [elapsed,mode,index,position.x,position.y,position.z,car.speed_mps*3.6,profile_speed*3.6,requested_speed*3.6,current_line_error,traffic_reason,racecraft.state,racecraft.lane,racecraft.target_lane,racecraft.traffic_target_name(),racecraft.passes,int(car.has_road_support()),car.velocity.y,car.movement_contact_count(),support_normal.x,support_normal.y,support_normal.z])
			var qualifying: bool = car.player_state.session != null and car.player_state.session.session_type == car.player_state.session.SessionType.QUALIFYING
			var race_fraction := performance_race_fraction()
			pending_log_rows[-1] += ",%f,%f,%f,%f,%s,%f,%f,%f" % [performance.weekend,performance.qualifying_aptitude if qualifying else performance.race_aptitude,0.0 if qualifying else performance.stint,0.0 if qualifying else performance.race_form,performance.RACE_SHAPE_NAMES[performance.race_shape],race_fraction,performance.trend_offset(race_fraction),performance_pace_offset()]
		if log_flush_elapsed >= 1:
			_flush_diagnostic()
			log_flush_elapsed = 0

func _update_driving_plan(position: Vector3, delta: float, physics_tick: int = -1) -> void:
	var tick := simulation_tick if physics_tick < 0 else physics_tick
	var hz := simulation_hz()
	var changed := driving_plan_mode != int(mode) or driving_plan_ghost != car_ghost
	# Keep pit entry/exit geometry and merge decisions responsive at full rate.
	var full_rate := planning_full_rate_safety and mode not in [Mode.RACING,Mode.FORMATION]
	if planning_full_rate_safety and mode == Mode.RACING and (speed_plan_hz < hz or steering_plan_hz < hz) and racecraft != null:
		# Reuse the traffic snapshot: no extra projections or physics queries.
		# Close battles need immediate path corrections and speed planning.
		for other in racecraft.nearby:
			if absf(other.gap) < 20.0 and absf(other.lateral-racecraft.own.y) < 4.0:
				full_rate = true
				break
	var speed_interval := maxi(1,roundi(float(hz)/maxi(1,speed_plan_hz)))
	var steering_interval := maxi(1,roundi(float(hz)/maxi(1,steering_plan_hz)))
	if changed or full_rate or posmod(tick,steering_interval) == posmod(traffic_phase,steering_interval):
		steering_plan_updates += 1
		steering_from = driving_curvature
		steering_target = _sample_steering_curvature(position)
		steering_blend_seconds = 0.0
		if changed or full_rate or steering_interval == 1:
			steering_from = steering_target
	if changed or full_rate or posmod(tick,speed_interval) == posmod(traffic_phase,speed_interval):
		speed_plan_updates += 1
		cached_profile_speed = formation_speed_kph/3.6 if mode == Mode.FORMATION else (_pit_entry_speed() if mode == Mode.PIT_ENTRY else (_pit_exit_speed() if mode == Mode.PIT_EXIT else _planned_speed()))
	steering_blend_seconds += delta
	driving_curvature = lerpf(steering_from,steering_target,clampf(steering_blend_seconds/(float(steering_interval)/hz),0.0,1.0))
	driving_plan_mode = int(mode)
	driving_plan_ghost = car_ghost

func _street_lane_point(at: int, side_bounds: Vector3 = Vector3(INF,INF,INF)) -> Vector3:
	var point := race[at]
	var choice: float = racecraft.lane
	if absf(choice) > .0001:
		point = point.lerp(racecraft.inside[at] if choice < 0 else racecraft.outside[at],absf(choice))
	if racecraft.launch_weight > 0.0:
		var half: float = racecraft.lateral_half_width(racecraft.inner[at],racecraft.outer[at])
		var formation: Vector3 = racecraft.inner[at].lerp(racecraft.outer[at],clampf((racecraft.launch_lateral_m+half)/(2.0*half),0,1))
		point = point.lerp(formation,racecraft.launch_weight)
	# Alongside protection can displace RACE as much as a passing lane. Use
	# that same protected path for progress and steering, including in a pack.
	if side_bounds.x == INF:
		side_bounds = racecraft._side_room_bounds(self)
	# This is an exact vertex: avoid two path binary searches per candidate.
	return racecraft.clamp_corridor_point(point,racecraft.inner[at],racecraft.outer[at],side_bounds)

func _update_index(position: Vector3) -> void:
	if not racecraft.enabled or not racecraft.physical_corridor_width or mode != Mode.RACING:
		super._update_index(position)
		return
	# A tight bend's outside line can be several metres from RACE along the
	# direction of travel too. Track progress on the selected path, otherwise
	# projection onto RACE can aim behind a car correctly holding a passing lane.
	var best := INF
	var nearest := index
	var side_bounds: Vector3 = racecraft._side_room_bounds(self)
	if side_bounds.z == 0.0 and absf(racecraft.lane) <= .0001 and racecraft.launch_weight <= 0.0:
		super._update_index(position)
		return
	# A blended or traffic-clamped lane point lies within this radius of
	# its reference vertex. Skip it only when it cannot beat the current best.
	var search_radius_squared := INF
	for step in range(-2,35):
		var candidate := posmod(index+step,race.size())
		if position.distance_squared_to(race[candidate]) > search_radius_squared:
			continue
		var error := position.distance_squared_to(_street_lane_point(candidate,side_bounds))
		if error < best:
			best = error
			nearest = candidate
			var radius := sqrt(best) + float(racecraft.max_lane_offset_m) + .001
			search_radius_squared = radius * radius
	if index > race.size()-35 and nearest < 35:
		laps += 1
	index = nearest

func _sample_steering_curvature(position: Vector3) -> float:
	if mode == Mode.FORMATION:
		var formation_target: Vector3 = car.track.to_global(_formation_ahead(_steering_lookahead()))
		var formation_offset: Vector3 = car.global_basis.inverse()*(formation_target-car.global_position)
		formation_offset.y = 0
		return -2.0*formation_offset.x/maxf(formation_offset.length_squared(),1)
	var points := race if mode == Mode.RACING else route
	var closest := Geometry3D.get_closest_point_to_segment(position,points[index],points[(index+1)%points.size()])
	var origin_offset := closest.distance_to(points[index])
	var side_bounds := Vector3(INF,INF,INF)
	if mode == Mode.RACING and racecraft.enabled:
		side_bounds = racecraft._side_room_bounds(self)
	if mode == Mode.RACING and racecraft.enabled and racecraft.physical_corridor_width:
		var a := _street_lane_point(index,side_bounds)
		var b := _street_lane_point((index+1)%race.size(),side_bounds)
		var fraction := clampf((position-a).dot(b-a)/maxf(a.distance_squared_to(b),.001),0,1)
		origin_offset = fraction*race[index].distance_to(race[(index+1)%race.size()])
	# race.lp supplies the common longitudinal speed coordinate, but its PASS1/
	# PASS2 alternatives are intentionally laterally displaced.  Measure the
	# existing off-line safety correction from the selected blended path instead
	# of treating a correctly held passing line as a tracking failure.
	var intended_point: Vector3 = racecraft.ahead(self,origin_offset,side_bounds) if mode == Mode.RACING else closest
	current_line_error = Vector2(position.x-intended_point.x,position.z-intended_point.z).length()
	var lookahead := _steering_lookahead()
	var target_point: Vector3 = racecraft.ahead(self,origin_offset+lookahead,side_bounds) if mode == Mode.RACING else _ahead(origin_offset+lookahead)
	var target: Vector3 = car.track.to_global(target_point)
	var offset: Vector3 = car.global_basis.inverse()*(target-car.global_position)
	offset.y = 0
	return -2.0*offset.x/maxf(offset.length_squared(),1)

func _steering_lookahead() -> float:
	return clampf(steering_lookahead_base_m+car.speed_mps*steering_lookahead_time_s,minf(5.0,steering_lookahead_base_m+1.0),steering_lookahead_max_m)

func _planned_speed() -> float:
	# Authored pit routes remain in the controller; shared speed math is native.
	if mode == Mode.PIT_EXIT:
		var position: Vector3 = car.track.to_local(car.global_position)
		var segment := route[mini(index+1,route.size()-1)]-route[index]
		var offset := clampf((position-route[index]).dot(segment.normalized()),0,segment.length())
		return _merge_route_speed(index,route_distances[-1]-route_distances[index]-offset)
	if native_speed_profile == null:
		return 0.0
	var position: Vector3 = car.track.to_local(car.global_position)
	var segment := race[(index+1)%race.size()]-race[index]
	var fraction := clampf((position-race[index]).dot(segment)/maxf(segment.length_squared(),.001),0,1)
	var tactical: bool = not tactical_speeds.is_empty() and (maxf(absf(racecraft.lane),absf(racecraft.target_lane)) > .01 or racecraft.launch_weight > 0.0 or racecraft._side_room_bounds(self).z > 0.0)
	if not lane_speed_profiles.is_empty(): tactical = false
	var tailwind: float = car.tailwind_mps() if mode == Mode.RACING else 0.0
	var next := (index+1)%race.size()
	var reference := lerpf(reference_speeds[index],reference_speeds[next],fraction)
	# At fixed power, P is proportional to ground speed times airspeed squared.
	# Around still air, ground speed changes by 2/3 of the along-track wind.
	# Share the tow planner's straight mask and braking preview for speed gains.
	var wind_speed_delta := (2.0/3.0)*tailwind
	var planner_tow: float = car.slipstream_speed_fraction+maxf(0.0,wind_speed_delta)/maxf(reference,1.0)
	var result: float = native_speed_profile.planned_speed(index,fraction,segment.length(),pace_scale,base_lap_target_s,target_lap_s(),racecraft.speed_factor(),tactical,mode == Mode.RACING,planner_tow,car.dirty_air_speed_loss(),car.speed_mps,car.braking_limit,braking_margin_m)
	if not lane_speed_profiles.is_empty() and mode == Mode.RACING:
		# Physical position includes launch and alongside displacement. A target
		# lane or nearby car alone must not switch on a worst-of-all-lanes cap.
		var choice: float = racecraft.current_lane_choice(self)
		if absf(choice) > .00001:
			var selected: RefCounted = lane_speed_profiles["inside" if choice < 0 else "outside"]
			var cap: float = selected.planned_speed(index,fraction,segment.length(),pace_scale,base_lap_target_s,target_lap_s(),racecraft.speed_factor(),true,true,planner_tow,car.dirty_air_speed_loss(),car.speed_mps,car.braking_limit,braking_margin_m)
			result = lerpf(result,minf(result,cap),absf(choice))
	if NativeAi.verify and lane_speed_profiles.is_empty():
		var expected: float = NativeAi.verification_reference.planned_speed(self,planner_tow)
		NativeAi.check_speed(result,expected)
	var power: float = car.player_state.fuel_power_scale()
	if wind_speed_delta < 0.0 or power < 1.0:
		var straight_weight := lerpf(tow_straight_weights[index],tow_straight_weights[next],fraction)
		var straight_target := _scaled_reference_speed(reference)*racecraft.speed_factor()
		# Drag-limited speed scales with the cube root of engine power.
		var power_delta := pow(power,1.0/3.0)-1.0
		var straight_cap := straight_target*(1.0+(planner_tow+power_delta)*straight_weight)+minf(wind_speed_delta,0.0)*straight_weight
		result = minf(result,maxf(0.0,straight_cap))
	if groove_speed.enabled and mode == Mode.RACING:
		var choice: float = groove_speed.effective_choice(self)
		var cap: float = groove_speed.limit(self,fraction,choice)
		if NativeAi.verify:
			var expected_cap: float = NativeAi.verification_reference.groove_speed_limit(self,fraction,choice)
			NativeAi.check_speed(minf(result,cap),minf(result,expected_cap))
		result = minf(result,cap)
	return result

func passing_lane_viable(candidate: float, leader: Node3D, gap: float) -> bool:
	return groove_speed.pass_viable(self,candidate,leader,gap)

func tow_run_viable(candidate: float, leader: Node3D, gap: float, hold_s: float) -> bool:
	if not groove_speed.forecast_ready or not groove_speed.attack_forecast_enabled or not groove_speed.tow_run_enabled:
		return false
	return groove_speed.attack_forecast(self,candidate,leader,gap,hold_s).viable and groove_speed.outside_pass_viable(self,candidate,leader,gap)

func _cache_tow_profile() -> void:
	tow_straight_weights.resize(race.size())
	tow_pace_weights.resize(race.size())
	tow_segment_lengths.resize(race.size())
	tactical_pace_weights.resize(tactical_speeds.size())
	for at in range(tactical_speeds.size()):
		tactical_pace_weights[at] = _reference_straight_weight(tactical_speeds[at])
	for at in range(race.size()):
		tow_straight_weights[at] = _tow_straight_weight(at)
		tow_pace_weights[at] = _reference_straight_weight(reference_speeds[at])
		tow_segment_lengths[at] = race[posmod(at-1,race.size())].distance_to(race[at])
	native_speed_profile = NativeAi.create_speed_profile()
	if native_speed_profile != null:
		var configured: bool = native_speed_profile.configure(reference_speeds,tactical_speeds,tow_straight_weights,tow_pace_weights,tactical_pace_weights,tow_segment_lengths,driver_speed_weighting == "profile_range",reference_min_speed,reference_peak_speed)
		assert(configured,"Native speed profile rejected track data")
		for side in lane_speed_samples:
			var samples: PackedFloat64Array = lane_speed_samples[side]
			var weights := PackedFloat64Array()
			for value in samples: weights.append(_reference_straight_weight(value))
			var planner: RefCounted = NativeAi.create_speed_profile()
			# Release builds skip assertions. Configure both lanes unconditionally,
			# falling back to the shared tactical cap if either lane is invalid.
			if planner == null or not planner.configure(reference_speeds,samples,tow_straight_weights,tow_pace_weights,weights,tow_segment_lengths,driver_speed_weighting == "profile_range",reference_min_speed,reference_peak_speed):
				lane_speed_profiles.clear()
				push_error("Native speed profile rejected the %s lane" % side)
				return
			lane_speed_profiles[side] = planner

func _tow_straight_weight(at: int) -> float:
	# Use a broad stencil to avoid tiny vertex noise on authored straights.
	var before := race[posmod(at-3,race.size())]
	var centre := race[at]
	var after := race[(at+3)%race.size()]
	var length := (before.distance_to(centre)+centre.distance_to(after))*.5
	var bend := ((after-centre).normalized()-(centre-before).normalized()).length()/maxf(length,.001)
	return 1.0-smoothstep(.0005,.004,bend)

func _scaled_reference_speed(reference: float, fuel_scale: float = -1.0) -> float:
	# Driver ratings retain their guarded straight-line variation. Fuel is a
	# shared car effect, so its time-derived scale applies across the profile.
	var driver_scale := lerpf(pace_scale,clampf(pace_scale,.98,1.02),_reference_straight_weight(reference))
	if fuel_scale < 0.0:
		fuel_scale = base_lap_target_s/maxf(.001,target_lap_s())
	return reference*driver_scale*fuel_scale

func _reference_straight_weight(reference: float) -> float:
	var straight_weight := smoothstep(.85,.98,reference/maxf(reference_peak_speed,1.0))
	# Flat-out ovals have a narrow speed range. Normalise within that profile
	# so corner ratings still matter instead of every sample becoming a straight.
	if driver_speed_weighting == "profile_range":
		straight_weight = smoothstep(.2,.85,(reference-reference_min_speed)/maxf(reference_peak_speed-reference_min_speed,.001))
	return straight_weight

func _update_performance(delta: float) -> void:
	var session = car.player_state.session
	if session == null or session.session_type == session.SessionType.QUALIFYING or session.status != session.Status.RUNNING or mode != Mode.RACING:
		return
	if session.race_control != null and session.race_control.active():
		return
	performance.advance(delta,car.player_state.tyre_set_id,reference_lap_s)

func performance_pace_offset() -> float:
	var session = car.player_state.session
	return performance.offset(session != null and session.session_type == session.SessionType.QUALIFYING,performance_race_fraction())

func performance_race_fraction() -> float:
	var session = car.player_state.session
	if session == null or session.session_type != session.SessionType.RACE or session.race_control == null:
		return -1.0
	return session.race_control.performance_race_fraction()

func fuel_pace_penalty_s() -> float:
	return maxf(0.0,car.player_state.fuel_gal)*FUEL_PACE_PENALTY_S_PER_GAL

func target_lap_s() -> float:
	# Apply track baseline and difficulty after driver/fuel/tyre calibration so
	# the straight-line rating clamp cannot cancel them. Shared by native speed
	# planning, groove limits and the tow braking preview.
	return (base_lap_target_s*(1.0+performance_pace_offset())+fuel_pace_penalty_s()+tyre_pace_penalty_s())/(baseline_speed_scale*strength_speed_scale)

func tyre_pace_penalty_s() -> float:
	var state = car.player_state
	var curve := 0.0
	if state.tyre_wear_active():
		# Cap the time reference on long circuits so tyre degradation stays
		# monotonic rather than amplifying this character beyond the wear model.
		curve = minf(base_lap_target_s,40.0)*performance.tyre_curve_offset(state.tyre_condition)
	return maxf(0.0,state.tyre_pace_penalty_s(cold_tyre_penalty_scale)+curve)

func effective_pace_scale() -> float:
	return reference_lap_s/maxf(.001,target_lap_s())

func _merge_route_speed(at_index: int, remaining: float) -> float:
	var join_speed := _scaled_reference_speed(reference_speeds[route_join_index])
	var request := lerpf(float(pit_profile.cruise_kph)/3.6,join_speed,clampf(1-remaining/float(pit_profile.merge_acceleration_m),0,1))
	var curve: Array = pit_profile.get("exit_speed_by_remaining_m",[])
	if not curve.is_empty():
		var distance := 0.0
		var speed := join_speed
		request = float(curve[-1][1])/3.6
		for sample in curve:
			if remaining <= float(sample[0]):
				request = lerpf(speed,float(sample[1])/3.6,clampf((remaining-distance)/(float(sample[0])-distance),0,1))
				break
			distance = float(sample[0])
			speed = float(sample[1])/3.6
	if at_index < 21: request = minf(request,float(pit_profile.departure_kph)/3.6)
	return request
