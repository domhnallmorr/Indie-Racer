extends RefCounted
## Seeded fuel range, traffic stops and mechanical failures for both AI drivers.
const Rules = preload("res://game/race/incident_rules.gd")
const RETIREMENT_CHANCE := Rules.EVENT_CHANCE
const LIMP_SPEED_KPH := 100.0
const FailureType = Rules.Kind
const STOP_DWELL_SECONDS := 15.0
const TRAFFIC_STOP_CHANCE := .30
const TRAFFIC_WINDOW_LAPS := 4
const TRAFFIC_GAP_S := 2.0
const TRAFFIC_DELAY_S := 1.0
const TRAFFIC_LOSS_MPS := .8
const FINISH_RESERVE_LAPS := .12
const MAX_SAVING_STOPS := 2
const FUEL_SAVING_CHANCE := .30
var willing_to_save := false
var mix_lap := -1
var traffic_stop_rng := RandomNumberGenerator.new()
var traffic_stop_stint := -1
var traffic_stop_taken := false
var backmarker: Node3D
var held_since := 0.0
var extra_range_laps := 0
var failure_progress := INF
var failure_type := FailureType.ENGINE
var returning := false
var return_distance := 0.0
var return_collision_layer := 0
var return_collision_mask := 0
var retired := false
var recovered := false
var stopping_time := 0.0
var stopped_time := 0.0
var distance := 0.0
var initial_offset := Vector3.ZERO
var smoke: CPUParticles3D
var recovery_visual: Node3D
var crash_motion = preload("res://game/race/incident_motion.gd").new()

func configure(driver, seed_value: int) -> void:
	mix_lap = -1
	traffic_stop_rng.seed = seed_value ^ 0x7AFF1C
	traffic_stop_stint = -1
	traffic_stop_taken = false
	backmarker = null
	var strategy_rng := RandomNumberGenerator.new()
	strategy_rng.seed = seed_value ^ 0x517A
	var draw := strategy_rng.randf()
	# One decision per driver for the whole race, including restarts.
	willing_to_save = strategy_rng.randf() < FUEL_SAVING_CHANCE
	extra_range_laps = -2 if draw < .1 else (-1 if draw < .3 else (0 if draw < .7 else (2 if draw < .9 else 3)))
	var state = driver.car.player_state
	var nominal_range: float = state.fuel_capacity_gal/state.fuel_per_lap_gal
	# Short-range profiles must stay usable with the small debug race tanks.
	# Keep at least one lap, or the baseline range if that is already shorter.
	var range_laps := maxf(minf(1.0,nominal_range),nominal_range+extra_range_laps)
	state.fuel_per_lap_gal = state.fuel_capacity_gal/range_laps
	var event := Rules.schedule(seed_value,driver.practice_session.race_laps,driver.practice_session.incident_chance_scale())
	failure_progress = event.progress
	failure_type = event.kind
	driver.car.set_meta("strategy_extra_laps",extra_range_laps)

func _green_racing(driver, control) -> bool:
	var session = driver.practice_session
	return (control != null and session.session_type == session.SessionType.RACE and session.status == session.Status.RUNNING
		and not control.active() and control.restart_launch == null and driver.mode == driver.Mode.RACING
		and not driver.car_ghost and not driver.car.human_controlled and not returning and not retired
		and driver.racecraft.enabled and driver.racecraft.launch_weight <= 0.0
		and driver.racecraft.green_launch_lane_hold_remaining_s <= 0.0 and driver.racecraft.green_launch_acceleration_remaining_s <= 0.0)

func _lap_burn(driver) -> float:
	var state = driver.car.player_state
	return maxf(driver.race_length_m,driver.car.track_data.circuit_length_m)*state.fuel_per_lap_gal/state.fuel_reference_lap_m

# Pit entry is available only once per lap. Keep the existing allowance for
# reaching the stall at normal burn, even when the next racing lap is lean.
func pit_trigger(driver, mix: int) -> float:
	var state = driver.car.player_state
	return driver.pit_fuel_trigger_gal-_lap_burn(driver)*(1.0-state.MIX_BURN[mix])

## Forecast at green-flag fuel consumption. Cautions and traffic can move the stop.
func estimated_laps_to_stop(driver, laps_to_flag: float) -> float:
	var state = driver.car.player_state
	var mix: int = state.active_fuel_mix()
	var burn: float = _lap_burn(driver) * state.MIX_BURN[mix]
	if burn <= 0.0 or laps_to_flag <= 0.0:
		return NAN
	if state.fuel_gal >= burn * laps_to_flag:
		return INF
	return maxf(0.0, (state.fuel_gal - pit_trigger(driver, mix)) / burn)

func _range_laps(driver, mix: int, stops: int, to_entry: float) -> float:
	var state = driver.car.player_state
	var normal := _lap_burn(driver)
	var burn: float = normal*state.MIX_BURN[mix]
	if stops == 0:
		return state.fuel_gal/burn
	var transit: float = maxf(0.0,driver.pit_fuel_trigger_gal/normal-1.0)
	var extra_laps := maxi(0,ceili((state.fuel_gal-pit_trigger(driver,mix))/burn-to_entry))
	# Any fuel left at the stall is replaced by the fill. Only the last
	# tank can contribute a fractional lap at the finish.
	var full_range: float = state.fuel_capacity_gal/burn
	return to_entry+extra_laps+(stops-1)*floorf(full_range-.05)+transit+full_range

func _worth_saving(driver, mix: int, deficit: float) -> bool:
	var state = driver.car.player_state
	var track = driver.car.track_data
	# Estimate the time lost over the laps actually needed to save the
	# deficit. Assume 60% power-limited running and no guaranteed tow.
	var speed := 85.0
	if "reference_lap_s" in driver and driver.reference_lap_s > 0.0:
		speed = driver.race_length_m/driver.reference_lap_s
	var saving_laps: float = deficit/(1.0-state.MIX_BURN[mix])
	var loss: float = saving_laps*driver.race_length_m/speed*.6*(pow(state.MIX_POWER[mix],-1.0/3.0)-1.0)
	var lane_m: float = track.speed_zone_bounds.size.length()
	var splash: float = lane_m*(3.6/track.speed_limit_kph-1.0/speed)+state.TYRE_SERVICE_SECONDS+5.0
	return loss < splash

func _choose_mix(driver, remaining: float) -> int:
	var state = driver.car.player_state
	if not willing_to_save or _lap_burn(driver) <= 0.0 or state.punctured or remaining <= 0.0:
		return state.FuelMix.NORMAL
	var reserve := minf(FINISH_RESERVE_LAPS,remaining*.03)
	var to_entry: float = fposmod(driver.race_distances[driver.pit_entry_index]-driver.race_distances[driver.index],driver.race_length_m)/driver.race_length_m
	if posmod(driver.index-driver.pit_entry_index,driver.race.size()) < 8:
		to_entry = 0.0
	for stops in range(MAX_SAVING_STOPS+1):
		var deficit := remaining-_range_laps(driver,state.FuelMix.NORMAL,stops,to_entry)
		if deficit <= 0.0 and (state.fuel_mix == state.FuelMix.NORMAL or deficit <= -reserve):
			break
		for mix in [state.FuelMix.LEAN,state.FuelMix.EXTRA_LEAN]:
			if _range_laps(driver,mix,stops,to_entry) >= remaining+reserve and _worth_saving(driver,mix,deficit+reserve):
				return mix
	return state.FuelMix.NORMAL

func _update_mix(driver) -> void:
	var state = driver.car.player_state
	var control = driver.practice_session.race_control
	if driver.car.human_controlled or control == null:
		return
	# Compare at the same timing line each lap. Fractional progress between
	# gates can otherwise make a borderline plan alternate every few seconds.
	if driver.mode != driver.Mode.RACING or control.active() or state.is_in_pit_lane:
		mix_lap = -1
		return
	var entry: Dictionary = control.timing_entries.get(driver.car,{})
	if not entry.get("armed",false) or mix_lap == entry.laps or not _green_racing(driver,control):
		return
	mix_lap = entry.laps
	var mix := _choose_mix(driver,control.projected_laps_to_flag(driver.car))
	if mix != state.fuel_mix:
		state.adjust_fuel_mix(mix-state.fuel_mix)
		control.log_event("fuel_mix",driver.car,{"mix":state.MIX_NAMES[mix],"fuel_gal":state.fuel_gal})

# Follow only the cars actually constraining this queue. A car in a separate
# lane, even one a lap down, does not count towards the delay.
func _traffic_source(driver, control) -> Node3D:
	var blocker: Node3D = driver.racecraft.limiting_car
	var previous_gap := 0.0
	while is_instance_valid(blocker):
		var gap := INF
		for other in driver.racecraft.nearby:
			if other.car == blocker:
				gap = other.gap
				break
		if gap <= previous_gap or gap > driver.car.speed_mps*TRAFFIC_GAP_S:
			break
		if blocker.get_meta("pit_ghost",false) or blocker.get_meta("withdrawing",false) or control._in_pits(blocker):
			break
		if control.is_lap_traffic(driver.car,blocker):
			return blocker
		var rival := blocker.get_node_or_null("Driver")
		if rival == null or not rival.traffic_reason.begins_with("collision_guard_"):
			break
		previous_gap = gap
		blocker = rival.racecraft.limiting_car
	return null

func observe_traffic(driver, requested: float, limited: float) -> void:
	var source: Node3D
	var control = driver.practice_session.race_control
	# Start observing one lap before the window, so a delay already in
	# progress counts when the first eligible pit entry arrives.
	if (requested-limited >= TRAFFIC_LOSS_MPS and driver.traffic_reason.begins_with("collision_guard_")
			and _green_racing(driver,control)
			and driver.car.player_state.fuel_gal <= driver.pit_fuel_trigger_gal+(TRAFFIC_WINDOW_LAPS+1)*_lap_burn(driver)):
		source = _traffic_source(driver,control)
	if source != backmarker:
		backmarker = source
		held_since = driver.simulated_seconds

func should_pit_for_traffic(driver, control) -> bool:
	if driver.car.player_state.fuel_mix != driver.car.player_state.FuelMix.NORMAL:
		return false
	if not is_instance_valid(backmarker) or driver.simulated_seconds-held_since < TRAFFIC_DELAY_S or not _green_racing(driver,control):
		return false
	if driver.completed_fuel_stops == traffic_stop_stint:
		return traffic_stop_taken
	var state = driver.car.player_state
	var burn := _lap_burn(driver)
	if burn <= 0.0:
		return false
	var until_stop := ceili((state.fuel_gal-driver.pit_fuel_trigger_gal)/burn)
	if until_stop < 1 or until_stop > TRAFFIC_WINDOW_LAPS or _traffic_source(driver,control) != backmarker:
		return false
	var remaining: float = driver.practice_session.race_laps-control._race_progress()
	if state.fuel_gal >= remaining*burn:
		return false
	# Compare the regular plan with a conservative early plan. Budget the
	# normal pit-entry reserve on each new tank. Never assume a future yellow.
	var full_range: float = state.fuel_capacity_gal/burn
	var stint_laps := ceili((state.fuel_capacity_gal-driver.pit_fuel_trigger_gal)/burn)
	if stint_laps <= 0:
		return false
	var early_stops := ceili(remaining/stint_laps)
	var normal_stops := ceili((remaining-until_stop)/full_range)
	if early_stops > normal_stops:
		return false
	# Pit entry spans several updates. One decision lasts until service,
	# including if the driver catches another backmarker next lap.
	traffic_stop_stint = driver.completed_fuel_stops
	traffic_stop_taken = traffic_stop_rng.randf() < TRAFFIC_STOP_CHANCE
	control.log_event("traffic_pit_decision",driver.car,{"backmarker":str(backmarker.name),
		"laps_early":until_stop,"held_s":driver.simulated_seconds-held_since,"pit":traffic_stop_taken})
	return traffic_stop_taken

func update(driver, delta: float) -> bool:
	if crash_motion.started:
		crash_motion.update(driver.car,driver.practice_session.race_control,driver.pit_box_pose,delta)
		recovered = crash_motion.recovered
		return true
	if returning:
		_update_return(driver,delta)
		return true
	if not retired:
		_update_mix(driver)
		if not is_finite(failure_progress) or driver.practice_session.status != driver.practice_session.Status.RUNNING:
			return false
		var control = driver.practice_session.race_control
		if driver.practice_session.incident_mode == "off":
			return false
		if driver.mode != driver.Mode.RACING:
			return false
		var timing = driver.car.get_parent().get("lap_timing")
		for entry in timing.entries:
			if entry.car == driver.car and maxf(0.0,(timing._track_progress(entry)-1.0)/timing.gates.size()) >= failure_progress:
				if failure_type != FailureType.CRASH or (control != null and control.scripted_incident_allowed() and control.in_turn(driver.car)):
					fail(driver,failure_type)
				break
		if returning:
			_update_return(driver,delta)
			return true
		if not retired:
			return false
		if crash_motion.started:
			return true
	if recovered:
		return true
	var car = driver.car
	if car.speed_mps > 0.0 or stopping_time < 3.0:
		stopping_time += delta
		var old_speed: float = car.speed_mps
		car.speed_mps = move_toward(old_speed,0.0,6.0*delta)
		distance += (old_speed+car.speed_mps)*.5*delta
		var at := fposmod(distance,driver.race_length_m)
		var point: Vector3 = driver._sample_path(driver.race,driver.race_distances,at)
		var ahead: Vector3 = driver._sample_path(driver.race,driver.race_distances,fposmod(at+2.0,driver.race_length_m))
		var right := (ahead-point).normalized().cross(Vector3.UP).normalized()
		var shoulder: Vector3 = point-right*13.0
		if driver.racecraft.enabled:
			shoulder = driver._sample_path(driver.racecraft.inner,driver.race_distances,at)-right*3.0
		var blend := smoothstep(0.0,3.0,stopping_time)
		# Also completes the pull-over for a failure at unusually low speed.
		var next: Vector3 = car.track.to_global((point+initial_offset).lerp(shoulder,blend))
		var query := PhysicsRayQueryParameters3D.create(next+Vector3.UP*6,next-Vector3.UP*12,1)
		var excluded: Array[RID] = [car.get_rid()]
		for rival in driver.rivals:
			excluded.append(rival.get_rid())
		query.exclude = excluded
		var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			next.y = hit.position.y+.025
		var heading: Vector3 = next-car.global_position
		heading.y = 0.0
		if heading.length_squared() > .00001:
			car.global_basis = Basis.looking_at(heading.normalized(),Vector3.UP)
		car.global_position = next
		car.player_state.speed_mps = car.speed_mps
		if car.speed_mps == 0.0 and stopping_time >= 3.0:
			car.reset_dynamics()
	else:
		stopped_time += delta
		if stopped_time >= STOP_DWELL_SECONDS:
			if is_instance_valid(recovery_visual):
				recovery_visual.handoff()
			car.global_transform = driver.pit_box_pose
			car.reset_dynamics()
			car.player_state.pit_stall_state = car.player_state.StallState.STOPPED
			car.update_zone_state()
			if is_instance_valid(smoke):
				smoke.emitting = false
			recovered = true
	return true

func fail(driver, kind: int = FailureType.ENGINE) -> void:
	if retired or returning:
		return
	var control = driver.practice_session.race_control
	if kind == FailureType.CRASH and (control == null or not control.scripted_incident_allowed() or not control.in_turn(driver.car)):
		return
	failure_type = kind
	failure_progress = INF
	driver.car.player_state.incident_name = failure_name()
	if Rules.returns_to_pits(kind):
		if control != null:
			control.record_incident("On-track incident", failure_name() + " — headed to pits", driver.car)
		driver.car.player_state.punctured = kind == FailureType.PUNCTURE
		_begin_return(driver)
		return
	retired = true
	var car = driver.car
	car.set_meta("retired",true)
	car.set_meta("pit_ghost",true)
	preload("res://game/ai/car_contact_filter.gd").notify(car)
	driver.car_ghost = true
	car.collision_layer = 0
	car.collision_mask = 0
	car.player_state.set_engine_running(false)
	car.player_state.terminal_failure = true
	driver.service_started = -1.0
	var timing = car.get_parent().get("lap_timing")
	timing.retire(car,failure_name())
	if control != null:
		control.call_caution(failure_name()+": "+str(car.get_meta("driver_name",car.name)))
		if control.active():
			recovery_visual = preload("res://game/race/retirement_recovery_visual.gd").new()
			recovery_visual.configure(car,control,driver.pit_box_pose)
	if kind == FailureType.CRASH:
		crash_motion.begin(car,control,true)
		if is_instance_valid(recovery_visual):
			crash_motion.returning_to_box.connect(recovery_visual.handoff, CONNECT_ONE_SHOT)
		return
	var local: Vector3 = car.track.to_local(car.global_position)
	# Project onto the current segment to avoid jumping backwards on failure.
	var a: Vector3 = driver.race[driver.index]
	var b: Vector3 = driver.race[(driver.index+1)%driver.race.size()]
	var fraction := clampf((local-a).dot(b-a)/maxf(a.distance_squared_to(b),.001),0,1)
	distance = lerpf(driver.race_distances[driver.index],driver.race_distances[driver.index+1],fraction)
	initial_offset = local-a.lerp(b,fraction)
	if kind == FailureType.ENGINE:
		_create_smoke(car)

func failure_name() -> String:
	return Rules.NAMES[failure_type]

func _begin_return(driver) -> void:
	returning = true
	return_distance = 0.0
	var car = driver.car
	return_collision_layer = car.collision_layer
	return_collision_mask = car.collision_mask
	car.set_meta("withdrawing",failure_type != FailureType.PUNCTURE)
	car.set_meta("pit_ghost",true)
	preload("res://game/ai/car_contact_filter.gd").notify(car)
	car.collision_layer = 0
	car.collision_mask = 0
	driver.service_started = -1.0
	# Allow enough road for the slowdown and lateral transition. A failure
	# immediately before pit entry takes another inside lap instead of diving in.
	var lane_speed: float = car.track_data.speed_limit_kph/3.6
	var approach := maxf(100.0,(car.speed_mps*car.speed_mps-lane_speed*lane_speed)/12.0+100.0)
	driver._begin_pit_entry(true,approach)

func _update_return(driver, delta: float) -> void:
	var car = driver.car
	var remaining: float = driver.route_distances[-1]-return_distance
	var lane_speed: float = car.track_data.speed_limit_kph/3.6
	var target := minf(LIMP_SPEED_KPH/3.6,sqrt(2.0*3.0*maxf(0.0,remaining)))
	target = minf(target,sqrt(lane_speed*lane_speed+12.0*maxf(0.0,driver.pit_entry_lane_distance-return_distance-10.0)))
	if remaining < 40.0:
		target = minf(target,8.0)
	var old_speed: float = car.speed_mps
	car.speed_mps = move_toward(old_speed,target,6.0*delta)
	var travelled := minf(remaining,(old_speed+car.speed_mps)*.5*delta)
	return_distance += travelled
	var next: Vector3 = car.track.to_global(driver._sample_path(driver.route,driver.route_distances,return_distance))
	var query := PhysicsRayQueryParameters3D.create(next+Vector3.UP*6,next-Vector3.UP*12,1)
	var excluded: Array[RID] = [car.get_rid()]
	for rival in driver.rivals:
		excluded.append(rival.get_rid())
	query.exclude = excluded
	var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		next.y = hit.position.y+.025
	var heading: Vector3 = next-car.global_position
	heading.y = 0.0
	if heading.length_squared() > .00001:
		car.global_basis = Basis.looking_at(heading.normalized(),Vector3.UP)
	car.global_position = next
	car.player_state.speed_mps = car.speed_mps
	car.player_state.consume_distance(travelled)
	car.update_zone_state()
	car._update_visual_grounding(delta)
	if remaining-travelled <= .02:
		car.global_transform = driver.pit_box_pose
		car.reset_dynamics()
		car.player_state.speed_mps = 0.0
		car.player_state.set_engine_running(false)
		car.player_state.pit_stall_state = car.player_state.StallState.STOPPED
		car.update_zone_state()
		driver.mode = driver.Mode.WAITING
		returning = false
		if failure_type == FailureType.PUNCTURE:
			if driver.practice_session.is_cooldown():
				car.player_state.park_after_race()
				return
			# Retirement returns disable all contacts. A repaired car needs the
			# road again; normal pit ghosting still excludes nearby cars.
			car.collision_layer = return_collision_layer
			car.collision_mask = return_collision_mask
			driver._update_car_collisions()
			car.player_state.start_race_service(driver.cycle_rng.randf_range(10.0,13.0))
			driver.service_duration_seconds = car.player_state.service_duration_seconds
			driver.service_started = driver.elapsed
			return
		retired = true
		recovered = true
		car.set_meta("withdrawing",false)
		car.set_meta("retired",true)
		car.player_state.terminal_failure = true
		car.get_parent().lap_timing.retire(car,failure_name())

func _create_smoke(car: Node3D) -> void:
	smoke = CPUParticles3D.new()
	smoke.name = "EngineFailureSmoke"
	smoke.position = Vector3(0,.8,1.5)
	smoke.local_coords = false
	smoke.amount = 90
	smoke.lifetime = 3.0
	smoke.direction = Vector3(0,1,.3)
	smoke.spread = 35
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.5
	smoke.gravity = Vector3(0,.6,0)
	smoke.scale_amount_min = .5
	smoke.scale_amount_max = 1.2
	var growth := Curve.new()
	growth.add_point(Vector2(0,.25))
	growth.add_point(Vector2(1,2.0))
	smoke.scale_amount_curve = growth
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0,.15,1.0])
	fade.colors = PackedColorArray([Color(.45,.45,.48,0),Color(.45,.45,.48,.55),Color(.65,.65,.67,0)])
	smoke.color_ramp = fade
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2.2,2.2)
	var material := ShaderMaterial.new()
	material.shader = preload("res://game/race/engine_smoke.gdshader")
	mesh.material = material
	smoke.mesh = mesh
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(smoke)
	smoke.emitting = true
