extends Node
var ai_clock = preload("res://game/ai/update_clock.gd").new()
## Shared state for future limiter, timing and pit systems. No driving logic.
signal pit_lane_changed(in_pit_lane: bool)
var is_in_pit_lane := false
var assigned_pit_box_id := ""
var is_in_pit_speed_zone := false
var speed_mps := 0.0
signal pit_stall_changed
signal pit_service_started
signal fuel_changed
enum StallState { NONE, STOPPED, SERVICING, RELEASING }
var cooling_down := false
var pit_stall_state: StallState = StallState.NONE
var engine_running := true
var punctured := false
var terminal_failure := false
var incident_name := ""
var limp_required := false
var car: Node3D
var session: Node
var stall_pose := Transform3D.IDENTITY
var stopped_seconds := 0.0
const US_GALLON_LITRES := 3.785411784
const FUEL_STEP_GAL := 5.0
const LOW_FUEL_LAPS := 3.0
enum FuelMix { NORMAL, LEAN, EXTRA_LEAN }
const MIX_NAMES := ["Normal", "Lean", "Extra Lean"]
const MIX_BURN := [1.0, .97, .93]
const MIX_POWER := [1.0, .98, .955]
var fuel_mix := FuelMix.NORMAL
var fuel_capacity_gal := 35.0
var fuel_density_kg_l := 0.792
var fuel_range_laps := 60.0
var fuel_reference_lap_m := 1609.344
var selected_fuel_gal := 35.0
var fuel_gal := 35.0
var fuel_per_lap_gal := 35.0/60.0
var fuel_burn_factor := 1.0
var service_remaining := 0.0
var service_initial_fuel := 0.0
var service_duration_seconds := 10.0
var service_target_fuel := 35.0
var service_change_tyres := true
var service_fuel_only := false
var pit_service_call := ""
var service_fault := PitFault.NONE
var service_fault_seconds := 0.0
var service_fuel_seconds := 0.0
var service_work_complete := false
var race_fuel_target_gal := -1.0
var race_change_tyres := true
const SERVICE_SETUP_SECONDS := 2.0
const TYRE_SERVICE_SECONDS := 6.0
# Mean normal execution loss is 0.70625 s, keeping a clean full stop near 11.5 s.
const RACE_FULL_TANK_SECONDS := 10.8
const REFUEL_MIN_SECONDS := 10.0
const REFUEL_MAX_SECONDS := 13.0
var refuel_rng := RandomNumberGenerator.new()
var pit_fault_rng := RandomNumberGenerator.new()
enum PitFault { NONE, TYRES, FUEL_CONNECT, FUEL_DISCONNECT, RESTART }

# Four conditions ordered FL, FR, RL, RR; aggregate retained for AI pace.
const TYRE_LIFE_M := 1609.344*100.0
var tyre_life_m := TYRE_LIFE_M
const WORN_TYRE_GRIP := 0.70
const WORN_TYRE_PACE_PENALTY_S := 2.0
var tyre_conditions := PackedFloat64Array([1.0,1.0,1.0,1.0])
var tyre_condition: float:
	get:
		return (tyre_conditions[0]+tyre_conditions[1]+tyre_conditions[2]+tyre_conditions[3])*.25
	set(value):
		tyre_conditions.fill(clampf(value,0.0,1.0))
var tyre_wear_rate := 1.0
const TYRE_WARMUP_LAPS := 4
const COLD_TYRE_GRIP := 0.925
const TYRE_OUTLAP_HEAT := 0.125 # Half of one full lap's temperature gain.
const COLD_TYRE_PACE_PENALTY_S := 2.0
var tyre_warmup_laps := 0
var tyre_outlap_completed := false
var tyre_set_id := 0

func tyre_temperature_fraction() -> float:
	return minf(1.0,float(tyre_warmup_laps)/TYRE_WARMUP_LAPS+(TYRE_OUTLAP_HEAT if tyre_outlap_completed else 0.0))

func tyre_temperature_grip_multiplier() -> float:
	return lerpf(COLD_TYRE_GRIP,1.0,tyre_temperature_fraction()) if tyre_wear_active() else 1.0

func complete_tyre_lap(starting_set_id: int, outlap := false) -> void:
	# Partial laps earn only the one-off outlap credit, never a full lap's heat.
	if not tyre_wear_active() or session.status != session.Status.RUNNING:
		return
	if starting_set_id != tyre_set_id or is_in_pit_lane or not engine_running:
		return
	if pit_stall_state in [StallState.STOPPED,StallState.SERVICING]:
		return
	if outlap:
		tyre_outlap_completed = true
	else:
		tyre_warmup_laps = mini(tyre_warmup_laps+1,TYRE_WARMUP_LAPS)

const TYRE_WEAR_CONFIG := "res://content/vehicles/open_wheel/physics/tyre_wear.cfg"

func configure_tyre_wear(seed_value: int, config_path: String = TYRE_WEAR_CONFIG) -> void:
	tyre_wear_rate = 1.0
	var config := ConfigFile.new()
	if config.load(config_path) != OK:
		push_warning("Cannot load tyre wear config: " + config_path + "; using baseline wear")
		return
	var enabled = config.get_value("variation", "enabled", null)
	var lower = config.get_value("variation", "min_multiplier", null)
	var upper = config.get_value("variation", "max_multiplier", null)
	if not enabled is bool or not (lower is float or lower is int) or not (upper is float or upper is int):
		push_warning("Invalid tyre wear settings; using baseline wear")
		return
	if not is_finite(float(lower)) or not is_finite(float(upper)) or lower <= 0.0 or upper < lower:
		push_warning("Tyre wear bounds must be finite, positive and ordered; using baseline wear")
		return
	if not enabled:
		return
	var tyre_rng := RandomNumberGenerator.new()
	tyre_rng.seed = seed_value ^ 0x71AE
	tyre_wear_rate = tyre_rng.randf_range(float(lower),float(upper))

func tyre_wear_active() -> bool:
	return session != null and session.session_type in [session.SessionType.PRACTICE, session.SessionType.RACE, session.SessionType.PRIVATE_TESTING]

func consume_tyre_distance(distance_m: float, wheel_distances: PackedFloat64Array = PackedFloat64Array()) -> void:
	if not tyre_wear_active() or session.status != session.Status.RUNNING:
		return
	if session.session_type == session.SessionType.RACE and session.race_control != null and session.race_control.active():
		return
	if not is_finite(distance_m) or distance_m < 0.0 or not engine_running or is_in_pit_lane:
		return
	if pit_stall_state in [StallState.STOPPED,StallState.SERVICING]:
		return
	if not wheel_distances.is_empty() and wheel_distances.size() != 4:
		return
	for i in range(4):
		var distance: float = wheel_distances[i] if wheel_distances.size() == 4 else distance_m
		if not is_finite(distance) or distance < 0.0:
			return
	for i in range(4):
		var distance: float = wheel_distances[i] if wheel_distances.size() == 4 else distance_m
		tyre_conditions[i] = clampf(tyre_conditions[i]-distance/tyre_life_m*tyre_wear_rate,0.0,1.0)

func tyre_grip_multiplier(wheel: int = -1) -> float:
	var condition: float = tyre_conditions[wheel] if wheel >= 0 and wheel < 4 else tyre_condition
	# Small early loss, then increasingly costly as the remaining rubber runs out.
	var wear: float = 1.0-clampf(condition,0.0,1.0)
	return (lerpf(1.0,WORN_TYRE_GRIP,wear*wear) if tyre_wear_active() else 1.0)*tyre_temperature_grip_multiplier()*(.65 if punctured else 1.0)

func tyre_pace_penalty_s(cold_penalty_scale: float = 1.0) -> float:
	if not tyre_wear_active():
		return 0.0
	var wear_penalty := (1.0-tyre_condition)*WORN_TYRE_PACE_PENALTY_S
	var cold_penalty := (1.0-tyre_temperature_fraction())*COLD_TYRE_PACE_PENALTY_S*cold_penalty_scale
	return wear_penalty+cold_penalty

func replace_tyres() -> void:
	tyre_condition = 1.0
	tyre_warmup_laps = 0
	tyre_outlap_completed = false
	tyre_set_id += 1
	punctured = false
	if not terminal_failure:
		limp_required = false
		incident_name = ""

func configure_fuel(values: Dictionary, capacity_override: float = 0.0) -> void:
	fuel_mix = FuelMix.NORMAL
	fuel_capacity_gal = values.fuel_capacity_gal
	fuel_density_kg_l = values.fuel_density_kg_l
	fuel_range_laps = values.fuel_range_laps
	fuel_reference_lap_m = values.fuel_reference_lap_m
	fuel_per_lap_gal = fuel_capacity_gal/fuel_range_laps
	if capacity_override > 0.0:
		fuel_capacity_gal = minf(fuel_capacity_gal,capacity_override)
	selected_fuel_gal = fuel_capacity_gal
	fuel_gal = fuel_capacity_gal
	fuel_changed.emit()

func adjust_fuel_mix(step: int) -> void:
	if session == null or cooling_down:
		return
	var selected := clampi(fuel_mix+step,FuelMix.NORMAL,FuelMix.EXTRA_LEAN)
	if selected != fuel_mix:
		fuel_mix = selected as FuelMix
		fuel_changed.emit()

func active_fuel_mix() -> FuelMix:
	if fuel_mix == FuelMix.NORMAL or is_in_pit_lane or is_in_pit_speed_zone or cooling_down:
		return FuelMix.NORMAL
	if session == null or session.status != session.Status.RUNNING:
		return FuelMix.NORMAL
	if fuel_burn_factor != 1.0 or (session.race_control != null and session.race_control.active()):
		return FuelMix.NORMAL
	return fuel_mix

func fuel_power_scale() -> float:
	return MIX_POWER[active_fuel_mix()]

# Both cockpit displays project green pace at the selected mix, even under yellow.
func green_fuel_per_lap_gal() -> float:
	return fuel_per_lap_gal * MIX_BURN[fuel_mix]

func green_laps_remaining() -> float:
	var burn := green_fuel_per_lap_gal()
	return fuel_gal / burn if burn > 0.0 else -1.0

func set_selected_fuel(delta_gal: float) -> void:
	if session != null and session.session_type == session.SessionType.QUALIFYING and session.qualifying_control != null:
		return
	if pit_stall_state != StallState.STOPPED:
		return
	selected_fuel_gal = clampf(selected_fuel_gal+delta_gal,minf(FUEL_STEP_GAL,fuel_capacity_gal),fuel_capacity_gal)
	fuel_gal = selected_fuel_gal
	fuel_changed.emit()

func consume_distance(distance_m: float, wheel_distances: PackedFloat64Array = PackedFloat64Array()) -> void:
	consume_tyre_distance(distance_m,wheel_distances)
	# A car can use its remaining race fuel to reach the flag and still get back to its stall.
	if cooling_down or not engine_running or distance_m <= 0.0 or fuel_gal <= 0.0:
		return
	var burn_per_m: float = fuel_per_lap_gal/fuel_reference_lap_m*fuel_burn_factor*MIX_BURN[active_fuel_mix()]
	var previous := fuel_gal
	fuel_gal = maxf(0.0,fuel_gal-distance_m*burn_per_m)
	if not is_equal_approx(previous,fuel_gal):
		fuel_changed.emit()

func fuel_mass_kg() -> float:
	return fuel_gal*US_GALLON_LITRES*fuel_density_kg_l

func fuel_litres() -> float:
	return fuel_gal*US_GALLON_LITRES

func has_fuel() -> bool:
	return fuel_gal > 0.00001

func configure_stall(vehicle: Node3D, session_node: Node, pose: Transform3D) -> void:
	car = vehicle
	session = session_node
	stall_pose = pose
	if session.session_type != session.SessionType.RACE or (car.human_controlled and session.is_pre_race()):
		park_in_stall()

func can_access_pit_setup() -> bool:
	return session != null and pit_stall_state == StallState.STOPPED and (session.session_type != session.SessionType.RACE or session.is_pre_race())

func finish_fuel_target_gal() -> float:
	if session == null or session.session_type != session.SessionType.RACE or session.status != session.Status.RUNNING or session.race_control == null:
		return INF
	return session.race_control.finish_fuel_target_gal(car)

func planned_race_fuel(requested_fuel: float = -1.0) -> float:
	var finish_target := finish_fuel_target_gal()
	if is_finite(finish_target):
		return finish_target
	return _requested_race_fuel(requested_fuel)

func _requested_race_fuel(requested_fuel: float) -> float:
	var target := requested_fuel if requested_fuel >= 0.0 else race_fuel_target_gal
	return fuel_capacity_gal if target < 0.0 else clampf(target,0.0,fuel_capacity_gal)

func adjust_race_fuel(delta_gal: float) -> void:
	if pit_stall_state == StallState.SERVICING or is_finite(finish_fuel_target_gal()):
		return
	race_fuel_target_gal = clampf(_requested_race_fuel(-1.0)+delta_gal,minf(1.0,fuel_capacity_gal),fuel_capacity_gal)
	fuel_changed.emit()

func service_seconds(target: float, full_tank_seconds: float = 11.5, tyres: bool = true) -> float:
	return maxf(TYRE_SERVICE_SECONDS if tyres else SERVICE_SETUP_SECONDS,_fuel_service_seconds(target,full_tank_seconds))

func _fuel_service_seconds(target: float, full_tank_seconds: float) -> float:
	# A 35-gallon delivery takes the specified full-tank time including setup. Tyres
	# run concurrently. These are gameplay timings, not historical measurements.
	var added := maxf(0.0,minf(target,fuel_capacity_gal)-fuel_gal)
	return SERVICE_SETUP_SECONDS+added/35.0*(full_tank_seconds-SERVICE_SETUP_SECONDS)

func start_race_service(requested_fuel: float = -1.0, tyres: bool = true) -> void:
	var control = session.race_control
	var splash_target: float = control.begin_emergency_splash(car) if control != null else -1.0
	if splash_target >= 0.0:
		start_refuelling(RACE_FULL_TANK_SECONDS,splash_target,false,true,true)
	else:
		start_refuelling(RACE_FULL_TANK_SECONDS,planned_race_fuel(requested_fuel),tyres,true)

func start_refuelling(full_tank_seconds: float = -1.0, target_fuel: float = -1.0, tyres: bool = true, race_stop := false, fuel_only := false) -> void:
	var sampled := full_tank_seconds if full_tank_seconds >= REFUEL_MIN_SECONDS and full_tank_seconds <= REFUEL_MAX_SECONDS else refuel_rng.randf_range(REFUEL_MIN_SECONDS,REFUEL_MAX_SECONDS)
	service_target_fuel = clampf(fuel_capacity_gal if target_fuel < 0.0 else target_fuel,fuel_gal,fuel_capacity_gal)
	service_fuel_only = fuel_only
	service_change_tyres = not fuel_only and (tyres or punctured)
	service_initial_fuel = fuel_gal
	service_fuel_seconds = _fuel_service_seconds(service_target_fuel,sampled)
	service_fault = PitFault.NONE
	service_fault_seconds = 0.0
	service_work_complete = false
	pit_service_call = ""
	var tyre_seconds := TYRE_SERVICE_SECONDS if service_change_tyres else SERVICE_SETUP_SECONDS
	service_duration_seconds = maxf(tyre_seconds,service_fuel_seconds)
	# Roll once after concurrent work so every recorded delay costs its full value.
	if race_stop:
		service_duration_seconds += _roll_pit_delay()
	service_remaining = service_duration_seconds
	pit_stall_state = StallState.SERVICING
	pit_service_started.emit()

func _roll_pit_delay() -> float:
	# One in ten stops has an incident. The other nine split 15/45/30/10.
	var roll := pit_fault_rng.randi_range(1,1000)
	if roll > 100:
		if roll <= 235:
			return pit_fault_rng.randf_range(0.0,0.25)
		if roll <= 640:
			return pit_fault_rng.randf_range(0.25,0.75)
		if roll <= 910:
			return pit_fault_rng.randf_range(0.75,1.25)
		return pit_fault_rng.randf_range(1.25,2.0)

	# Hundredths keep even the smallest incident above 2 s in the race report.
	var hundredths: int
	if roll <= 60:
		hundredths = pit_fault_rng.randi_range(201,400)
	elif roll <= 85:
		hundredths = pit_fault_rng.randi_range(401,700)
	elif roll <= 95:
		hundredths = pit_fault_rng.randi_range(701,1200)
	elif roll <= 99:
		hundredths = pit_fault_rng.randi_range(1201,2000)
	else:
		hundredths = pit_fault_rng.randi_range(2001,4000)

	var faults: Array[PitFault] = []
	if service_change_tyres:
		faults.append(PitFault.TYRES)
	if service_target_fuel > service_initial_fuel:
		faults.append(PitFault.FUEL_CONNECT)
		faults.append(PitFault.FUEL_DISCONNECT)
	if hundredths > 700 or faults.is_empty():
		faults.append(PitFault.RESTART)
	service_fault = faults[pit_fault_rng.randi_range(0,faults.size()-1)]
	service_fault_seconds = hundredths / 100.0
	return service_fault_seconds

# Each row covers one severity band in ascending order. Keep the wording
# consistent with the work taking place when the cockpit call is made.
const PIT_FAULT_DETAILS := {
	PitFault.TYRES: [
		["Stubborn %s wheel nut", "%s tyre slow to come off", "%s wheel needed realigning"],
		["Dropped %s wheel nut", "%s tyre stuck on the hub", "Air gun slipped on the %s wheel nut"],
		["Air gun replaced at the %s wheel", "Damaged %s wheel nut replaced"],
		["Cross-threaded %s wheel nut", "Crew freed a seized %s wheel nut"],
		["Damaged %s wheel stud replaced", "Crew cut away a jammed %s wheel nut"],
	],
	PitFault.FUEL_CONNECT: [
		["Fuel probe needed realigning", "Fuel probe missed the inlet", "Fuel hose snagged on approach"],
		["Fuel probe failed to seal on first attempt", "Crew untangled the fuel hose"],
		["Fuel probe took several attempts to seat", "Crew cleared a blocked fuel inlet"],
		["Crew freed a jammed fuel inlet valve", "Fuel probe seal needed refitting"],
		["Faulty fuel probe replaced", "Crew switched to a spare refuelling rig"],
	],
	PitFault.FUEL_DISCONNECT: [
		["Fuel probe slow to release", "Fuel hose caught during withdrawal", "Fuel coupling briefly stuck"],
		["Fuel probe needed a second pull", "Crew repositioned the hose to free the probe"],
		["Crew worked a sticking fuel latch free", "Fuel probe took several pulls to release"],
		["Crew manually released the fuel coupling", "Jammed probe required a second crew member"],
		["Broken probe latch required tools to release", "Crew freed a seized fuel coupling"],
	],
	PitFault.RESTART: [
		["Engine hesitated on restart", "Starter slow to engage"],
		["Engine caught on the second attempt", "Brief stall on restart"],
		["Engine stalled and needed another start", "Starter failed to engage twice"],
		["Engine stalled repeatedly", "Crew refitted the external starter"],
		["Crew switched to a spare starter", "Prolonged restart after repeated stalls"],
	],
}

func pit_fault_description() -> String:
	if service_fault == PitFault.NONE or service_fault_seconds <= 2.0:
		return ""
	var band := 0
	for limit in [4.0,7.0,12.0,20.0]:
		if service_fault_seconds > limit:
			band += 1
	var options: Array = PIT_FAULT_DETAILS[service_fault][band]
	# Read the post-roll state without consuming any future pit rolls.
	var key := hash(pit_fault_rng.state)
	var detail: String = options[key % options.size()]
	if service_fault == PitFault.TYRES:
		var corner: String = ["Left-front","Right-front","Left-rear","Right-rear"][(key >> 8) % 4]
		return detail % (corner if detail.begins_with("%s") else corner.to_lower())
	return detail

func update_pit_service(elapsed_seconds: float, duration_seconds: float) -> bool:
	service_remaining = maxf(0.0,duration_seconds-elapsed_seconds)
	var fuel_start := service_fault_seconds if service_fault == PitFault.FUEL_CONNECT else 0.0
	var fuel_seconds := duration_seconds if service_fault == PitFault.NONE else service_fuel_seconds
	var progress := clampf((elapsed_seconds-fuel_start)/fuel_seconds,0.0,1.0)
	fuel_gal = lerpf(service_initial_fuel,service_target_fuel,progress)
	fuel_changed.emit()
	var work_end := duration_seconds-service_fault_seconds if service_fault == PitFault.RESTART else duration_seconds
	pit_service_call = ""
	match service_fault:
		PitFault.TYRES:
			if elapsed_seconds >= TYRE_SERVICE_SECONDS and service_remaining > 0.0:
				pit_service_call = "TYRES, STAND BY"
		PitFault.FUEL_CONNECT:
			if elapsed_seconds < service_fault_seconds:
				pit_service_call = "FUEL PROBE, STAND BY"
		PitFault.FUEL_DISCONNECT:
			if elapsed_seconds >= service_fuel_seconds and service_remaining > 0.0:
				pit_service_call = "FUEL PROBE, STAND BY"
		PitFault.RESTART:
			if elapsed_seconds >= work_end and service_remaining > 0.0:
				pit_service_call = "ENGINE STALLED, RESTARTING"
	if session.status != session.Status.RUNNING:
		return false
	if elapsed_seconds >= work_end and not service_work_complete:
		service_work_complete = true
		if service_change_tyres:
			replace_tyres()
		if not service_fuel_only and car.has_method("repair_front_wing"):
			car.repair_front_wing()
		selected_fuel_gal = service_target_fuel
	return service_remaining == 0.0

func inside_stall() -> bool:
	var offset := stall_pose.affine_inverse()*car.global_position
	return absf(offset.x) <= 1.2 and absf(offset.z) <= 2.0 and absf(offset.y) <= .6

func is_pit_lane_traffic() -> bool:
	# A player can wait in the stall after service before applying throttle.
	return is_in_pit_lane and pit_stall_state in [StallState.NONE,StallState.RELEASING] and (absf(car.speed_mps) > .1 or not inside_stall())

func _physics_process(delta: float) -> void:
	if car == null or session == null:
		return
	if not car.human_controlled:
		delta = ai_clock.advance(delta)
		if delta <= 0.0: return
	if car.get_meta("retired",false):
		return
	if car.human_controlled and pit_stall_state == StallState.SERVICING:
		var remaining := maxf(0.0,service_remaining-delta)
		if update_pit_service(service_duration_seconds-remaining,service_duration_seconds):
			pit_stall_state = StallState.STOPPED
			request_departure()
		return
	if pit_stall_state == StallState.RELEASING:
		if not inside_stall():
			pit_stall_state = StallState.NONE
			pit_stall_changed.emit()
		elif car.human_controlled and session.is_cooldown() and absf(speed_mps) < 1.0 / 3.6:
			park_after_race()
		return
	# AI arrival is confirmed by its route driver; player arrival uses geometry.
	if not car.human_controlled or pit_stall_state != StallState.NONE or (session.status != session.Status.RUNNING and not session.is_cooldown()):
		return
	var aligned := car.global_basis.z.normalized().dot(stall_pose.basis.z.normalized()) >= cos(deg_to_rad(15))
	if inside_stall() and aligned and absf(car.speed_mps) < 1.0/3.6:
		if session.race_control != null and not session.race_control.may_service(car):
			stopped_seconds = 0.0
			return
		stopped_seconds += delta
		if stopped_seconds >= .35:
			if session.is_cooldown():
				park_after_race()
			elif session.session_type == session.SessionType.RACE:
				car.reset_dynamics()
				set_engine_running(false)
				if terminal_failure:
					pit_stall_state = StallState.STOPPED
					car.set_meta("retired",true)
					car.set_meta("withdrawing",false)
					car.get_parent().lap_timing.retire(car,incident_name)
					pit_stall_changed.emit()
					return
				start_race_service(-1.0,race_change_tyres)
				stopped_seconds = 0.0
				pit_stall_changed.emit()
			else:
				park_in_stall()
	else:
		stopped_seconds = 0.0

func park_after_race() -> void:
	cooling_down = true
	car.reset_dynamics()
	speed_mps = 0.0
	pit_stall_state = StallState.STOPPED
	stopped_seconds = 0.0
	service_remaining = 0.0
	pit_service_call = ""
	set_engine_running(false)
	pit_stall_changed.emit()

func park_in_stall() -> void:
	if session == null or (session.session_type == session.SessionType.RACE and not session.is_pre_race()):
		return
	car.reset_dynamics()
	if car.human_controlled:
		car.repair_front_wing()
	speed_mps = 0.0
	pit_stall_state = StallState.STOPPED
	stopped_seconds = 0.0
	set_engine_running(false)
	# Restore the setup load on each practice/qualifying arrival.
	set_selected_fuel(0.0)
	replace_tyres()
	pit_stall_changed.emit()

func leave_stall_for_grid() -> void:
	pit_stall_state = StallState.NONE
	set_engine_running(true)
	pit_stall_changed.emit()

func set_engine_running(value: bool) -> void:
	if value and terminal_failure:
		return
	engine_running = value
	if "sim" in car:
		car.sim.set_engine_running(value)

func request_departure() -> bool:
	if session.session_type == session.SessionType.QUALIFYING and session.qualifying_control != null and not car.get_meta("qualifying_released", false):
		return false
	if terminal_failure or car.get_meta("retired",false):
		return false
	if pit_stall_state != StallState.STOPPED or session.status != session.Status.RUNNING:
		return false
	pit_stall_state = StallState.RELEASING
	set_engine_running(true)
	pit_stall_changed.emit()
	return true

func set_in_pit_lane(value: bool) -> void:
	if value == is_in_pit_lane:
		return
	is_in_pit_lane = value
	pit_lane_changed.emit(value)
