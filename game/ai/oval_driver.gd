extends Node
const UpdateClock = preload("res://game/ai/update_clock.gd")
var update_clock = UpdateClock.new()
var visual_smoothing: Node
var simulation_tick := 0
var simulated_seconds := 0.0
## Route-following driver; supplies inputs to the same controller as the player.
enum Mode { WAITING, PIT_EXIT, RACING, FORMATION, PIT_ENTRY }
var mode: Mode = Mode.WAITING
var strength_speed_scale := 1.0
var practice_cycle := false
var race_pit_cycle := false
var race_plan = preload("res://game/race/ai_race_plan.gd").new()
var service_started := -1.0
var service_duration_seconds := 10.0
var completed_fuel_stops := 0
var pit_fuel_trigger_gal := 35.0/60.0
const REFUEL_MIN_SECONDS := 10.0
const REFUEL_MAX_SECONDS := 13.0
var practice_session: Node
var pit_box_pose := Transform3D.IDENTITY
var cycle_rng := RandomNumberGenerator.new()
const PRACTICE_MIN_TIMED_LAPS := 6
const PRACTICE_FULL_TANK_FRACTION := 0.8
var stint_laps := PRACTICE_MIN_TIMED_LAPS
var stint_start_laps := 0
var pit_entry_index := 0
var pit_entry_lane_distance := 0.0
var pit_entry_approach_speed := 0.0
var pit_entry_fast_apron := false
var pit_entry_low_line := false
var pit_entry_stall_turn_distance := 0.0
var pit_entry_corner_speeds := PackedFloat64Array()
const PIT_STALL_DECEL_MPS2 := 7.0
const PIT_STALL_TURN_MPS := 14.0
const PIT_ENTRY_BRAKING_MPS2 := 16.0
const HOMESTEAD_PIT_CORNER_ACCEL_MPS2 := 22.5
const MERGE_COMMIT_DISTANCE_M := 25.0
const HOMESTEAD_BACKSTRETCH_BRAKING_MPS2 := 18.0
# Metres to the painted limiter and km/h, from the 30 Nov Homestead pit-in.
const HOMESTEAD_PIT_ENTRY_PACE := [
	Vector2(42,132), Vector2(88,167), Vector2(173,205), Vector2(259,216),
	Vector2(345,207), Vector2(431,193), Vector2(517,185), Vector2(561,195),
	Vector2(597,201), Vector2(623,205), Vector2(660,220), Vector2(691,255),
	Vector2(711,282), Vector2(751,317), Vector2(776,335), Vector2(862,338),
]
# The 4 Dec Atlanta run sets the braking profile, with a lower target
# through the earlier move onto the flat apron.
const ATLANTA_PIT_ENTRY_PACE := [
	Vector2(20,150), Vector2(45,170), Vector2(75,193), Vector2(105,209),
	Vector2(135,226), Vector2(165,242), Vector2(200,265), Vector2(245,299),
	Vector2(285,311), Vector2(330,327), Vector2(375,335), Vector2(430,344),
	Vector2(480,351), Vector2(520,354),
]

func _texas_pits() -> bool:
	return car.track_data.reference_paths_file == "res://content/tracks/texas/ai/reference_paths.json"

func _indy_pits() -> bool:
	return car.track_data.reference_paths_file == "res://content/tracks/indianapolis/ai/reference_paths.json"

func _phoenix_pits() -> bool:
	return car.track_data.reference_paths_file == "res://content/tracks/phoenix/ai/reference_paths.json"

func _homestead_pits() -> bool:
	return car.track_data.reference_paths_file == "res://content/tracks/homestead/ai/reference_paths.json"

func _inside_groove_merge() -> bool:
	# Qualifying disables alternate grooves after initial driver configuration.
	# Build its departure against RACE from the outset for a continuous handoff.
	if car.get_parent().get("session_mode") == "qualifying": return false
	return car.track_data.pit_merge_inside_groove or _atlanta_pits() or _homestead_pits()

func _atlanta_pits() -> bool:
	return car.track_data.reference_paths_file == "res://content/tracks/atlanta/ai/reference_paths.json"
var pit_approach_join_index := 0
var completed_stints := 0
var car_ghost := false
var collision_exclusion_states: Dictionary = {}
var contact_filter: RefCounted
var release_delay := 4.0
var elapsed := 0.0
var car
var race := PackedVector3Array()
var route := PackedVector3Array()
var index := 0
var laps := 0
var desired_speed_kph := 0.0
var max_line_error_m := 0.0
var rivals: Array[Node3D] = []
var route_distances := PackedFloat64Array()
var merge_gate_m := 0.0
var atlanta_apron_end_m := INF
var merge_committed := false
var merge_blocker := ""
var route_join_index := 0
var braking_utilisation := 0.8
var cornering_utilisation := 0.92
var pit_cornering_utilisation := 0.92
var pit_braking_utilisation := 0.8
var braking_margin_m := 5.0
var race_length_m := 0.0
var race_distances := PackedFloat64Array()
var surface_normals: Dictionary = {}
var traffic_reason := "clear"
@export_enum("15 Hz:15", "30 Hz:30", "60 Hz:60") var traffic_update_hz := 15
var traffic_phase := 0
var traffic_tick := 0
var traffic_elapsed := 0.0
var traffic_last_mode := -1
var traffic_last_ghost := false
var traffic_refresh := true
var traffic_cache_valid := false
var traffic_cap := INF
var cached_traffic_reason := "clear"
var diagnostic: FileAccess
var log_elapsed := 0.0
var log_flush_elapsed := 0.0
var pending_log_rows := PackedStringArray()
var ratings: Dictionary = {}
var form_rng := RandomNumberGenerator.new()
var form := 1.0
var form_target := 1.0
var form_lap := 0
var cornering_base := 0.92
var braking_base := 0.8
var throttle_response := 1.0
var racecraft = preload("res://game/ai/racecraft.gd").new()
var formation_lane_m := 0.0
var formation_speed_kph := 80.0
var formation_row := 0
const DIAGNOSTIC_HEADER := "time_s,mode,index,x_m,z_m,speed_kph,planned_kph,traffic_target_kph,reason,throttle,brake,steering,gear,rpm,grounded,collisions,line_error_m,racecraft,lane,target_lane,opponent,passes"

func configure_strength(strength: int) -> void:
	# Fine pace adjustment: 90 = -2.5%, 100 = baseline, 120 = +5%.
	strength_speed_scale = 1.0 + (clampi(strength,90,120)-100)*0.0025

func configure_performance(sampled: Dictionary, profile: Dictionary) -> void:
	ratings = sampled.duplicate(true)
	form_rng.seed = int(ratings.variation_seed)
	cornering_base = profile.cornering_utilisation * lerpf(profile.get("minimum_cornering_factor",.8),1.0,ratings.cornering/100.0)
	braking_base = profile.braking_utilisation * lerpf(.65,1.0,ratings.braking/100.0)
	pit_cornering_utilisation = profile.get("pit_cornering_utilisation",profile.cornering_utilisation) * lerpf(profile.get("pit_minimum_cornering_factor",profile.get("minimum_cornering_factor",.8)),1.0,ratings.cornering/100.0)
	pit_braking_utilisation = profile.get("pit_braking_utilisation",profile.braking_utilisation) * lerpf(.65,1.0,ratings.braking/100.0)
	braking_margin_m = profile.braking_margin_m
	throttle_response = lerpf(.6,1.0,ratings.throttle/100.0)
	cornering_utilisation = cornering_base
	braking_utilisation = braking_base

func _exit_tree() -> void:
	set_telemetry_recording(false)

func set_telemetry_recording(enabled: bool) -> void:
	if (diagnostic != null) == enabled:
		return
	if enabled:
		_start_telemetry()
	else:
		_flush_diagnostic()
		diagnostic.close()
		diagnostic = null

func _start_telemetry() -> void:
	_open_telemetry("ai", DIAGNOSTIC_HEADER)

func _open_telemetry(prefix: String, header: String) -> void:
	if DirAccess.make_dir_recursive_absolute("user://telemetry") == OK:
		var timestamp := Time.get_datetime_string_from_system().replace(":", "-")
		var path := "user://telemetry/%s_%s_%s_%d.csv" % [prefix, car.name, timestamp, Time.get_ticks_usec()]
		diagnostic = FileAccess.open(path, FileAccess.WRITE)
	if diagnostic == null:
		push_warning("Could not open AI telemetry for " + str(car.name))
		return
	log_elapsed = 0.0
	# Stagger each car's first batch so the field does not flush together.
	log_flush_elapsed = posmod(hash(str(car.name)),1000)/1000.0
	diagnostic.store_line(header)

func configure(vehicle: Node3D, race_data: Dictionary, delay: float, record_telemetry: bool = false) -> void:
	car = vehicle
	traffic_phase = posmod(hash(str(car.name)),2147483647)
	set_telemetry_recording(record_telemetry)
	release_delay = delay
	for p in race_data.points:
		race.append(Vector3(p[0],p[1],p[2]))
	# Omit duplicate end point; wrap explicitly when racing.
	if race[0].distance_to(race[-1]) < .1:
		race.resize(race.size()-1)
	_cache_race_distances()
	if race_data.get("racing_corridor") is Dictionary:
		racecraft.configure(race_data.racing_corridor,race,race_data.get("racecraft_tuning",{}),race_data.get("corner_regions",{}))
		if not racecraft.enabled:
			push_warning("Invalid or stale racing corridor; using single-line AI")
	_build_departure()

func start_formation(lane_m: float, speed_kph: float, row: int = 0) -> void:
	formation_lane_m = lane_m
	formation_speed_kph = speed_kph
	formation_row = maxi(0,row)
	mode = Mode.FORMATION
	release_delay = 0.0
	index = 0
	var position: Vector3 = car.track.to_local(car.global_position)
	for i in range(1,race.size()):
		if position.distance_squared_to(race[i]) < position.distance_squared_to(race[index]):
			index = i

func release_to_race() -> void:
	if mode == Mode.FORMATION:
		mode = Mode.RACING
		# Hold the corridor lane occupied in reality, rather than assuming the
		# formation offset is an exact fraction of the racing-corridor width.
		racecraft.lane = racecraft.current_lane_choice(self)
		racecraft.target_lane = 0.0
		racecraft.begin_green_launch(racecraft.lane,racecraft.coordinates(self,car).y if racecraft.enabled else NAN,formation_row,car.speed_mps)

func _build_departure() -> void:
	route.clear()
	atlanta_apron_end_m = INF
	merge_committed = false
	merge_blocker = ""
	var start: Vector3 = car.track.to_local(car.global_position)
	var pit: PackedVector3Array = car.track_data.ai_pit_path
	# Leave the stall gradually towards the travel lane, clear of parked boxes.
	if car.track_data.path_based_pits:
		var join_index: int = mini(car.track_data.nearest_pit_index(start,true),pit.size()-2)
		var travelled := 0.0
		# Closely spaced Homestead stalls need the same short pull-out as Atlanta
		# to reach the travel lane before passing the next parked car.
		var short_pullout := _atlanta_pits() or _homestead_pits()
		while join_index < pit.size()-2 and travelled < (8.0 if short_pullout else car.track_data.pit_departure_distance_m):
			travelled += pit[join_index].distance_to(pit[join_index+1])
			join_index += 1
		var finish := pit[join_index]
		var heading := (pit[join_index+1]-finish).normalized()
		var span := start.distance_to(finish)
		var forward: Vector3 = car.track.global_basis.inverse()*(-car.global_basis.z)
		for i in range(21):
			var t := i/20.0
			route.append((2*t*t*t-3*t*t+1)*start+(t*t*t-2*t*t+t)*forward*span+(-2*t*t*t+3*t*t)*finish+(t*t*t-t*t)*heading*span)
	else:
		for i in range(21):
			var t := i / 20.0
			var blend := t*t*(3-2*t)
			route.append(Vector3(start.x+36*t,.008,lerpf(start.z,101.0,blend)))
	var nearest := 0
	for i in range(pit.size()):
		if pit[i].distance_squared_to(route[-1]) < pit[nearest].distance_squared_to(route[-1]):
			nearest = i
	for i in range(nearest+1,pit.size()):
		route.append(pit[i])
	var exit_apron: PackedVector3Array = car.track_data.ai_pit_exit_apron
	route.append_array(exit_apron)
	# Start the Texas backstraight blend earlier, over twice the distance.
	# Keep the authored pit lane and apron surface unchanged.
	if _texas_pits():
		var trimmed := 0.0
		while route.size() > 22 and trimmed < 120.0:
			trimmed += route[-1].distance_to(route[-2])
			route.remove_at(route.size()-1)
	# Choose a point ahead on the actual racing line, then match both tangents.
	var end := route[-1]
	var entry_tangent := (end-route[-2]).normalized()
	# Leave room to build speed after a stop at the backstretch hold point.
	var merge_length := 215.0 if not exit_apron.is_empty() else (240.0 if _texas_pits() else 120.0)
	var intended := end+entry_tangent*merge_length
	for i in range(race.size()):
		if intended.distance_squared_to(race[i]) < intended.distance_squared_to(race[route_join_index]):
			route_join_index = i
	var join := race[route_join_index]
	var exit_tangent := (race[(route_join_index+1)%race.size()]-race[(route_join_index-1+race.size())%race.size()]).normalized()
	var inside_merge: bool = _inside_groove_merge() and racecraft.enabled
	var homestead_inside_merge := inside_merge and _homestead_pits()
	if inside_merge:
		# Join the inside groove while accelerating, leaving the faster centre
		# groove clear rather than crossing directly into it at low speed.
		join = racecraft.inside[route_join_index]
		exit_tangent = (racecraft.inside[(route_join_index+1)%race.size()]-racecraft.inside[posmod(route_join_index-1,race.size())]).normalized()
		if homestead_inside_merge:
			# The authored path ends toward the centre groove. Replace its last
			# crossover with a direct blend from the apron into the inside groove.
			var trimmed := 0.0
			while trimmed < 40.0:
				trimmed += route[-1].distance_to(route[-2])
				route.remove_at(route.size()-1)
			end = route[-1]
			entry_tangent = (end-route[-2]).normalized()
	var span := end.distance_to(join)
	var gate_index := route.size()-1
	for i in range(1,41):
		var t := i/40.0
		# Cubic Hermite joins position and direction at both ends.
		route.append((2*t*t*t-3*t*t+1)*end+(t*t*t-2*t*t+t)*entry_tangent*span+(-2*t*t*t+3*t*t)*join+(t*t*t-t*t)*exit_tangent*span)
	route_distances = PackedFloat64Array([0.0])
	for i in range(route.size()-1):
		route_distances.append(route_distances[-1]+route[i].distance_to(route[i+1]))
	# Hold on the apron, before steering/lookahead starts crossing onto the road.
	# Phoenix's existing pit path starts overlapping the racing corridor early.
	# An authored apron ends outside racing traffic, so use the normal stand-off.
	var minimum_standoff := 140.0 if _phoenix_pits() or (_atlanta_pits() and exit_apron.is_empty()) else 30.0
	merge_gate_m = route_distances[gate_index]-maxf(car.track_data.pit_merge_gate_before_path_end_m,minimum_standoff)
	if _atlanta_pits() and inside_merge and not exit_apron.is_empty():
		atlanta_apron_end_m = route_distances[-1]
	if homestead_inside_merge:
		# The replacement connector starts on the apron, outside traffic.
		merge_gate_m = route_distances[gate_index]

func _physics_process(delta: float) -> void:
	if car == null: return
	if car.player_state.cooling_down and car.player_state.pit_stall_state == car.player_state.StallState.STOPPED:
		return
	# Automated benchmark pilots still drive the human car at the player's rate.
	if not car.human_controlled:
		delta = update_clock.advance(delta)
		if delta <= 0.0: return
	simulation_tick += 1
	simulated_seconds += delta
	if visual_smoothing != null: visual_smoothing.begin_step()
	_drive_step(delta)
	if visual_smoothing != null: visual_smoothing.end_step(delta)

func simulation_hz() -> int:
	return Engine.physics_ticks_per_second if car != null and car.human_controlled else UpdateClock.physics_hz()

func _drive_step(delta: float) -> void:
	if car == null:
		return
	elapsed += delta
	if race_pit_cycle and race_plan.update(self,delta):
		return
	if _update_race_service():
		car.drive_step(delta,0,1,0)
		return
	_update_car_collisions()
	if not ratings.is_empty():
		if laps != form_lap:
			form_lap = laps
			form_target = 1.0-form_rng.randf_range(0,.03)*(1.0-ratings.consistency/100.0)
		form = move_toward(form,form_target,delta*.002)
		cornering_utilisation = cornering_base*form
		braking_utilisation = braking_base*form
	if mode == Mode.WAITING:
		if (not (practice_cycle or race_pit_cycle) or practice_session.status == practice_session.Status.RUNNING) and elapsed >= release_delay and _departure_clear():
			mode = Mode.PIT_EXIT
			if practice_cycle or race_pit_cycle:
				car.player_state.request_departure()
		else:
			car.drive_step(delta,0,1,0)
			return
	var position: Vector3 = car.track.to_local(car.global_position)
	_update_index(position)
	if _update_practice_cycle():
		return
	_advance_traffic(delta)
	var lookahead := clampf(5.0 + absf(car.speed_mps)*.48, 6, 30)
	var target: Vector3 = _formation_ahead(lookahead) if mode == Mode.FORMATION else racecraft.ahead(self,lookahead)
	var world_target: Vector3 = car.track.to_global(target)
	var offset: Vector3 = car.global_basis.inverse() * (world_target-car.global_position)
	offset.y = 0
	var curvature := -2.0*offset.x / maxf(offset.length_squared(),1)
	var p: Dictionary = car.parameters.values
	# Invert the same speed-only mapping used by the bicycle model.
	var lock: float = car.sim.steering_lock_at_speed(Vector2(car.sim.u,car.sim.v).length())
	var steering := clampf(atan(curvature*p.wheelbase_m)*1.15/deg_to_rad(lock),-1,1)
	if mode == Mode.FORMATION:
		desired_speed_kph = formation_speed_kph
	elif mode == Mode.PIT_ENTRY:
		desired_speed_kph = _pit_entry_speed()*3.6
	elif mode == Mode.PIT_EXIT:
		desired_speed_kph = _pit_exit_speed()*3.6
	else:
		desired_speed_kph = _planned_speed()*3.6
		max_line_error_m = maxf(max_line_error_m, position.distance_to(_nearest_point(position)))
	car.update_zone_state()
	if car.player_state.is_in_pit_speed_zone:
		desired_speed_kph = minf(desired_speed_kph,car.track_data.speed_limit_kph)
	var target_mps := _scheduled_traffic_speed(desired_speed_kph/3.6)
	if mode == Mode.PIT_EXIT and traffic_reason == "clear" and not merge_blocker.is_empty():
		traffic_reason = "merge_yield_"+merge_blocker
	var error: float = target_mps-car.speed_mps
	# Allow a small racing speed tolerance instead of alternating throttle and
	# brake for tiny sampled-target changes. Pit and traffic control stay strict.
	var racing_clear: bool = mode == Mode.RACING and traffic_reason == "clear" and not car.player_state.is_in_pit_speed_zone
	var tolerance := 0.5 if racing_clear else 0.0
	var throttle := clampf(error*.35 + (0.5 if racing_clear else .35),0,1)
	if racing_clear:
		throttle = clampf(error*.35*throttle_response + .5,0,1)
	var brake := clampf((-error-tolerance)*.18,0,1)
	if not is_finite(target_mps):
		throttle = 1.0
		brake = 0.0
	elif brake > 0:
		throttle = 0.0
	if target_mps < .1 and car.speed_mps < .5:
		throttle = 0
		brake = 1
	if mode == Mode.FORMATION and race_pit_cycle and not car.player_state.is_in_pit_speed_zone:
		var control = practice_session.race_control
		if control != null:
			var yellow_pedals: Vector2 = control.yellow_slowdown_pedals(car,target_mps)
			if yellow_pedals.is_finite():
				throttle = yellow_pedals.x if control.elapsed < control.YELLOW_LIFT_SECONDS else minf(throttle,yellow_pedals.x)
				brake = yellow_pedals.y
	car.drive_step(delta,throttle,brake,steering)
	if diagnostic != null:
		log_elapsed += delta
		log_flush_elapsed += delta
	if diagnostic != null and log_elapsed >= .1:
		log_elapsed = 0
		var row := PackedStringArray()
		for value in [elapsed,mode,index,position.x,position.z,car.speed_mps*3.6,desired_speed_kph,target_mps*3.6,traffic_reason,throttle,brake,steering,car.sim.gear,car.sim.rpm(),int(car.is_on_floor()),car.get_slide_collision_count(),position.distance_to(_nearest_point(position)) if mode == Mode.RACING else 0]:
			row.append(str(value))
		for value in [racecraft.state,racecraft.lane,racecraft.target_lane,racecraft.traffic_target_name(),racecraft.passes]:
			row.append(str(value))
		# Numeric fields and identifier-only traffic reasons contain no CSV delimiters.
		pending_log_rows.append(",".join(row))
	if diagnostic != null and log_flush_elapsed >= 1.0:
		_flush_diagnostic()
		log_flush_elapsed = 0.0

func _flush_diagnostic() -> void:
	if diagnostic == null or pending_log_rows.is_empty():
		return
	diagnostic.store_string("\n".join(pending_log_rows)+"\n")
	pending_log_rows.clear()
	diagnostic.flush()

func _pit_exit_speed() -> float:
	merge_blocker = ""
	var request := _planned_speed()
	if index < 21:
		request = minf(request,55.0/3.6)
	if merge_committed:
		return request
	var position: Vector3 = car.track.to_local(car.global_position)
	var direction := (route[mini(index+1,route.size()-1)]-route[index]).normalized()
	var remaining := merge_gate_m-route_distances[index]-(position-route[index]).dot(direction)
	if is_finite(atlanta_apron_end_m):
		# Decide while the steering lookahead is still entirely on the apron.
		if remaining <= MERGE_COMMIT_DISTANCE_M:
			if _merge_clear():
				merge_committed = true
			else:
				_extend_atlanta_apron()
		return request
	var p: Dictionary = car.parameters.values
	var decel: float = maxf(.1,minf(p.brake_force_n/p.mass_kg,p.friction_coefficient*9.81)*pit_braking_utilisation)
	if remaining <= car.speed_mps*car.speed_mps/(2*decel)+MERGE_COMMIT_DISTANCE_M:
		if _merge_clear():
			if remaining <= MERGE_COMMIT_DISTANCE_M:
				merge_committed = true
		else:
			request = minf(request,sqrt(2*decel*maxf(0,remaining-5.0)))
	return request

func _extend_atlanta_apron() -> void:
	# Keep the approach intact. Follow the inside edge around the bend if
	# necessary, then offer another smooth crossing behind the passing pack.
	var anchor := index
	while anchor+1 < route.size() and route_distances[anchor] < merge_gate_m:
		anchor += 1
	var nearest := route_join_index
	for i in range(race.size()):
		if racecraft.inner[i].distance_squared_to(route[anchor]) < racecraft.inner[nearest].distance_squared_to(route[anchor]):
			nearest = i
	var inward: Vector3 = (racecraft.inner[nearest]-racecraft.outer[nearest]).normalized()
	var offset: float = (route[anchor]-racecraft.inner[nearest]).dot(inward)
	route.resize(anchor+1)
	route_distances.resize(anchor+1)
	var distance := 0.0
	var current := nearest
	while distance < 225.0:
		var next := (current+1)%race.size()
		distance += racecraft.inner[current].distance_to(racecraft.inner[next])
		current = next
		inward = (racecraft.inner[current]-racecraft.outer[current]).normalized()
		var low: Vector3 = racecraft.inner[current]+inward*lerpf(offset,4.5,smoothstep(0.0,70.0,distance))
		route.append(low.lerp(racecraft.inside[current],smoothstep(70.0,225.0,distance)))
		route_distances.append(route_distances[-1]+route[-2].distance_to(route[-1]))
		if distance <= 70.0:
			merge_gate_m = route_distances[-1]
	route_join_index = current

func _planned_speed() -> float:
	var p: Dictionary = car.parameters.values
	var result := INF
	var decel: float = maxf(0.1, minf(p.brake_force_n/p.mass_kg,p.friction_coefficient*car.player_state.tyre_grip_multiplier()*9.81)*(pit_braking_utilisation if mode == Mode.PIT_EXIT else braking_utilisation))
	# Include acceleration/control response before the next planning update.
	var speed: float = absf(car.speed_mps)
	var position: Vector3 = car.track.to_local(car.global_position)
	var points := race if mode == Mode.RACING else route
	var direction := (points[(index+1)%points.size()]-points[index]).normalized()
	var origin_offset := (position-points[index]).dot(direction)
	var horizon := minf(race_length_m, maxf(200.0, speed*speed/(2*decel)+speed*2.0+braking_margin_m))
	var intervals := int(ceil(horizon/10.0))
	# The centred stencils overlap: sample each shared point only once per tick.
	var samples: PackedVector3Array = racecraft.planner_samples(self,intervals*2+11)
	# Backward braking envelope over the upcoming route, using conservative grip.
	for step in range(intervals+1):
		var distance := step*10
		# Curvature belongs at the middle sample, measured from the car rather
		# than the nearest vertex. Include the current bend even on corner exit.
		# Estimate the sustained bend over the steering controller's spatial
		# response, rather than react to short entry/exit curvature peaks.
		var a := samples[step*2]
		var b := samples[step*2+5]
		var c := samples[step*2+10]
		var target := _corner_speed(a,b,c)
		if mode == Mode.RACING:
			target *= strength_speed_scale
		result = minf(result,sqrt(target*target+2*decel*maxf(0,distance-origin_offset-braking_margin_m)))
	return result

func _corner_speed(a: Vector3, b: Vector3, c: Vector3) -> float:
	var p: Dictionary = car.parameters.values
	var incoming := (b-a).normalized()
	var outgoing := (c-b).normalized()
	var curvature := (outgoing-incoming)/maxf((a.distance_to(b)+b.distance_to(c))*.5,.001)
	# Static road normals are cached; exclude vehicles from the road query.
	var normal := Vector3.UP
	# Moving passing paths must not grow the normal cache every physics tick.
	var normal_key := b.snapped(Vector3(2,2,2)) if racecraft.enabled else b
	if car.is_inside_tree():
		if not surface_normals.has(normal_key):
			var world: Vector3 = car.track.to_global(b)
			var query := PhysicsRayQueryParameters3D.create(world+Vector3.UP*5,world-Vector3.UP*10,1)
			var excluded: Array[RID] = [car.get_rid()]
			for rival in rivals:
				excluded.append(rival.get_rid())
			query.exclude = excluded
			var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				if surface_normals.size() >= 16384:
					surface_normals.clear()
				surface_normals[normal_key] = car.track.global_basis.inverse()*hit.normal
		if surface_normals.has(normal_key):
			normal = surface_normals[normal_key]
	var lateral := curvature.slide(normal)
	var bend := lateral.length()
	if bend < 0.00001:
		return INF
	# Reserve grip for line corrections and combined braking/cornering loads.
	var utilisation := pit_cornering_utilisation if mode == Mode.PIT_EXIT else cornering_utilisation
	# Passing grooves have tighter curvature and less room for corrections.
	# Reserve capacity before a lane change, including the return to the groove.
	if mode == Mode.RACING and racecraft.enabled and maxf(absf(racecraft.lane),absf(racecraft.target_lane)) > .01:
		utilisation = minf(utilisation,.92)
	var grip: float = p.friction_coefficient*p.corner_grip_fraction*utilisation*car.player_state.tyre_grip_multiplier()
	var aero: float = .5*p.air_density_kg_m3*p.downforce_area_m2/p.mass_kg
	var gravity: Vector3 = car.track.global_basis.inverse()*(Vector3.DOWN*9.81)
	var available := maxf(0.0,grip*maxf(0,-gravity.dot(normal))+gravity.dot(lateral/bend))
	var denominator := bend-grip*aero
	# This simplified model has no lateral limit when aero outgrows demand.
	return sqrt(available/denominator) if denominator > 0 else INF

func _update_index(position: Vector3) -> void:
	var on_track := mode == Mode.RACING or mode == Mode.FORMATION
	var points := race if on_track else route
	var old := index
	var best := INF
	for step in range(-2,35):
		var candidate := posmod(index+step,points.size()) if on_track else clampi(index+step,0,points.size()-1)
		var distance := position.distance_squared_to(points[candidate])
		if distance < best:
			best = distance
			old = candidate
	if mode == Mode.RACING and index > race.size()-35 and old < 35:
		laps += 1
	index = old
	if mode == Mode.PIT_EXIT and index >= route.size()-3:
		mode = Mode.RACING
		stint_start_laps = _timed_laps()
		_update_car_collisions()
		index = 0
		for i in range(race.size()):
			if position.distance_squared_to(race[i]) < position.distance_squared_to(race[index]):
				index = i
		if _inside_groove_merge() and racecraft.enabled:
			racecraft.lane = -1.0
			racecraft.target_lane = -1.0
			racecraft.cooldown_s = 3.0

func _ahead(distance: float) -> Vector3:
	if mode != Mode.RACING and mode != Mode.FORMATION and not route_distances.is_empty():
		var at := maxf(0.0,route_distances[index]+distance)
		if mode == Mode.PIT_ENTRY:
			return _sample_path(route,route_distances,minf(at,route_distances[-1]))
		if at <= route_distances[-1]:
			return _sample_path(route,route_distances,at)
		var continuation: PackedVector3Array = racecraft.inside if _inside_groove_merge() and racecraft.enabled else race
		return _sample_path(continuation,race_distances,fposmod(race_distances[route_join_index]+at-route_distances[-1],race_length_m))
	if mode == Mode.RACING or mode == Mode.FORMATION:
		if race_distances.size() != race.size()+1:
			_cache_race_distances()
		if race_length_m <= .001:
			return race[index]
		var at := fposmod(race_distances[index]+distance,race_length_m)
		return _sample_path(race,race_distances,at)
	var on_track := mode == Mode.RACING or mode == Mode.FORMATION
	var points := race if on_track else route
	var current := index
	for unused in range(points.size()+1):
		var next := (current+1)%points.size() if on_track else mini(current+1,points.size()-1)
		var length := points[current].distance_to(points[next])
		if length >= distance or next == current:
			return points[current].lerp(points[next],clampf(distance/maxf(length,.001),0,1))
		distance -= length
		current = next
	return points[current]

func _formation_ahead(distance: float) -> Vector3:
	if racecraft.enabled:
		return racecraft.track_lane_point(self,distance,formation_lane_m)
	var center := _ahead(distance)
	var before := _ahead(maxf(0.0,distance-2.0))
	var after := _ahead(distance+2.0)
	var tangent := (after-before).normalized()
	return center+tangent.cross(Vector3.UP)*formation_lane_m

func _sample_path(points: PackedVector3Array, distances: PackedFloat64Array, at: float) -> Vector3:
	var low := clampi(distances.bsearch(at,false)-1,0,distances.size()-2)
	var length := distances[low+1]-distances[low]
	return points[low].lerp(points[(low+1)%points.size()],clampf((at-distances[low])/maxf(length,.001),0,1))

func _cache_race_distances() -> void:
	race_distances = PackedFloat64Array([0.0])
	for i in range(race.size()):
		race_distances.append(race_distances[-1]+race[i].distance_to(race[(i+1)%race.size()]))
	race_length_m = race_distances[-1]

func _curvature_ahead() -> float:
	var a := _ahead(5)
	var b := _ahead(25)
	var c := _ahead(50)
	return (b-a).normalized().cross((c-b).normalized()).length()/25.0

func _nearest_point(position: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(position,race[index],race[(index+1)%race.size()])

func _advance_traffic(delta: float, physics_tick: int = -1) -> void:
	# Count executed driver steps: global tick phases can starve throttled cars.
	traffic_tick = simulation_tick if physics_tick < 0 else physics_tick
	var interval := maxi(1,roundi(float(simulation_hz())/maxi(1,traffic_update_hz)))
	traffic_elapsed += delta
	var changed := traffic_last_mode != int(mode) or traffic_last_ghost != car_ghost
	traffic_refresh = not traffic_cache_valid or changed or posmod(traffic_tick,interval) == posmod(traffic_phase,interval)
	if changed:
		# Do not charge time from the previous mode to newly started launch timers.
		traffic_elapsed = delta
	if traffic_refresh:
		racecraft.update(self,traffic_elapsed)
		traffic_elapsed = 0.0
	traffic_last_mode = int(mode)
	traffic_last_ghost = car_ghost

func _scheduled_traffic_speed(request: float) -> float:
	if race_pit_cycle and practice_session.is_cooldown() and practice_session.race_control != null:
		request = minf(request, practice_session.race_control.cooldown_speed(car))
	if traffic_refresh or not traffic_cache_valid:
		var result := _traffic_speed(request)
		traffic_cap = result if result < request else INF
		cached_traffic_reason = traffic_reason
		traffic_cache_valid = true
		return result
	traffic_reason = cached_traffic_reason if traffic_cap < request else "clear"
	var result := minf(request,traffic_cap)
	# Race-control limits can change between traffic updates and remain immediate.
	if race_pit_cycle and practice_session.race_control != null and practice_session.race_control.active():
		result = minf(result,practice_session.race_control.target_speed(car))
	return result

func _traffic_speed(request: float) -> float:
	traffic_reason = "clear"
	if mode in [Mode.PIT_ENTRY,Mode.PIT_EXIT] and practice_session != null and practice_session.race_control != null:
		var spaced: float = practice_session.race_control.pit_follow_speed(car,request)
		if spaced < request: traffic_reason = "pit_following"
		request = spaced
	var control = practice_session.race_control if race_pit_cycle else null
	var yellow_following_blend := 0.0
	if control != null and control.active():
		request = minf(request,control.target_speed(car))
		if mode == Mode.FORMATION and control.phase == control.Phase.CLOSED:
			yellow_following_blend = smoothstep(car.track_data.pace_speed_kph,control.CATCHUP_KPH,car.speed_mps*3.6)
	if car_ghost and mode not in [Mode.PIT_ENTRY,Mode.PIT_EXIT]:
		return request
	if mode == Mode.RACING and racecraft.enabled:
		return racecraft.traffic_speed(self,request)
	for other in rivals:
		if other == car or other.get_meta("retired",false):
			continue
		var other_driver = other.get_node_or_null("Driver")
		var pit_traffic: bool = other_driver.mode in [Mode.PIT_ENTRY,Mode.PIT_EXIT] if other_driver != null else other.player_state.is_pit_lane_traffic()
		if not pit_traffic and (other.get_meta("pit_ghost",false) or (other_driver == null and other.player_state.is_in_pit_lane)):
			continue
		var relative: Vector3 = car.global_basis.inverse() * (other.global_position-car.global_position)
		var gap := -relative.z
		if gap > 0 and gap < maxf(12,car.speed_mps*2.0) and absf(relative.x) < 2.8 and car.global_basis.z.dot(other.global_basis.z) > .5:
			if mode == Mode.PIT_EXIT and index < 20 and _parked_clear_of_pullout(other):
				continue
			var following := maxf(0,other.speed_mps+(gap-8-maxf(0,car.speed_mps)*.65)*.6)
			# During the roll-off, brake for closing speed and remaining room.
			# The usual time gap would demand full braking behind equally fast cars.
			if yellow_following_blend > 0.0:
				following = lerpf(following,control.yellow_traffic_speed(other.speed_mps,gap),yellow_following_blend)
			if following < request:
				request = following
				traffic_reason = "following_" + str(other.name)
	return request

func _parked_clear_of_pullout(other: Node3D) -> bool:
	var state = other.player_state
	if absf(other.speed_mps) > .1 or state.pit_stall_state not in [state.StallState.STOPPED,state.StallState.SERVICING]:
		return false
	# The initial heading can point at the next stall while the connector
	# bends away from it. Check the planned path against the parked car.
	var centre: Vector3 = car.track.to_local(other.global_position)
	var half_length: Vector3 = car.track.global_basis.inverse()*other.global_basis.z*2.5
	for i in range(index,mini(20,route.size()-1)):
		for body_point in [centre-half_length,centre,centre+half_length]:
			var nearest := Geometry3D.get_closest_point_to_segment(body_point,route[i],route[i+1])
			if nearest.distance_to(body_point) < 3.0:
				return false
	return true

func _departure_clear() -> bool:
	for other in rivals:
		if other == car or other.get_meta("retired",false):
			continue
		var other_driver = other.get_node_or_null("Driver")
		var pit_traffic: bool = other_driver.mode in [Mode.PIT_ENTRY,Mode.PIT_EXIT] if other_driver != null else other.player_state.is_pit_lane_traffic()
		if not pit_traffic and (other.get_meta("pit_ghost",false) or (other_driver == null and other.player_state.is_in_pit_lane)):
			continue
		# Adjacent boxes may release together while both cars are still beside
		# the travel lane. Reserve the short pull-out connector until its owner
		# clears it, even though both chassis have collision exceptions.
		if other_driver != null and other_driver.mode == Mode.PIT_EXIT and other_driver.index < 21 and car.global_position.distance_to(other.global_position) < 45.0:
			return false
		var relative: Vector3 = car.global_basis.inverse() * (other.global_position-car.global_position)
		# +Z is behind us. Protect approaching traffic as well as the car ahead.
		if relative.z > -45 and relative.z < maxf(45.0,other.speed_mps*3.0) and relative.x > 1.5 and relative.x < 12:
			return false
	return true

func _merge_clear() -> bool:
	merge_blocker = ""
	if practice_session != null and practice_session.race_control != null and practice_session.race_control.emergency_merge_must_wait(car):
		merge_blocker = "caution_tail"
		return false
	return _path_merge_clear(car.track.to_local(car.global_position))

func _path_merge_clear(position: Vector3) -> bool:
	var end := route[-1]
	var heading := (race[(route_join_index+1)%race.size()]-race[route_join_index]).normalized()
	heading.y = 0.0
	heading = heading.normalized()
	var speed := maxf(20.0,car.speed_mps)
	var right := heading.cross(Vector3.UP)
	var direction := (route[mini(index+1,route.size()-1)]-route[index]).normalized()
	var start_distance := route_distances[index]+(position-route[index]).dot(direction)
	var arrival_times := _merge_arrival_times(start_distance)
	var atlanta_apron_merge: bool = _atlanta_pits() and not car.track_data.ai_pit_exit_apron.is_empty() and _inside_groove_merge()
	var can_commit := start_distance >= merge_gate_m-MERGE_COMMIT_DISTANCE_M
	var rear_margin := 45.0 if _atlanta_pits() else 12.0
	var closing_time := .9 if _atlanta_pits() else .5
	for other in rivals:
		if other == car or other.get_meta("retired",false):
			continue
		var driver = other.get_node_or_null("Driver")
		if atlanta_apron_merge and can_commit and driver != null and driver.mode == Mode.PIT_EXIT and not driver.merge_committed:
			var queue_offset: Vector3 = car.track.to_local(other.global_position)-position
			var ahead := queue_offset.dot(direction)
			if ahead > 0.0 and ahead < maxf(20.0,car.speed_mps*2.0) and absf(queue_offset.dot(right)) < 3.5:
				# This car cannot accelerate as forecast while the queue ahead
				# is still yielding. Wait for its leader to take the gap first.
				merge_blocker = str(other.name)
				return false
		var merging: bool = driver != null and driver.mode == Mode.PIT_EXIT and driver.merge_committed
		if other.get_meta("pit_ghost",false) and not merging:
			continue
		if driver != null and driver.mode not in [Mode.RACING,Mode.FORMATION] and not merging:
			continue
		var local: Vector3 = car.track.to_local(other.global_position)
		if merging and (local-position).dot(direction) < 0.0:
			# A committed pit car behind us must follow our queue position;
			# yielding to it here creates a circular wait at the merge gate.
			continue
		var offset := local-end
		var longitudinal := offset.dot(heading)
		var lateral := offset.dot(right)
		if racecraft.enabled:
			# Arc distance also sees cars still rounding turn two; a straight
			# projection can discard them before they reach the merge.
			var coordinates: Vector2 = racecraft.coordinates(self,other)
			longitudinal = fposmod(coordinates.x-race_distances[route_join_index]+race_length_m*.5,race_length_m)-race_length_m*.5
			lateral = (racecraft.inner[route_join_index]-end).dot(right)+coordinates.y+racecraft.lateral_half_width(racecraft.inner[route_join_index],racecraft.outer[route_join_index])
		var minimum_gap := INF
		var maximum_rear_overlap := -INF
		var traffic_inner_edge := -INF
		if atlanta_apron_merge and racecraft.enabled and driver != null and driver.mode == Mode.RACING:
			var other_craft = driver.racecraft
			# From the backstretch apron we only cross into the inside groove.
			# Use both the rival's current position and its target lane to leave
			# clear space when it is staying well to the outside of that crossing.
			if other_craft.enabled and other_craft.target_lane > 0.0 and other_craft.launch_weight <= .001:
				var target := race[route_join_index].lerp(racecraft.outside[route_join_index], other_craft.target_lane)
				traffic_inner_edge = minf(lateral,(target-end).dot(right))-1.0
		# Protect the whole lateral crossing, not just the final join point.
		# A faster car can catch us at first overlap and be clear by the end.
		for i in range(index,route.size()):
			var route_lateral := (route[i]-end).dot(right)
			if racecraft.enabled and (_texas_pits() or _phoenix_pits() or _atlanta_pits()):
				# A rival rounding turn two can move across the racing corridor
				# before arrival. Protect that corridor throughout the longer merge,
				# rather than extrapolating its current lateral offset indefinitely.
				var inner_lateral: float = (racecraft.inner[route_join_index]-end).dot(right)
				var outer_lateral: float = (racecraft.outer[route_join_index]-end).dot(right)
				if route_lateral < minf(inner_lateral,outer_lateral)-3.5 or route_lateral > maxf(inner_lateral,outer_lateral)+3.5:
					continue
				if route_lateral < traffic_inner_edge-3.5:
					continue
			elif absf(route_lateral-lateral) > 3.5:
				continue
			var time: float = arrival_times[i-index]
			var predicted: float = longitudinal+other.speed_mps*time-(route[i]-end).dot(heading)
			# A packed Atlanta inside lane can brake behind another car while
			# the pit car is committed. Reserve room for that change of speed.
			var uncertainty := minf(30.0,4.0*time*time) if _atlanta_pits() else 0.0
			# Estimate closing speed where the paths overlap, using the same
			# acceleration forecast that placed the pit car there.
			var crossing_speed := speed
			if atlanta_apron_merge and i > index:
				var segment_time := time-arrival_times[i-index-1]
				if segment_time > .0001:
					var segment_start := maxf(start_distance,route_distances[i-1])
					crossing_speed = (route_distances[i]-segment_start)/segment_time
			var rear_clearance := rear_margin+maxf(0.0,other.speed_mps-crossing_speed)*closing_time
			minimum_gap = minf(minimum_gap,predicted-uncertainty)
			maximum_rear_overlap = maxf(maximum_rear_overlap,predicted+uncertainty+rear_clearance)
		var front_margin := 30.0 if _atlanta_pits() else 12.0
		if (minimum_gap < front_margin and maximum_rear_overlap > 0.0) or position.distance_to(local) < front_margin:
			merge_blocker = str(other.name)
			return false
	return true

func configure_practice(session_node: Node, seed_value: int) -> void:
	practice_cycle = true
	practice_session = session_node
	pit_box_pose = car.global_transform
	cycle_rng.seed = seed_value
	stint_laps = _sample_practice_stint_laps()
	# Spread only the first practice departures across the opening seven minutes.
	# Later releases keep their separate four-to-ten-minute pit dwell below.
	release_delay = cycle_rng.randf_range(0.0,420.0)
	_configure_pit_approach()

func _sample_practice_stint_laps() -> int:
	var full_tank_laps: float = car.track_data.full_tank_range_laps
	if full_tank_laps <= 0.0:
		var state = car.player_state
		var fuel_per_circuit_lap: float = state.fuel_per_lap_gal * (car.track_data.circuit_length_m / state.fuel_reference_lap_m)
		full_tank_laps = state.fuel_capacity_gal / fuel_per_circuit_lap
	var max_laps := floori(PRACTICE_FULL_TANK_FRACTION * full_tank_laps)
	return cycle_rng.randi_range(mini(PRACTICE_MIN_TIMED_LAPS,max_laps),max_laps)

func configure_race_pits(session_node: Node, box_pose: Transform3D) -> void:
	race_pit_cycle = true
	practice_session = session_node
	pit_box_pose = box_pose
	race_plan.configure(self,int(ratings.get("variation_seed",0)))
	cycle_rng.seed = int(ratings.get("variation_seed",0)) ^ 0xB017
	_configure_pit_approach()
	# Do not begin another lap if it would leave too little to reach this box.
	# Include the approach and pit transit, especially with tiny test tanks.
	var pit: PackedVector3Array = car.track_data.ai_pit_path
	var box: Vector3 = car.track.to_local(box_pose.origin)
	var transit_m := 300.0
	var last := pit[0]
	var stall_index: int = car.track_data.nearest_pit_index(box,true) if car.track_data.path_based_pits else -1
	for pit_index in range(pit.size()):
		var point := pit[pit_index]
		if (car.track_data.path_based_pits and pit_index >= stall_index) or (not car.track_data.path_based_pits and point.x >= box.x):
			break
		transit_m += last.distance_to(point)
		last = point
	transit_m += last.distance_to(box)+35.0
	var state = car.player_state
	pit_fuel_trigger_gal = maxf(state.fuel_per_lap_gal,(race_length_m+transit_m)*state.fuel_per_lap_gal/state.fuel_reference_lap_m)

func _pit_connector_join(entry: Vector3) -> int:
	var nearest := 0
	for i in range(race.size()):
		if race[i].distance_squared_to(entry) < race[nearest].distance_squared_to(entry):
			nearest = i
	return nearest

func _pit_connector_start(entry_index: int, approach_m: float) -> int:
	var start_index := entry_index
	while fposmod(race_distances[entry_index]-race_distances[start_index],race_length_m) < approach_m:
		start_index = posmod(start_index-1,race.size())
	return start_index

func _configure_pit_approach() -> void:
	var nearest := _pit_connector_join(car.track_data.ai_pit_path[0])
	pit_approach_join_index = _pit_connector_start(nearest,120.0 if _indy_pits() else 70.0)
	var approach := fposmod(race_distances[nearest]-(950.0 if _texas_pits() else (460.0 if _indy_pits() else 300.0)),race_length_m)
	for i in range(race.size()):
		if absf(race_distances[i]-approach) < absf(race_distances[pit_entry_index]-approach):
			pit_entry_index = i

func _timed_laps() -> int:
	var timing = car.get_parent().get("lap_timing")
	if timing != null:
		for entry in timing.entries:
			if entry.car == car:
				return entry.laps
	return laps

func _update_car_collisions() -> void:
	var wants_ghost: bool = race_plan.retired or mode == Mode.WAITING or mode == Mode.PIT_ENTRY or mode == Mode.PIT_EXIT or car.player_state.is_in_pit_lane
	# Pit cars can overlap racing traffic while their collision exceptions are
	# active. Re-enabling contacts inside a rival lets penetration recovery push
	# the chassis down through the road skin. Wait for physical clearance first.
	if car_ghost and not wants_ghost:
		wants_ghost = _overlaps_rival()
	car_ghost = wants_ghost
	car.set_meta("pit_ghost",car_ghost)
	if contact_filter != null and rivals == contact_filter.cars:
		contact_filter.refresh()
		contact_filter.update_car(car)
		return
	for other in rivals:
		if other == car:
			continue
		var excluded: bool = car_ghost or other.get_meta("pit_ghost",false)
		var other_id: int = other.get_instance_id()
		# Both drivers apply the same symmetric OR of the two ghost flags.
		# Physics-server exclusions only need changing when that result changes.
		if collision_exclusion_states.has(other_id) and collision_exclusion_states[other_id] == excluded:
			continue
		collision_exclusion_states[other_id] = excluded
		if excluded:
			# Both drivers update this pair. Jolt stores duplicate exceptions,
			# so adding it twice would leave contacts disabled after one removal.
			if not other in car.get_collision_exceptions():
				car.add_collision_exception_with(other)
			if not car in other.get_collision_exceptions():
				other.add_collision_exception_with(car)
		else:
			while other in car.get_collision_exceptions():
				car.remove_collision_exception_with(other)
			while car in other.get_collision_exceptions():
				other.remove_collision_exception_with(car)

func _overlaps_rival() -> bool:
	var body_shape: CollisionShape3D = car.get_node("CollisionShape3D")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body_shape.shape
	query.transform = body_shape.global_transform
	query.margin = .05
	query.collision_mask = car.collision_mask
	query.exclude = [car.get_rid()]
	# A space query deliberately ignores the car's collision exceptions, so it
	# can see the rivals that would overlap if those exceptions were removed.
	for hit in car.get_world_3d().direct_space_state.intersect_shape(query,64):
		if hit.collider in rivals:
			return true
	return false

func _update_practice_cycle() -> bool:
	if race_pit_cycle:
		return _update_race_pits()
	if not practice_cycle:
		return false
	if mode == Mode.RACING and (_timed_laps()-stint_start_laps >= stint_laps or practice_session.status == practice_session.Status.FINISHED):
		if posmod(index-pit_entry_index,race.size()) < 8:
			_begin_pit_entry()
	if mode == Mode.PIT_ENTRY:
		var position: Vector3 = car.track.to_local(car.global_position)
		if Vector2(position.x-route[-1].x,position.z-route[-1].z).length() < .8 and car.speed_mps < 1.0:
			car.global_transform = pit_box_pose
			car.reset_dynamics()
			car.player_state.speed_mps = 0.0
			mode = Mode.WAITING
			car.player_state.park_in_stall()
			completed_stints += 1
			release_delay = elapsed+cycle_rng.randf_range(240.0,600.0)
			stint_laps = _sample_practice_stint_laps()
			_build_departure()
			index = 0
			return true
	return false

func _update_race_service() -> bool:
	if not race_pit_cycle or service_started < 0.0:
		return false
	var state = car.player_state
	if not state.update_pit_service(elapsed-service_started,service_duration_seconds):
		return true
	state.pit_stall_state = state.StallState.STOPPED
	completed_fuel_stops += 1
	service_started = -1.0
	release_delay = elapsed
	_build_departure()
	index = 0
	return false

func _update_race_pits() -> bool:
	var control = practice_session.race_control
	var state = car.player_state
	var under_yellow: bool = control != null and control.active()
	if (mode == Mode.RACING or (mode == Mode.FORMATION and under_yellow)) and (practice_session.status == practice_session.Status.RUNNING or state.cooling_down):
		# Pit with about one lap left, allowing enough fuel for the stall transit.
		var wants_pit: bool = state.cooling_down or (control.should_pit(self) if control != null else state.fuel_gal <= pit_fuel_trigger_gal)
		if posmod(index-pit_entry_index,race.size()) < 8 and wants_pit:
			_begin_pit_entry()
	if mode == Mode.PIT_ENTRY:
		var position: Vector3 = car.track.to_local(car.global_position)
		if Vector2(position.x-route[-1].x,position.z-route[-1].z).length() < 1.5 and car.speed_mps < 1.0:
			car.global_transform = pit_box_pose
			if practice_session.is_cooldown():
				mode = Mode.WAITING
				state.park_after_race()
				return true
			car.reset_dynamics()
			car.player_state.set_engine_running(false)
			var plan: Dictionary = control.caution_service_targets.get(car,{}) if under_yellow else {}
			state.start_race_service(cycle_rng.randf_range(REFUEL_MIN_SECONDS,REFUEL_MAX_SECONDS),float(plan.get("fuel",-1.0)),bool(plan.get("tyres",true)))
			service_duration_seconds = car.player_state.service_duration_seconds
			service_started = elapsed
			mode = Mode.WAITING
			return true
	return false

func _begin_pit_entry(inside_return: bool = false, minimum_approach_m: float = 0.0) -> void:
	# Texas telemetry: leave the backstraight early and hold the flat apron
	# through turns 3/4 before the second braking phase into pit road.
	inside_return = inside_return or _texas_pits()
	pit_entry_fast_apron = _indy_pits() and not inside_return and posmod(index-pit_entry_index,race.size()) < 8
	pit_entry_low_line = _phoenix_pits() and not inside_return and racecraft.enabled
	var homestead_entry := _homestead_pits()
	var atlanta_entry: bool = _atlanta_pits() and not inside_return and not car.track_data.ai_pit_entry_approach.is_empty()
	pit_entry_corner_speeds.clear()
	pit_entry_approach_speed = maxf(0.0,car.speed_mps)
	if pit_entry_low_line or ((homestead_entry or atlanta_entry) and mode == Mode.RACING):
		var line_speed: float = formation_speed_kph/3.6 if mode == Mode.FORMATION else _planned_speed()
		pit_entry_approach_speed = maxf(pit_entry_approach_speed,line_speed)
	if race_pit_cycle and practice_session.race_control != null and practice_session.race_control.active():
		practice_session.race_control.commit_pit(car)
	mode = Mode.PIT_ENTRY
	_update_car_collisions()
	var timing = car.get_parent().get("lap_timing")
	if timing != null and not race_pit_cycle:
		timing.invalidate(car)
	route.clear()
	var start: Vector3 = car.track.to_local(car.global_position)
	var pit: PackedVector3Array = car.track_data.ai_pit_path
	var approach: PackedVector3Array = car.track_data.ai_pit_entry_approach
	var use_authored_approach := not inside_return and not approach.is_empty()
	var join := pit_approach_join_index
	if use_authored_approach:
		join = _pit_connector_start(_pit_connector_join(approach[0]),120.0)
	# Follow the circuit until there is enough paved road for the connector.
	route.append(start)
	var cursor := (index+1)%race.size()
	var lateral_offset := start-(_inside_return_point(index) if inside_return else race[index])
	if pit_entry_fast_apron:
		lateral_offset = start-_indy_entry_apron_point(index)
	elif pit_entry_low_line:
		lateral_offset = start-racecraft.inner[index]
	var travelled := 0.0
	# Phoenix settles into the lower groove before the Turn 4 connector.
	while cursor != (join+1)%race.size() or travelled < minimum_approach_m:
		travelled += race[cursor].distance_to(race[posmod(cursor-1,race.size())])
		var point := _inside_return_point(cursor) if inside_return else race[cursor]
		var transition_m := 250.0 if _texas_pits() else (120.0 if inside_return else 80.0)
		var blend := maxf(0.0,1.0-travelled/transition_m)
		if use_authored_approach:
			# Hold the current lane through the lead-in. The long connector
			# then makes the lateral move without a second steering change.
			blend = 1.0-smoothstep(80.0,260.0,travelled)
		elif pit_entry_fast_apron:
			point = _indy_entry_apron_point(cursor)
			var t := clampf(travelled/280.0,0.0,1.0)
			blend = 1.0-t*t*(3.0-2.0*t)
		elif pit_entry_low_line:
			point = racecraft.inner[cursor]
			blend = 1.0-smoothstep(0.0,120.0,travelled)
		route.append(point+lateral_offset*blend)
		cursor = (cursor+1)%race.size()
	start = route[-1]
	var tangent := (race[(join+1)%race.size()]-race[join]).normalized()
	if pit_entry_fast_apron:
		tangent = (_indy_entry_apron_point((join+1)%race.size())-_indy_entry_apron_point(join)).normalized()
	elif pit_entry_low_line:
		tangent = (racecraft.inner[(join+1)%race.size()]-racecraft.inner[join]).normalized()
	elif inside_return:
		tangent = (_inside_return_point((join+1)%race.size())-_inside_return_point(join)).normalized()
	var connection := approach if use_authored_approach else pit
	var end_tangent := (connection[1]-connection[0]).normalized()
	var span := start.distance_to(connection[0])
	for i in range(1,101):
		var t := i/100.0
		route.append((2*t*t*t-3*t*t+1)*start+(t*t*t-2*t*t+t)*tangent*span+(-2*t*t*t+3*t*t)*connection[0]+(t*t*t-t*t)*end_tangent*span)
	if use_authored_approach:
		route.append_array(approach.slice(1))
	pit_entry_lane_distance = 0.0
	for i in range(route.size()-1):
		pit_entry_lane_distance += route[i].distance_to(route[i+1])
	var box: Vector3 = car.track.to_local(pit_box_pose.origin)
	# Atlanta's 13.5 m stall spacing needs the turn-in to start after the
	# preceding box; a 35 m connector sweeps through parked neighbours.
	var stall_index: int = car.track_data.pit_approach_index(box,8.0 if _atlanta_pits() else car.track_data.pit_stall_turn_in_m,true) if car.track_data.path_based_pits else -1
	var first_pit_index: int = car.track_data.ai_pit_entry_join_index if use_authored_approach else 0
	for pit_index in range(first_pit_index,pit.size()):
		var point := pit[pit_index]
		if (car.track_data.path_based_pits and pit_index >= stall_index) or (not car.track_data.path_based_pits and point.x >= box.x-35.0):
			break
		if point.distance_to(route[-1]) > .1:
			route.append(point)
	var turn := route[-1]
	var turn_index := route.size()-1
	for i in range(1,31):
		var t := i/30.0
		if car.track_data.path_based_pits:
			var forward: Vector3 = car.track.global_basis.inverse()*(-pit_box_pose.basis.z)
			var entry_heading := (pit[mini(stall_index+1,pit.size()-1)]-pit[maxi(0,stall_index-1)]).normalized()
			var distance := turn.distance_to(box)
			route.append((2*t*t*t-3*t*t+1)*turn+(t*t*t-2*t*t+t)*entry_heading*distance+(-2*t*t*t+3*t*t)*box+(t*t*t-t*t)*forward*distance)
		else:
			route.append(Vector3(lerpf(turn.x,box.x,t),lerpf(turn.y,box.y,t),lerpf(turn.z,box.z,t*t*(3.0-2.0*t))))
	route_distances = PackedFloat64Array([0.0])
	for i in range(route.size()-1):
		route_distances.append(route_distances[-1]+route[i].distance_to(route[i+1]))
	pit_entry_stall_turn_distance = route_distances[-1]-route_distances[turn_index]
	index = 0
	var precise_limiter := pit_entry_fast_apron or pit_entry_low_line or homestead_entry or atlanta_entry
	if _texas_pits() or precise_limiter:
		# The pit-path origin is the apron approach, not the limiter line.
		for i in range(route.size()):
			if car.track_data.contains_speed_limit_zone(route[i]):
				pit_entry_lane_distance = route_distances[i]
				if precise_limiter and i > 0:
					# Locate the painted boundary between samples; a whole route
					# segment can otherwise move the braking point past the line.
					var before := 0.0
					var after := 1.0
					for step in range(12):
						var middle := (before+after)*.5
						if car.track_data.contains_speed_limit_zone(route[i-1].lerp(route[i],middle)):
							after = middle
						else:
							before = middle
					pit_entry_lane_distance = lerpf(route_distances[i-1],route_distances[i],after)
				if homestead_entry or atlanta_entry:
					_cache_pit_entry_corner_speeds(i,use_authored_approach,atlanta_entry)
				break

func _cache_pit_entry_corner_speeds(limiter_index: int, use_player_pace: bool, atlanta_entry: bool) -> void:
	# Preview the flat pit-road bends and the limiter together.
	pit_entry_corner_speeds.resize(limiter_index+1)
	pit_entry_corner_speeds[limiter_index] = car.track_data.speed_limit_kph/3.6
	for i in range(limiter_index-1,-1,-1):
		var at := route_distances[i]
		var a := _sample_path(route,route_distances,at-15.0)
		var c := _sample_path(route,route_distances,at+15.0)
		var incoming := Vector2(route[i].x-a.x,route[i].z-a.z)
		var outgoing := Vector2(c.x-route[i].x,c.z-route[i].z)
		var curvature := absf(incoming.angle_to(outgoing))/maxf(.001,(incoming.length()+outgoing.length())*.5)
		var corner_speed := sqrt(HOMESTEAD_PIT_CORNER_ACCEL_MPS2/maxf(curvature,.00001))
		var braking := PIT_ENTRY_BRAKING_MPS2
		if use_player_pace:
			var remaining := pit_entry_lane_distance-at
			if atlanta_entry and remaining > 210.0:
				corner_speed = INF
			var pace := ATLANTA_PIT_ENTRY_PACE if atlanta_entry else HOMESTEAD_PIT_ENTRY_PACE
			corner_speed = minf(corner_speed,_pit_entry_pace(remaining,pace))
			# The recording uses firmer braking before Turn 3 than it does
			# on the flat pit road. Keep the limiter approach conservative.
			if not atlanta_entry and remaining > 625.0:
				braking = HOMESTEAD_BACKSTRETCH_BRAKING_MPS2
		var next_speed := pit_entry_corner_speeds[i+1]
		var braking_speed := sqrt(next_speed*next_speed+2.0*braking*(route_distances[i+1]-at))
		pit_entry_corner_speeds[i] = minf(corner_speed,braking_speed)

func _pit_entry_pace(remaining: float, pace: Array) -> float:
	var previous := Vector2(0,car.track_data.speed_limit_kph)
	for sample: Vector2 in pace:
		if remaining <= sample.x:
			return lerpf(previous.y,sample.y,(remaining-previous.x)/(sample.x-previous.x))/3.6
		previous = sample
	return previous.y/3.6

func _indy_entry_apron_point(at_index: int) -> Vector3:
	# The corridor's inner bound is 1.7 m outside the inside paint. Another 3.5 m
	# inward puts the car in the middle of Indy's 3.66 m paved apron.
	var point := _inside_return_point(at_index)
	if racecraft.enabled:
		var inward: Vector3 = racecraft.inner[at_index]-racecraft.outer[at_index]
		inward.y = 0.0
		point = racecraft.inner[at_index]+inward.normalized()*3.5
	point.y = .008
	return point

func _inside_return_point(at_index: int) -> Vector3:
	if racecraft.enabled:
		# The corridor's inner edge is at -8 m; the apron spans -10 to -16 m.
		# Aim at its centre (-13 m), with the whole car below the white line.
		var inward: Vector3 = racecraft.inner[at_index]-racecraft.outer[at_index]
		inward.y = 0.0
		return racecraft.inner[at_index]+inward.normalized()*(20.0 if _texas_pits() else 5.0)
	var tangent := (race[(at_index+1)%race.size()]-race[at_index]).normalized()
	return race[at_index]-tangent.cross(Vector3.UP).normalized()*13.0

func _pit_entry_speed() -> float:
	var position: Vector3 = car.track.to_local(car.global_position)
	var next := mini(index+1,route.size()-1)
	var offset := maxf(0.0,(position-route[index]).dot((route[next]-route[index]).normalized()))
	var progress := route_distances[index]+offset
	var remaining := maxf(0.0,route_distances[-1]-progress)
	var lane_speed: float = car.track_data.speed_limit_kph/3.6
	if pit_entry_fast_apron or pit_entry_low_line or not pit_entry_corner_speeds.is_empty():
		# Carry approach speed until braking is needed for the limiter or stall.
		var lane_envelope := sqrt(lane_speed*lane_speed+2.0*PIT_ENTRY_BRAKING_MPS2*maxf(0.0,pit_entry_lane_distance-progress-2.0))
		# Hold lane speed until braking for the assigned stall connector.
		var twice_decel := 2.0*PIT_STALL_DECEL_MPS2
		var turn_speed_squared := PIT_STALL_TURN_MPS*PIT_STALL_TURN_MPS
		var stall_envelope := sqrt(twice_decel*remaining)
		var stall_turn := sqrt(turn_speed_squared+twice_decel*maxf(0.0,remaining-pit_entry_stall_turn_distance))
		# Join the approach and stall braking envelopes at lane speed.
		var stop_braking_distance := lane_speed*lane_speed/twice_decel
		var turn_braking_distance := maxf(0.0,lane_speed*lane_speed-turn_speed_squared)/twice_decel
		var stall_approach := maxf(stop_braking_distance,pit_entry_stall_turn_distance+turn_braking_distance)
		if remaining > stall_approach:
			stall_envelope = sqrt(lane_speed*lane_speed+2.0*PIT_ENTRY_BRAKING_MPS2*(remaining-stall_approach))
			stall_turn = stall_envelope
		var speed := minf(minf(pit_entry_approach_speed,lane_envelope),minf(stall_envelope,stall_turn))
		if next < pit_entry_corner_speeds.size():
			var segment := maxf(.001,route_distances[next]-route_distances[index])
			var corner_speed := lerpf(pit_entry_corner_speeds[index],pit_entry_corner_speeds[next],clampf(offset/segment,0.0,1.0))
			speed = minf(speed,corner_speed)
		return speed
	if _texas_pits():
		var apron_speed := 235.0/3.6
		# Distance-based braking preserves a continuous request at commitment.
		var approach_speed := sqrt(maxf(apron_speed*apron_speed,pit_entry_approach_speed*pit_entry_approach_speed-2.0*14.0*progress))
		var lane_envelope := sqrt(lane_speed*lane_speed+2.0*10.0*maxf(0.0,pit_entry_lane_distance-progress-10.0))
		var stall_envelope := sqrt(2.0*3.0*remaining)
		# Preview the 8 m/s stall turn instead of stepping down at 40 metres.
		var stall_turn := sqrt(64.0+2.0*3.0*maxf(0.0,remaining-40.0))
		if remaining > 150.0:
			stall_envelope = sqrt(900.0+2.0*10.0*(remaining-150.0))
			stall_turn = sqrt(724.0+2.0*10.0*(remaining-150.0))
		return minf(minf(approach_speed,lane_envelope),minf(stall_envelope,stall_turn))
	# Brake before the lane and progressively slow for the stall approach.
	var speed := sqrt(lane_speed*lane_speed+2.0*8.0*maxf(0.0,pit_entry_lane_distance-progress-10.0))
	speed = minf(speed,sqrt(2.0*3.0*remaining))
	return minf(speed,8.0) if remaining < 40.0 else speed

func _merge_route_speed(_at_index: int, _remaining: float) -> float:
	return _planned_speed()

func _merge_arrival_times(start_distance: float) -> PackedFloat64Array:
	# Integrate once along the remaining route, sharing the driver's spatial
	# speed targets and the car's acceleration. Restart predictions begin at
	# the actual stopped speed, without imposing a fictitious 72 km/h cruise.
	var times := PackedFloat64Array()
	var speed := maxf(0,car.speed_mps)
	var elapsed := 0.0
	var distance := start_distance
	for i in range(index,route.size()):
		var destination: float = maxf(distance,route_distances[i])
		while distance < destination-.0001:
			var step := minf(2.0,destination-distance)
			var target := _merge_route_speed(i,route_distances[-1]-distance)
			if car.track_data.contains_speed_limit_zone(route[i]):
				target = minf(target,car.track_data.speed_limit_kph/3.6)
			var acceleration := 8.0
			if car.has_method("available_acceleration"):
				acceleration = maxf(.1,car.available_acceleration(speed))
			var next_speed := minf(maxf(.1,target),sqrt(speed*speed+2*acceleration*step))
			if speed > target:
				var configured_braking: Variant = car.get("braking_limit")
				var braking: float = maxf(.1,float(configured_braking)) if configured_braking is float or configured_braking is int else 8.0
				next_speed = maxf(maxf(.1,target),sqrt(maxf(0,speed*speed-2*braking*step)))
			elapsed += 2*step/maxf(.1,speed+next_speed)
			speed = next_speed
			distance += step
		times.append(elapsed)
	return times
