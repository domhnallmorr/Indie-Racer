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
@export_enum("15 Hz:15", "30 Hz:30", "60 Hz:60") var speed_plan_hz := 60
@export_enum("15 Hz:15", "30 Hz:30", "60 Hz:60") var steering_plan_hz := 60
var planning_full_rate_safety := true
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

func configure_performance(sampled: Dictionary, profile: Dictionary) -> void:
	super.configure_performance(sampled,profile)
	speed_plan_hz = int(profile.get("speed_plan_hz",60))
	steering_plan_hz = int(profile.get("steering_plan_hz",60))
	planning_full_rate_safety = bool(profile.get("planning_full_rate_safety",true))
	# Indianapolis stores its measured hybrid cadence in the track profile.
	for argument in OS.get_cmdline_user_args():
		if argument in ["--ai-plan-hz=30","--ai-plan-hz=60"]:
			speed_plan_hz = int(argument.get_slice("=",1))
			steering_plan_hz = speed_plan_hz
	if "--ai-plan-guarded" in OS.get_cmdline_user_args(): planning_full_rate_safety = true
	if "--ai-plan-strict" in OS.get_cmdline_user_args(): planning_full_rate_safety = false

func configure(vehicle: Node3D, race_data: Dictionary, delay: float, record_telemetry: bool = false) -> void:
	# Reconfiguration must not retain an observer for previous track data.
	set_profile_planner_mode("off")
	profile_planner_directory = ""
	if is_in_group("indy_profile_drivers"): remove_from_group("indy_profile_drivers")
	# Parent diagnostic columns describe pedal/tyre controls, so use our own schema.
	super.configure(vehicle,race_data,delay,false)
	# race.lp remains the clean-air pace reference.  The aligned PASS1/PASS2
	# geometry from the corridor supplies tactical alternatives while racing.
	# The reference controller's calibrated clean-air path reaches about 7.2 m
	# from centre on this 8 m car-centre corridor.  Preserve that proven margin;
	# the general bicycle driver keeps its more conservative 7 m response.
	racecraft.road_edge_speed_start_m = 8.0
	var path: String = race_data.profile_directory
	# Indianapolis driving trial: 50% more AI drag benefit; player tow and
	# wake geometry stay shared and unchanged. Ctrl+F9 restores standard tow.
	car.ai_draft_scale = 1.5 if path == "res://content/tracks/indianapolis/ai/" else 1.0
	racecraft.draft_line_seeking_enabled = path != "res://content/tracks/indianapolis/ai/"
	racecraft.reconsider_inside_exit = path == "res://content/tracks/indianapolis/ai/"
	# Avoid a rapid sweep across Indy's broad short-chute RACE/inside gap.
	racecraft.inside_return_blend_distance_m = 220.0 if path == "res://content/tracks/indianapolis/ai/" else 0.0
	racecraft.tow_pull_out_anticipation_m = .5 if path == "res://content/tracks/indianapolis/ai/" else 2.0
	if path == "res://content/tracks/indianapolis/ai/":
		for argument in OS.get_cmdline_user_args():
			if argument == "--ai-draft-line-seeking=on": racecraft.draft_line_seeking_enabled = true
			if argument == "--ai-draft-scale=1.0": car.ai_draft_scale = 1.0
			elif argument == "--ai-draft-scale=1.5": car.ai_draft_scale = 1.5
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
	if path == "res://content/tracks/indianapolis/ai/":
		add_to_group("indy_profile_drivers")
	_configure_profile_planner_option()
	if record_telemetry:
		DirAccess.make_dir_recursive_absolute("user://telemetry")
		diagnostic = FileAccess.open("user://telemetry/icr2_"+str(car.name)+"_"+str(Time.get_ticks_msec())+".csv",FileAccess.WRITE)
		if diagnostic != null:
			# Spread disk flushes across the second, as in the bicycle driver.
			log_flush_elapsed = posmod(hash(str(car.name)),1000)/1000.0
			diagnostic.store_line("time_s,mode,index,x_m,y_m,z_m,speed_kph,profile_kph,target_kph,line_error_m,reason,racecraft,lane,target_lane,opponent,passes,grounded,vertical_mps,collisions,floor_normal_x,floor_normal_y,floor_normal_z,weekend_offset,aptitude_offset,stint_offset,race_form_offset,race_shape,race_distance_fraction,race_trend_offset,performance_offset")

func _configure_profile_planner_option() -> void:
	var requested := "active" if profile_planner_directory == "res://content/tracks/indianapolis/ai/" else "off"
	var directory := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--indy-planner="):
			requested = argument.trim_prefix("--indy-planner=")
		elif argument.begins_with("--indy-planner-log-dir="):
			directory = argument.trim_prefix("--indy-planner-log-dir=")
	if requested != "off":
		set_profile_planner_mode(requested,directory)

func set_profile_planner_mode(requested: String, directory: String = "") -> bool:
	# Off closes the experiment; legacy racecraft resumes from the current
	# encounter/lane state so rollback never teleports a car to another line.
	if profile_planner != null:
		profile_planner.close()
		profile_planner = null
	profile_planner_error = ""
	if requested == "off":
		return true
	if requested not in ["shadow","active"]:
		profile_planner_error = "unsupported_mode"
		return false
	if not profile_ready or profile_planner_directory != "res://content/tracks/indianapolis/ai/" or not racecraft.enabled:
		profile_planner_error = "requires_indianapolis_profile"
		return false
	var observer = preload("res://game/ai/profile_planner_shadow.gd").new()
	observer.mode = requested
	if requested == "shadow" and directory.is_empty(): directory = "user://telemetry/indy_planner"
	var configured: bool = observer.configure(self,directory)
	# Optional diagnostic storage must not prevent an active driving trial.
	# Invalid profile data still fails closed; shadow mode requires its log.
	if not configured and not (requested == "active" and observer.adapter.ready):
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

func _advance_traffic(delta: float, physics_tick: int = -1) -> void:
	var changed := traffic_last_mode != int(mode) or traffic_last_ghost != car_ghost
	var observation_delta := delta if changed else traffic_elapsed+delta
	super._advance_traffic(delta,physics_tick)
	if profile_planner != null and profile_planner.mode == "shadow" and traffic_refresh:
		profile_planner.observe(self,observation_delta)

func _exit_tree() -> void:
	if profile_planner != null:
		profile_planner.close()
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
	for step in range(-2,35):
		var candidate := posmod(index+step,race.size())
		var error := position.distance_squared_to(_street_lane_point(candidate,side_bounds))
		if error < best:
			best = error
			nearest = candidate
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
	if mode == Mode.RACING and racecraft.enabled and racecraft.physical_corridor_width:
		var a := _street_lane_point(index)
		var b := _street_lane_point((index+1)%race.size())
		var fraction := clampf((position-a).dot(b-a)/maxf(a.distance_squared_to(b),.001),0,1)
		origin_offset = fraction*race[index].distance_to(race[(index+1)%race.size()])
	# race.lp supplies the common longitudinal speed coordinate, but its PASS1/
	# PASS2 alternatives are intentionally laterally displaced.  Measure the
	# existing off-line safety correction from the selected blended path instead
	# of treating a correctly held passing line as a tracking failure.
	var intended_point: Vector3 = racecraft.ahead(self,origin_offset) if mode == Mode.RACING else closest
	current_line_error = Vector2(position.x-intended_point.x,position.z-intended_point.z).length()
	var lookahead := _steering_lookahead()
	var target_point: Vector3 = racecraft.ahead(self,origin_offset+lookahead) if mode == Mode.RACING else _ahead(origin_offset+lookahead)
	var target: Vector3 = car.track.to_global(target_point)
	var offset: Vector3 = car.global_basis.inverse()*(target-car.global_position)
	offset.y = 0
	return -2.0*offset.x/maxf(offset.length_squared(),1)

func _steering_lookahead() -> float:
	return clampf(steering_lookahead_base_m+car.speed_mps*steering_lookahead_time_s,minf(5.0,steering_lookahead_base_m+1.0),steering_lookahead_max_m)

func _planned_speed() -> float:
	# Authored pit routes remain in the controller; shared speed math is native.
	if mode == Mode.PIT_EXIT:
		# Authored route phases; acceleration/braking limits make continuous ramps.
		var remaining := route_distances[-1]-route_distances[index]
		var join_speed := _scaled_reference_speed(reference_speeds[route_join_index])
		var cruise: float = pit_profile.cruise_kph/3.6
		var request := lerpf(cruise,join_speed,clampf(1-remaining/float(pit_profile.merge_acceleration_m),0,1))
		if index < 21:
			request = minf(request,float(pit_profile.departure_kph)/3.6)
		return request
	if native_speed_profile == null:
		return 0.0
	var position: Vector3 = car.track.to_local(car.global_position)
	var segment := race[(index+1)%race.size()]-race[index]
	var fraction := clampf((position-race[index]).dot(segment)/maxf(segment.length_squared(),.001),0,1)
	var tactical: bool = not tactical_speeds.is_empty() and (maxf(absf(racecraft.lane),absf(racecraft.target_lane)) > .01 or racecraft.launch_weight > 0.0 or racecraft._side_room_bounds(self).z > 0.0)
	var result: float = native_speed_profile.planned_speed(index,fraction,segment.length(),pace_scale,base_lap_target_s,target_lap_s(),racecraft.speed_factor(),tactical,mode == Mode.RACING,car.slipstream_speed_fraction,car.dirty_air_speed_loss(),car.speed_mps,car.braking_limit,braking_margin_m)
	if NativeAi.verify:
		var expected: float = NativeAi.verification_reference.planned_speed(self)
		NativeAi.check_speed(result,expected)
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
	if not groove_speed.enabled or not groove_speed.attack_forecast_enabled or not groove_speed.tow_run_enabled:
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
	return maxf(0.0,state.tyre_pace_penalty_s()+curve)

func effective_pace_scale() -> float:
	return reference_lap_s/maxf(.001,target_lap_s())
