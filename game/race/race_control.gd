extends Node
signal green_flag
signal yellow_out
signal yellow_out_debris
signal pits_opened
signal one_to_green
signal restart_cancelled
signal incident_reported(kind: String, details: String, car: Node3D, other: Node3D)
signal pit_entered(car: Node3D)
var update_clock = preload("res://game/ai/update_clock.gd").new()
## Full-course yellow rules. Timing continues throughout; queue order is physical,
## independent of scored laps. Wave-around laps are earned through normal timing.
enum Phase { GREEN, CLOSED, OPEN, ONE_TO_GREEN, RESTART, WAVE_AROUND }
enum CautionCause { OTHER, DEBRIS }
enum EmergencyStop { ENTERED, REJOINING, REJOINED }
const FUEL_FACTOR := 0.45
const EMERGENCY_FUEL_LAPS := 2.0
const QUEUE_GAP := 25.0
const OPENING_GAP_M := 100.0
const OPENING_FRACTION := 0.75
const MIN_CLOSED_SECONDS := 15.0
const RADIO_NOTICE_SECONDS := 5.0
const PIT_APPROACH_M := 400.0
const MIN_PIT_APPROACH_M := 150.0
const CATCHUP_KPH := 130.0
const CATCHUP_LANE_LOOKAHEAD_M := 100.0
const WAVE_CATCHUP_KPH := 180.0
const YELLOW_LIFT_SECONDS := 0.9
const YELLOW_SLOWDOWN_MPS2 := 4.0
const YELLOW_TRAFFIC_BRAKING_MPS2 := 12.0
const SCRIPTED_INCIDENT_GAP_LAPS := 7.0
const REPORTABLE_CONTACT_MPS := 3.0
const CONTACT_QUIET_SECONDS := 3.0
var scripted_incident_until := -INF
var phase := Phase.GREEN
var main: Node
var queue: Array[Node3D] = []
var progress: Dictionary = {}
var last_position: Dictionary = {}
var committed: Dictionary = {}
var emergency_fuel_stops: Dictionary = {}
var caution_emergency_services: Dictionary[Node3D, String] = {}
var circuit := Curve3D.new()
var length := 0.0
var elapsed := 0.0
var caution_started := 0.0
var reopened_after_wave := false
var pull_away_at := 0.0
var restart_cancelled_at := -INF
var yellow_entries: Dictionary = {}
var timing_entries: Dictionary = {}
var performance_progress_tick := -1
var performance_distance_fraction := 0.0
var phase_distance := 0.0
var reason := ""
var caution_count := 0
var previous_green_side := false
var restart_launch
var merging: Dictionary = {}
var caution_pit_decisions: Dictionary = {}
var caution_topup_decisions: Dictionary = {}
var caution_strategy_leader: Node3D
var wave_pending: Dictionary = {}
var wave_processed := false
var caution_service_targets: Dictionary = {}
var blend_point := Vector3.ZERO
var blend_heading := Vector3.FORWARD
var blend_at := 0.0
var blend_previous: Dictionary = {}
var blend_samples: Dictionary = {}
var pit_pending: Dictionary = {}
var event_states: Dictionary = {}
var incident_log: Array[Dictionary] = []
var last_contact_times: Dictionary = {}
var event_file: FileAccess
var event_path := ""
var logged_phase := -1
var checkered_under_yellow := false

func configure(scene: Node) -> void:
	main = scene
	process_physics_priority = -10
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(main.track_session_file.get_base_dir()+"/ai/reference_paths.json"))
	for p in data.reference_path:
		circuit.add_point(Vector3(p[0],p[1],p[2]))
	length = circuit.get_baked_length()
	main.session.finished.connect(_finish)
	main.session.checkered_flag.connect(_finish)
	# A shared timing plane on the exit apron, upstream of the physical merge.
	var pit: PackedVector3Array = main.track_data.pit_path
	blend_heading = (pit[-1]-pit[-2]).normalized()
	blend_point = pit[-1]-blend_heading*60.0
	blend_at = circuit.get_closest_offset(blend_point)
	if main.session.session_type == main.session.SessionType.RACE:
		for entry in main.lap_timing.entries:
			var car: Node3D = entry.car
			timing_entries[car] = entry
			car.wall_impact.connect(_record_wall_impact.bind(car))
			car.car_collision.connect(_record_car_collision.bind(car))
		var directory: String = get_tree().root.get_meta("race_event_directory","user://race_events")
		if DirAccess.make_dir_recursive_absolute(directory) == OK:
			event_path = directory+"/race_"+Time.get_datetime_string_from_system().replace(":","-")+"_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_msec())+".jsonl"
			event_file = FileAccess.open(event_path,FileAccess.WRITE)
			log_event("session",null,{"seed":main.active_seed,"track":main.track_session_file,"laps":main.session.race_laps,"blend_point":[blend_point.x,blend_point.y,blend_point.z]})
		main.lap_timing.lap_completed.connect(func(entry: Dictionary, seconds: float): log_event("lap",entry.car,{"lap":entry.laps,"seconds":seconds}))

func active() -> bool:
	return phase != Phase.GREEN and main.session.status == main.session.Status.RUNNING

func position_of(car: Node3D) -> float:
	return circuit.get_closest_offset(main.get_node("MileOval").to_local(car.global_position))

func call_caution(why: String = "Race control", cause: CautionCause = CautionCause.OTHER) -> bool:
	if main.session.session_type != main.session.SessionType.RACE or main.session.status != main.session.Status.RUNNING:
		return false
	if active():
		# An additional incident cancels an announced restart.
		if phase in [Phase.ONE_TO_GREEN,Phase.RESTART]:
			restart_launch = null
			phase = Phase.OPEN
			reopened_after_wave = false
			restart_cancelled_at = main.lap_timing.clock
			reason = why
			elapsed = 0.0
			main.pace_car.deploy_caution(queue[0] if not queue.is_empty() else null,circuit)
			phase_distance = main.pace_car.caution_distance
			record_incident("Restart cancelled", why)
			restart_cancelled.emit()
		return false
	restart_launch = null
	queue.clear()
	yellow_entries.clear()
	progress.clear()
	last_position.clear()
	committed.clear()
	emergency_fuel_stops.clear()
	caution_emergency_services.clear()
	merging.clear()
	caution_pit_decisions.clear()
	caution_topup_decisions.clear()
	caution_strategy_leader = null
	wave_pending.clear()
	wave_processed = false
	caution_service_targets.clear()
	for entry in main.lap_timing.track_order():
		if entry.get("retired",false) or entry.car.get_meta("withdrawing",false):
			continue
		var car: Node3D = entry.car
		if _in_pits(car):
			committed[car] = true
			pit_pending[car] = true
		else:
			queue.append(car)
	var leader: Node3D = queue[0] if not queue.is_empty() else null
	var lead_position := position_of(leader) if leader != null else 0.0
	var initial_order := queue.duplicate()
	queue.sort_custom(func(a: Node3D,b: Node3D) -> bool:
		var a_gap := fposmod(lead_position-position_of(a),length)
		var b_gap := fposmod(lead_position-position_of(b),length)
		return initial_order.find(a) < initial_order.find(b) if is_equal_approx(a_gap,b_gap) else a_gap < b_gap)
	for car in queue:
		last_position[car] = position_of(car)
		progress[car] = lead_position-fposmod(lead_position-position_of(car),length)
		var model = car.get("sim")
		yellow_entries[car] = {"speed_mps": maxf(0.0,car.speed_mps), "throttle": model.throttle if model != null else 0.0}
	phase = Phase.CLOSED
	caution_started = main.lap_timing.clock
	restart_cancelled_at = -INF
	reopened_after_wave = false
	reason = why
	elapsed = 0.0
	caution_count += 1
	main.pace_car.deploy_caution(leader,circuit)
	_sync_drivers(0.0)
	log_event("caution",null,{"reason":reason,"order":_queue_names()})
	record_incident("Full-course yellow", why)
	if cause == CautionCause.DEBRIS:
		yellow_out_debris.emit()
	else:
		yellow_out.emit()
	return true

func _in_pits(car: Node3D) -> bool:
	if merging.has(car):
		return false
	if pit_pending.has(car):
		return true
	return _pit_lane_traffic(car)

func _pit_lane_traffic(car: Node3D) -> bool:
	var driver = car.get_node_or_null("Driver")
	if driver != null:
		# The authored exit apron overlaps the racing surface at Phoenix.
		# A racing AI crossing that zone has not committed to a pit cycle.
		return driver.mode in [driver.Mode.PIT_ENTRY,driver.Mode.PIT_EXIT,driver.Mode.WAITING]
	return car.player_state.is_in_pit_lane

func pits_open() -> bool:
	return not active() or phase not in [Phase.CLOSED,Phase.WAVE_AROUND]

func may_service(car: Node3D) -> bool:
	if pits_open() or _is_emergency_fuel_stop(car):
		return true
	return car.player_state.punctured or (phase != Phase.WAVE_AROUND and committed.has(car))

func _needs_emergency_fuel(car: Node3D) -> bool:
	return car.player_state.fuel_gal <= car.player_state.fuel_per_lap_gal

func _is_emergency_fuel_stop(car: Node3D) -> bool:
	return emergency_fuel_stops.get(car) == EmergencyStop.ENTERED or (not pits_open() and (phase == Phase.WAVE_AROUND or not committed.has(car)) and _needs_emergency_fuel(car))

func begin_emergency_splash(car: Node3D) -> float:
	# Closed entry still assigns the rear slot. Service is determined at the box.
	if pits_open() or not _is_emergency_fuel_stop(car):
		return -1.0
	emergency_fuel_stops[car] = EmergencyStop.ENTERED
	var state = car.player_state
	var lap_length: float = main.track_data.circuit_length_m
	var target: float = minf(state.fuel_capacity_gal,EMERGENCY_FUEL_LAPS*lap_length*state.fuel_per_lap_gal/state.fuel_reference_lap_m)
	log_event("emergency_splash",car,{"target_gal":target})
	record_incident("Emergency pit stop", "Fuel service while pits were closed", car)
	return target

func _record_pit_entry(car: Node3D) -> void:
	committed.erase(car)
	emergency_fuel_stops.erase(car)
	if not pits_open() and _needs_emergency_fuel(car):
		emergency_fuel_stops[car] = EmergencyStop.ENTERED

func commit_pit(car: Node3D) -> void:
	if restart_launch != null: restart_launch.remove_car(car)
	_record_pit_entry(car)
	committed[car] = true
	caution_pit_decisions[car] = false
	caution_topup_decisions.erase(car)
	queue.erase(car)
	yellow_entries.erase(car)
	merging.erase(car)
	pit_pending[car] = true
	log_event("pit_commit",car)

func should_pit(driver) -> bool:
	var state = driver.car.player_state
	if not state.punctured and _can_finish_this_lap(driver):
		return false
	if not pits_open():
		return _needs_emergency_fuel(driver.car)
	var trigger: float = driver.race_plan.pit_trigger(driver,state.active_fuel_mix())
	if state.punctured or state.fuel_gal <= trigger:
		return true
	if not active():
		return driver.race_plan.should_pit_for_traffic(driver,self)
	if caution_topup_decisions.get(driver.car,false) and _caution_leader_pitting():
		return false
	return caution_pit_decisions.get(driver.car,false)

func _can_finish_this_lap(driver) -> bool:
	var entry: Dictionary = timing_entries.get(driver.car,{})
	if not entry.get("armed",false) or entry.has("recross_start") or entry.has("checkered_time"):
		return false
	var last_lap: int = main.session.race_laps-1
	var leader: Node3D
	if entry.laps < last_lap:
		# A lapped car crossing before the leader still owes another lap.
		if _race_progress() < last_lap:
			return false
		leader = _scored_leader()
		if leader == null or _in_pits(leader) or leader.speed_mps <= 0.0:
			return false
	# The route seam and the timing line can be hundreds of metres apart.
	var point: Array = main.lap_timing.gates[0].point
	var finish: int = driver._pit_connector_join(Vector3(point[0],point[1],point[2]))
	var line: float = driver.race_distances[finish]
	var remaining := fposmod(line-driver.race_distances[driver.index],driver.race_length_m)
	if leader != null:
		var at: int = driver._pit_connector_join(driver.car.track.to_local(leader.global_position))
		var leader_remaining := fposmod(line-driver.race_distances[at],driver.race_length_m)
		if leader_remaining >= remaining or leader_remaining/leader.speed_mps >= remaining/maxf(1.0,driver.car.speed_mps):
			return false
	# Allow for sampled positions and a wider line through the final bend.
	var state = driver.car.player_state
	var required: float = (remaining+maxf(10.0,remaining*.03))*state.fuel_per_lap_gal/state.fuel_reference_lap_m
	required *= state.MIX_BURN[state.active_fuel_mix()]
	return state.fuel_gal >= required

func _caution_leader_pitting() -> bool:
	if not is_instance_valid(caution_strategy_leader):
		return true
	var leader := caution_strategy_leader
	if committed.has(leader) or _in_pits(leader):
		return true
	var driver = leader.get_node_or_null("Driver")
	if driver == null:
		return false # Player pit entry is observed before following cars decide.
	return leader.player_state.fuel_gal <= driver.pit_fuel_trigger_gal or caution_pit_decisions.get(leader,false)

static func caution_pit_chance(fuel: float, capacity: float, burn_per_lap: float, remaining: float, position: int = 0, field_size: int = 0, leader_stays_out: bool = true) -> float:
	var needed := (maxf(0.0,remaining)+1.0)*burn_per_lap
	if fuel >= needed:
		return 0.0
	if capacity >= needed:
		return 1.0
	var fraction := fuel/capacity
	if fraction >= .7:
		if leader_stays_out and field_size >= 18 and position > 0 and position <= field_size:
			if position > field_size-5:
				return .66
			if position > field_size-10:
				return .40
		return 0.0
	if fraction >= .6:
		return .15
	if fraction >= .4:
		if position < 1 or position > field_size:
			return .30
		# Keep one green lap in reserve on each stint. A stop now discards
		# the remaining range, so count the first full tank as a stop too.
		var usable_tank := capacity-burn_per_lap
		var race_fuel := remaining*burn_per_lap
		var pit_now := ceili(race_fuel/usable_tank)
		var stay_out := ceili((needed-fuel)/usable_tank)
		var extra_stop := pit_now > stay_out
		if position <= roundi(field_size/3.0):
			return .10 if extra_stop else .65
		if position > field_size-roundi(field_size/3.0):
			return .50 if extra_stop else .95
		return .25 if extra_stop else .85
	if fraction >= .3:
		return .50
	return 1.0

func _plan_caution_pits() -> void:
	# Snapshot at opening, not at each car's arrival at pit entry. Use the
	# leader's race distance so lapped cars do not budget extra racing laps.
	var remaining := maxf(0.0,main.session.race_laps-_race_progress())
	# Rank the active field once at pit opening, including the player.
	var positions: Dictionary = {}
	caution_topup_decisions.clear()
	caution_strategy_leader = null
	for entry in main.lap_timing.standings():
		if entry.get("retired",false) or entry.car.get_meta("retired",false) or entry.car.get_meta("withdrawing",false):
			continue
		if positions.is_empty():
			caution_strategy_leader = entry.car
		positions[entry.car] = positions.size()+1
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		if committed.has(car) or driver.race_plan.retired or driver.race_plan.returning:
			caution_pit_decisions[car] = false
			continue
		var state = car.player_state
		var chance := caution_pit_chance(state.fuel_gal,state.fuel_capacity_gal,state.fuel_per_lap_gal,remaining,int(positions.get(car,0)),positions.size(),false)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(driver.ratings.get("variation_seed",0)) ^ (caution_count*104729) ^ 0xCA0710
		caution_pit_decisions[car] = chance >= 1.0 or rng.randf() < chance
	# Resolve ordinary stops first so the leader's choice never depends on AI order.
	if _caution_leader_pitting():
		_plan_wave_strategy(remaining)
		return
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		if committed.has(car) or driver.race_plan.retired or driver.race_plan.returning:
			continue
		var state = car.player_state
		var base_chance := caution_pit_chance(state.fuel_gal,state.fuel_capacity_gal,state.fuel_per_lap_gal,remaining,int(positions.get(car,0)),positions.size(),false)
		var topup_chance := caution_pit_chance(state.fuel_gal,state.fuel_capacity_gal,state.fuel_per_lap_gal,remaining,int(positions.get(car,0)),positions.size(),true)
		if topup_chance <= base_chance:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = int(driver.ratings.get("variation_seed",0)) ^ (caution_count*104729) ^ 0xCA0710
		var topup := rng.randf() < topup_chance
		caution_pit_decisions[car] = topup
		caution_topup_decisions[car] = topup
	_plan_wave_strategy(remaining)

func _estimated_pit_exit(driver, target: float, tyres: bool) -> float:
	var entry_at := circuit.get_closest_offset(driver.race[driver.pit_entry_index])
	var approach: float = fposmod(entry_at-position_of(driver.car),length)/(main.track_data.pace_speed_kph/3.6)
	var path := Curve3D.new()
	for point in main.track_data.pit_path:
		path.add_point(point)
	var stall: Vector3 = driver.car.track.to_local(driver.pit_box_pose.origin)
	var connector := stall.distance_to(path.get_closest_point(stall))
	var lane_seconds: float = path.get_baked_length()/(main.track_data.speed_limit_kph/3.6)+connector*2.0/5.0+4.0
	return approach+lane_seconds+driver.car.player_state.service_seconds(target,11.5,tyres)

func _plan_wave_strategy(remaining: float) -> void:
	caution_service_targets.clear()
	if not _caution_leader_pitting() or not is_instance_valid(caution_strategy_leader):
		return
	var leader_driver = caution_strategy_leader.get_node_or_null("Driver")
	# A human's future stop duration is unknown. Do not grant AI foresight.
	if leader_driver == null:
		return
	var leader_exit := _estimated_pit_exit(leader_driver,caution_strategy_leader.player_state.planned_race_fuel(),true)
	var leader_laps := 0
	for entry in main.lap_timing.entries:
		if entry.car == caution_strategy_leader:
			leader_laps = entry.laps
	for entry in main.lap_timing.entries:
		var car: Node3D = entry.car
		if car == main.player or entry.laps >= leader_laps or entry.get("retired",false) or car.get_meta("withdrawing",false) or committed.has(car):
			continue
		var driver = car.get_node("Driver")
		var state = car.player_state
		if driver.race_plan.returning or not caution_pit_decisions.get(car,false) or state.punctured or state.tyre_condition < .45:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = int(driver.ratings.get("variation_seed",0)) ^ (caution_count*104729) ^ 0x5F111
		var target := minf(state.fuel_capacity_gal,maxf(state.fuel_gal+state.fuel_per_lap_gal,(minf(remaining,8.0)+2.0)*state.fuel_per_lap_gal))
		var short_exit := _estimated_pit_exit(driver,state.planned_race_fuel(target),false)
		var full_exit := _estimated_pit_exit(driver,state.planned_race_fuel(),true)
		if short_exit+1.0 < leader_exit and full_exit-short_exit > 1.5 and rng.randf() < .5:
			caution_service_targets[car] = {"fuel":target,"tyres":false}
			log_event("short_fill_plan",car,{"target_gal":target,"estimated_margin_s":leader_exit-short_exit})
		elif state.fuel_gal >= maxf(3.0*state.fuel_per_lap_gal,driver.pit_fuel_trigger_gal+state.fuel_per_lap_gal) and rng.randf() < .35:
			# Delay a non-emergency stop to try for the same physical wave-by.
			caution_pit_decisions[car] = false
			log_event("wave_stay_out_plan",car)

func _physics_process(delta: float) -> void:
	if main.session.session_type != main.session.SessionType.RACE: return
	delta = update_clock.advance(delta)
	if delta <= 0.0: return
	if phase == Phase.GREEN and restart_launch != null:
		# The caution queue has cleared, but the restart still tracks driver reactions.
		# Drop departures from the back so they cannot be promoted while pruning.
		for i in range(restart_launch.cars.size()-1,-1,-1):
			var car: Node3D = restart_launch.cars[i]
			if car.get_meta("retired",false) or car.get_meta("withdrawing",false) or _pit_lane_traffic(car):
				restart_launch.remove_car(car)
		restart_launch.step(delta)
		if restart_launch.complete: restart_launch = null
	_observe_race()
	_update_caution(delta)
	if int(phase) != logged_phase:
		logged_phase = int(phase)
		log_event("phase",null,{"phase":int(phase),"reason":reason,"order":_queue_names()})

func _update_caution(delta: float) -> void:
	if not active():
		return
	elapsed += delta
	for entry in main.lap_timing.entries:
		var car: Node3D = entry.car
		car.player_state.fuel_burn_factor = FUEL_FACTOR
		if entry.get("retired",false) or car.get_meta("withdrawing",false) or _in_pits(car):
			queue.erase(car)
			yellow_entries.erase(car)
			wave_pending.erase(car)
			merging.erase(car)
			continue
		var at := position_of(car)
		if not car in queue:
			_append_to_queue(car)
		else:
			progress[car] += wrapf(at-float(last_position[car]),-length*.5,length*.5)
			last_position[car] = at
	if phase == Phase.RESTART and restart_launch != null:
		restart_launch.sync_restart_order(queue.filter(func(car): return not _pit_lane_traffic(car)))
	if queue.is_empty():
		return
	_update_wave_arrivals()
	_update_emergency_rejoins()
	main.pace_car.leader = queue[0]
	_sync_drivers(delta)
	match phase:
		Phase.CLOSED:
			if elapsed >= MIN_CLOSED_SECONDS and _opening_ready() and _pit_opening_safe():
				phase = Phase.OPEN
				elapsed = 0.0
				phase_distance = main.pace_car.caution_distance
				_plan_caution_pits()
				pits_opened.emit()
		Phase.OPEN:
			if _open_window_complete() and _gathered() and not _pit_cycles_active():
				if not wave_processed and _begin_wave_around():
					return
				phase = Phase.ONE_TO_GREEN
				phase_distance = main.pace_car.caution_distance
				pull_away_at = _next_pull_away()
				main.pace_car.model.flashing = false
				one_to_green.emit()
		Phase.WAVE_AROUND:
			if _gathered() and not _pit_cycles_active():
				phase = Phase.OPEN
				reopened_after_wave = true
				elapsed = 0.0
				phase_distance = main.pace_car.caution_distance
				log_event("wave_complete")
				pits_opened.emit()
		Phase.ONE_TO_GREEN:
			if main.pace_car.caution_distance >= pull_away_at and _gathered() and not _pit_cycles_active():
				phase = Phase.RESTART
				main.pace_car.return_from_caution()
				previous_green_side = _in_green_zone()
				if not main.track_data.launch_zone.is_empty():
					restart_launch = preload("res://game/race/rolling_start.gd").new()
					restart_launch.configure(main,queue,true,caution_count*104729)
					restart_launch.green_requested.connect(func(): _restart(false))
		Phase.RESTART:
			var gathered := _gathered()
			if restart_launch != null:
				restart_launch.step(delta,gathered and not _pit_lane_traffic(queue[0]))
				return
			var green_side := _in_green_zone()
			if green_side and not previous_green_side and main.pace_car.clear_of_track and gathered:
				_restart()
			previous_green_side = green_side

func _open_window_complete() -> bool:
	# The full pit opportunity was already given before the wave. Leave time
	# for the pits-open radio call before announcing one to green.
	if reopened_after_wave:
		return elapsed >= RADIO_NOTICE_SECONDS
	return main.pace_car.caution_distance-phase_distance >= length

func _next_pull_away() -> float:
	# Use the track's pull-away point where it precedes the pit approach.
	# Some launch zones put that marker on pit road itself.
	var pit_at := circuit.get_closest_offset(main.track_data.pit_path[0])
	var approach := PIT_APPROACH_M
	var zone: Dictionary = main.track_data.launch_zone
	if not zone.is_empty():
		var point: Array = zone.pace_pull_away_point
		var marker := circuit.get_closest_offset(Vector3(point[0],point[1],point[2]))
		var upstream := fposmod(pit_at-marker,length)
		if upstream < length*.5:
			approach = maxf(approach,upstream)
	var to_pits := fposmod(pit_at-main.pace_car.caution_at,length)
	var notice: float = main.track_data.pace_speed_kph/3.6*RADIO_NOTICE_SECONDS
	# Allow a late call only while there is still room to take the pit route.
	if to_pits < notice+MIN_PIT_APPROACH_M:
		to_pits += length
	return main.pace_car.caution_distance+maxf(notice,to_pits-approach)

func _scored_leader() -> Node3D:
	for entry in main.lap_timing.standings():
		if not entry.get("retired",false) and not entry.car.get_meta("withdrawing",false):
			return entry.car
	return null

## Only for two cars already close together on the road. Their scoring
## separation is then near zero or a whole lap, even across start/finish.
func is_lapping(pursuer: Node3D, ahead: Node3D) -> bool:
	return is_lap_traffic(pursuer,ahead) and _scored_leader() == pursuer

## Pit strategy also applies to the cars following the race leader.
func is_lap_traffic(pursuer: Node3D, ahead: Node3D) -> bool:
	var front: Dictionary = timing_entries.get(ahead,{})
	var rear: Dictionary = timing_entries.get(pursuer,{})
	if not front.get("armed",false) or not rear.get("armed",false) or front.get("retired",false) or rear.get("retired",false):
		return false
	var timing = main.lap_timing
	if timing._track_progress(rear)-timing._track_progress(front) <= timing.gates.size()*.5:
		return false
	return not _in_pits(pursuer)

func _pit_cycles_active() -> bool:
	return _ai_pitting() or _player_pitting()

func _player_pitting() -> bool:
	var player: Node3D = main.player
	# In spectator sessions the hidden player has no pit state or timing entry.
	if not timing_entries.has(player) or player.get_meta("retired",false) or player.get_meta("withdrawing",false):
		return false
	return player.player_state.pit_stall_state == player.player_state.StallState.SERVICING or (_in_pits(player) and _scored_leader() == player)

func _ai_pitting() -> bool:
	return _ai_pit_count() > 0

func _ai_pit_count() -> int:
	var count := 0
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		if not driver.race_plan.retired and not driver.race_plan.returning and driver.mode in [driver.Mode.PIT_ENTRY,driver.Mode.PIT_EXIT,driver.Mode.WAITING]:
			count += 1
	return count

func _begin_wave_around() -> bool:
	if wave_processed:
		return false
	var leader := _scored_leader()
	# Wait for the scored leader to rejoin at the blend line, including a player.
	if leader == null or _in_pits(leader) or _pit_cycles_active():
		return false
	var slot := queue.find(leader)
	if slot < 0:
		return false
	wave_processed = true
	# A penalty that sends the scored leader to the rear does not create a wave-around.
	if slot == 0 or emergency_fuel_stops.has(leader):
		return false
	var eligible := queue.slice(0,slot)
	for car in eligible:
		queue.erase(car)
		queue.append(car)
		# Only the queue coordinate moves back a lap. Scored laps are untouched:
		# cars must physically drive past the pace car to their new tail slot.
		progress[car] -= length
		wave_pending[car] = true
		merging.erase(car)
		log_event("wave_granted",car)
	phase = Phase.WAVE_AROUND
	main.pace_car.leader = leader
	log_event("wave_start",null,{"order":_queue_names()})
	return true

func _update_wave_arrivals() -> void:
	for car in wave_pending.keys():
		var slot := queue.find(car)
		if slot < 1:
			wave_pending.erase(car)
			continue
		# Following another wave car is not yet rejoining the original train.
		if wave_pending.has(queue[slot-1]):
			continue
		var gap: float = progress[queue[slot-1]]-progress[car]
		if gap >= 5.0 and gap <= QUEUE_GAP+20.0:
			wave_pending.erase(car)
			log_event("wave_rejoined",car)

func _update_emergency_rejoins() -> void:
	for car in emergency_fuel_stops:
		if emergency_fuel_stops[car] != EmergencyStop.REJOINING or _pit_lane_traffic(car):
			continue
		var slot := queue.find(car)
		if slot == 0:
			emergency_fuel_stops[car] = EmergencyStop.REJOINED
		elif slot > 0:
			var ahead := queue[slot-1]
			var gap: float = progress[ahead]-progress[car]
			if emergency_fuel_stops.get(ahead) != EmergencyStop.REJOINING and gap >= 5.0 and gap <= QUEUE_GAP+20.0:
				emergency_fuel_stops[car] = EmergencyStop.REJOINED

func _pit_opening_safe() -> bool:
	# Opening while the train straddles a decision window gives the rear cars
	# a stop one lap before the leaders. Keep every entry window outside the
	# entire queue, with notice ahead of the leader and clearance behind it.
	if queue.is_empty():
		return false
	var lead_at := position_of(queue[0])
	var span: float = progress[queue[0]]-progress[queue[-1]]
	var entry_at := circuit.get_closest_offset(main.track_data.pit_path[0])
	var ahead := fposmod(entry_at-lead_at,length)
	if ahead < 100.0 or ahead+span > length-25.0:
		return false
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		if not driver.race_pit_cycle:
			continue
		entry_at = circuit.get_closest_offset(driver.race[driver.pit_entry_index])
		var end_at := circuit.get_closest_offset(driver.race[posmod(driver.pit_entry_index+8,driver.race.size())])
		var window := fposmod(end_at-entry_at,length)
		ahead = fposmod(entry_at-lead_at,length)
		if ahead < 100.0 or ahead+span+window > length-25.0:
			return false
	return true

func _in_green_zone() -> bool:
	var p: Vector3 = main.get_node("MileOval").to_local(queue[0].global_position)
	return main.track_data.in_green_zone(p)

func _leader_in_position() -> bool:
	if queue.is_empty() or not wave_pending.is_empty():
		return false
	if phase != Phase.RESTART:
		var lead_gap := wrapf(position_of(main.pace_car)-position_of(queue[0]),-length*.5,length*.5)
		if not main.pace_car.caution_picked_up or lead_gap < 8.0 or lead_gap > 60.0:
			return false
	return true

func _formed_count(max_gap: float) -> int:
	# Count the continuous train behind the leader, not detached groups.
	# All cars, including the tail, must have slowed and be in order.
	var formed := queue.size()
	for i in range(queue.size()):
		if queue[i].speed_mps > CATCHUP_KPH/3.6+1.0:
			return 0
		if i > 0:
			var gap: float = progress[queue[i-1]]-progress[queue[i]]
			if gap < 5.0:
				return 0
			if gap > max_gap and i < formed:
				formed = i
	return formed

func _opening_group_size() -> int:
	return ceili(queue.size()*OPENING_FRACTION)

func _opening_ready() -> bool:
	return _leader_in_position() and _formed_count(OPENING_GAP_M) >= _opening_group_size()

func _gathered() -> bool:
	return _leader_in_position() and _formed_count(QUEUE_GAP+20.0) == queue.size()

func _queue_names() -> Array:
	var names: Array = []
	for car in queue: names.append(str(car.name))
	return names

func log_event(kind: String, car: Node3D = null, details: Dictionary = {}) -> void:
	if event_file == null: return
	var row := {"event":kind,"race_s":main.lap_timing.clock,"caution":caution_count}
	if car != null:
		row["car"] = str(car.name)
		var standings: Array = main.lap_timing.standings()
		for i in range(standings.size()):
			if standings[i].car == car:
				row["position"] = i+1
				row["lap"] = standings[i].laps
				break
	row.merge(details)
	event_file.store_line(JSON.stringify(row))
	event_file.flush()

func record_incident(kind: String, details: String, car: Node3D = null, other: Node3D = null) -> void:
	if not _recording_incidents():
		return
	var completed_laps := 0
	var driver_name := ""
	var other_name := ""
	for entry in main.lap_timing.entries:
		completed_laps = maxi(completed_laps, entry.laps)
		if entry.car == car:
			driver_name = entry.name
		elif entry.car == other:
			other_name = entry.name
	if not other_name.is_empty():
		driver_name += " / " + other_name
	incident_log.append({"time": main.lap_timing.clock, "lap": mini(completed_laps + 1, main.session.race_laps),
		"driver": driver_name, "kind": kind, "details": details})
	incident_reported.emit(kind, details, car, other)

func record_pit_service(car: Node3D) -> void:
	var state = car.player_state
	if active() and not pits_open():
		var service := ""
		if state.service_fuel_only:
			service = "Fuel"
		elif state.punctured and state.service_change_tyres:
			service = "Puncture"
		if not service.is_empty():
			var previous: String = caution_emergency_services.get(car, "")
			if not previous.contains(service):
				caution_emergency_services[car] = service if previous.is_empty() else previous + " / " + service
	record_pit_error(car)

func record_pit_error(car: Node3D) -> void:
	var state = car.player_state
	var detail: String = state.pit_fault_description()
	if detail.is_empty():
		return
	record_incident("Pit stop error", "%s (%.2f s added to stop)" % [detail, state.service_fault_seconds], car)

func _recording_incidents() -> bool:
	return main.session.session_type == main.session.SessionType.RACE and main.session.status == main.session.Status.RUNNING

func _record_wall_impact(impact: Dictionary, car: Node3D) -> void:
	var speed: float = impact.closing_speed_mps
	if _new_contact(car.get_instance_id(), speed):
		record_incident("Wall impact", "%.0f mph impact speed" % (speed / 0.44704), car)

func _record_car_collision(other: Node3D, speed: float, car: Node3D) -> void:
	var a := car.get_instance_id()
	var b := other.get_instance_id()
	if _new_contact("%d:%d" % [mini(a, b), maxi(a, b)], speed):
		record_incident("Car contact", "%.0f mph closing speed" % (speed / 0.44704), car, other)

func _new_contact(key: Variant, speed: float) -> bool:
	if speed < REPORTABLE_CONTACT_MPS or not _recording_incidents():
		return false
	var now: float = main.lap_timing.clock
	var quiet: bool = now - last_contact_times.get(key, -INF) >= CONTACT_QUIET_SECONDS
	last_contact_times[key] = now
	return quiet

func _observe_race() -> void:
	var crossings: Array = []
	blend_samples.clear()
	for entry in main.lap_timing.entries:
		var car: Node3D = entry.car
		var in_pit := _pit_lane_traffic(car)
		var state := [in_pit,int(car.player_state.pit_stall_state),entry.get("retired",false)]
		var previous: Array = event_states.get(car,[false,0,false])
		if in_pit and not previous[0]:
			# AI commitments and cars already in pit lane at yellow have a reservation.
			if not pit_pending.has(car):
				_record_pit_entry(car)
			pit_pending[car] = true
			merging.erase(car)
			log_event("pit_entry",car)
			if _recording_incidents():
				pit_entered.emit(car)
		if state[1] != previous[1]: log_event("service",car,{"state":state[1],"fuel_gal":car.player_state.fuel_gal})
		if state[2] and not previous[2]: log_event("retired",car,{"reason":entry.get("retirement_reason","")})
		if not in_pit and previous[0]: log_event("pit_exit",car)
		event_states[car] = state
		var point: Vector3 = main.get_node("MileOval").to_local(car.global_position)
		var old: Vector3 = blend_previous.get(car,point)
		var before := (old-blend_point).dot(blend_heading)
		var after := (point-blend_point).dot(blend_heading)
		if before < 0 and after >= 0 and old.distance_to(point) < 100.0 and not entry.get("retired",false):
			var fraction := before/(before-after)
			var crossing := old.lerp(point,fraction)
			if crossing.distance_to(blend_point) < 80.0:
				crossings.append({"car":car,"fraction":fraction})
		blend_samples[car] = [old,point]
		blend_previous[car] = point
	crossings.sort_custom(func(a,b): return a.fraction < b.fraction)
	for crossing in crossings:
		var car: Node3D = crossing.car
		log_event("blend_crossing",car,{"pit_return":pit_pending.has(car),"sample_fraction":crossing.fraction})
		if pit_pending.has(car):
			pit_pending.erase(car)
			if active(): _blend_insert(car,float(crossing.fraction))

func _blend_insert(car: Node3D, fraction: float = 1.0) -> void:
	queue.erase(car)
	merging[car] = true
	var at := position_of(car)
	var crossing_at := _blend_position_at(car,fraction)
	var regular_slots := _queue_size_before_emergency_rejoins()
	var crossing_progress := _queue_progress_at(crossing_at,regular_slots)
	var slot := 0
	if emergency_fuel_stops.get(car) == EmergencyStop.ENTERED:
		slot = queue.size()
		emergency_fuel_stops[car] = EmergencyStop.REJOINING
	else:
		# Compare both streams at the crossing instant while preserving the
		# order already assigned to cars in the train.
		while slot < regular_slots:
			var other := queue[slot]
			var advance := wrapf(_blend_position_at(other,fraction)-float(last_position[other]),-length*.5,length*.5)
			if float(progress[other])+advance < crossing_progress:
				break
			slot += 1
	queue.insert(slot,car)
	progress[car] = crossing_progress+wrapf(at-crossing_at,-length*.5,length*.5)
	last_position[car] = at
	log_event("blend_order",car,{"slot":slot,"order":_queue_names()})

func _blend_position_at(car: Node3D, fraction: float) -> float:
	if blend_samples.has(car):
		return circuit.get_closest_offset(blend_samples[car][0].lerp(blend_samples[car][1],fraction))
	return position_of(car)

func _queue_size_before_emergency_rejoins() -> int:
	var size := queue.size()
	while size > 0 and emergency_fuel_stops.get(queue[size-1]) == EmergencyStop.REJOINING:
		size -= 1
	return size

func _queue_progress_at(at: float, regular_slots: int) -> float:
	if queue.is_empty():
		return at
	# Use the middle of the train so a distant leader cannot wrap behind a
	# returning car when the field is strung out over more than half a lap.
	var lead := queue[0]
	var tail := queue[maxi(0,regular_slots-1)]
	var half_span := maxf(0.0,float(progress[lead])-float(progress[tail]))*.5
	var middle_at := float(last_position[lead])-half_span
	return float(progress[lead])-half_span+wrapf(at-middle_at,-length*.5,length*.5)

func emergency_merge_must_wait(car: Node3D) -> bool:
	match emergency_fuel_stops.get(car):
		EmergencyStop.ENTERED:
			# Some exit routes reach their merge gate before the blend timing plane.
			if not queue.is_empty():
				var at := _queue_progress_at(position_of(car),_queue_size_before_emergency_rejoins())
				return progress[queue[-1]]-at < 5.0
		EmergencyStop.REJOINING:
			var slot := queue.find(car)
			return slot > 0 and progress[queue[slot-1]]-progress[car] < 5.0
	return false

func _exit_tree() -> void:
	if event_file != null:
		log_event("session_end")
		event_file.close()

func _append_to_queue(car: Node3D) -> void:
	# Non-pit arrivals (e.g. recovery) join the tail. Pit returns use the
	# blend timing plane instead.
	var at := position_of(car)
	var anchor: float = progress[queue[-1]] if not queue.is_empty() else at
	var anchor_at: float = last_position[queue[-1]] if not queue.is_empty() else at
	progress[car] = anchor+wrapf(at-anchor_at,-length*.5,length*.5)
	last_position[car] = at
	queue.append(car)

func pit_follow_speed(car: Node3D, request: float) -> float:
	# Kansas keeps the acceleration apron inside the pit corridor for most
	# of Turns 1–2. Let the player control the gap after the limiter line.
	var manual_exit: bool = (car == main.player and not car.player_state.is_in_pit_speed_zone
		and not active() and not main.session.is_cooldown()
		and main.track_session_file.get_base_dir().get_file() == "kansas")
	for entry in main.lap_timing.entries:
		var other: Node3D = entry.car
		if other == car or entry.get("retired",false): continue
		var driver = other.get_node_or_null("Driver")
		if manual_exit and driver != null and driver.mode == driver.Mode.PIT_EXIT:
			continue
		# Serviced cars remain in their boxes; only lane traffic owns spacing.
		var moving_in_pits: bool = driver.mode in [driver.Mode.PIT_ENTRY,driver.Mode.PIT_EXIT] if driver != null else other.player_state.is_pit_lane_traffic()
		if not moving_in_pits: continue
		var relative: Vector3 = car.global_basis.inverse()*(other.global_position-car.global_position)
		var gap := -relative.z
		if gap > 0 and gap < maxf(20.0,car.speed_mps*3.0) and absf(relative.x) < 2.8 and car.global_basis.z.dot(other.global_basis.z) > .5:
			var following := maxf(0.0,other.speed_mps+(gap-8.0-maxf(0.0,car.speed_mps)*.65)*.6)
			var braking := sqrt(maxf(0.0,other.speed_mps*other.speed_mps+12.0*(gap-8.0)))
			request = minf(request,minf(following,braking))
	return request

func cooldown_speed(car: Node3D) -> float:
	if not main.session.is_cooldown() or not (car.player_state.cooling_down or checkered_under_yellow):
		return INF
	var limit: float = main.track_data.pace_speed_kph
	if car.player_state.is_in_pit_speed_zone:
		limit = minf(limit, main.track_data.speed_limit_kph)
	return limit / 3.6

func target_speed(car: Node3D) -> float:
	if restart_launch != null:
		if restart_launch.has_released(car): return INF
		# Give a human leader throttle authority inside the zone, before their
		# acceleration has triggered green. Followers retain their queue limits.
		if restart_launch.leader_has_control and not restart_launch.cars.is_empty() and restart_launch.cars[0] == car and car == main.player: return INF
	var slot := queue.find(car)
	var pace: float = main.track_data.pace_speed_kph/3.6
	# A blend slot is reserved upstream of the physical merge. Use pit lane
	# speed and spacing until the car can follow the on-track queue.
	if slot < 0 or (merging.has(car) and _pit_lane_traffic(car)):
		return pace
	var gap := QUEUE_GAP
	var ahead_speed := pace
	var following := slot > 0
	if slot > 0:
		gap = progress[queue[slot-1]]-progress[car]
		ahead_speed = maxf(0,queue[slot-1].speed_mps)
		if gap < 5.0:
			# Retain walking pace so an out-of-position car can steer aside.
			return 3.0
	elif main.pace_car.caution_picked_up and phase != Phase.RESTART:
		following = true
		gap = wrapf(position_of(main.pace_car)-position_of(car),-length*.5,length*.5)
		ahead_speed = main.pace_car.speed_mps
	# An illegally passed car must yield. Never wrap a negative queue gap into
	# a whole lap of catch-up, and never change scored laps to repair the queue.
	var queue_speed := clampf(ahead_speed+(gap-QUEUE_GAP)*.5,0.0,(WAVE_CATCHUP_KPH if wave_pending.has(car) else CATCHUP_KPH)/3.6)
	if phase != Phase.CLOSED:
		return queue_speed
	var entry: Dictionary = yellow_entries.get(car,{})
	var easing_speed := _yellow_slowdown_speed(float(entry.get("speed_mps",0.0)))
	if easing_speed > queue_speed and following:
		# Leave room to slow for the car ahead even during the initial transition.
		easing_speed = minf(easing_speed,yellow_traffic_speed(ahead_speed,gap)) if gap > 8.0 else queue_speed
	return maxf(queue_speed,easing_speed)

func yellow_traffic_speed(ahead_speed: float, gap: float) -> float:
	ahead_speed = maxf(0.0,ahead_speed)
	return sqrt(ahead_speed*ahead_speed+2.0*YELLOW_TRAFFIC_BRAKING_MPS2*maxf(0.0,gap-8.0))

func _yellow_slowdown_speed(entry_speed: float) -> float:
	# Build from zero deceleration during the lift, then hold a steady rate.
	var lift_time := minf(elapsed,YELLOW_LIFT_SECONDS)
	var steady_time := maxf(0.0,elapsed-YELLOW_LIFT_SECONDS)
	return entry_speed-YELLOW_SLOWDOWN_MPS2*(0.5*lift_time*lift_time/YELLOW_LIFT_SECONDS+steady_time)

func yellow_slowdown_pedals(car: Node3D, target: float) -> Vector2:
	# Return the throttle ceiling and brake demand for the initial slowdown.
	# A lower traffic target takes priority over the coast-down profile.
	if phase != Phase.CLOSED or not yellow_entries.has(car):
		return Vector2.INF
	var entry: Dictionary = yellow_entries[car]
	var pace: float = main.track_data.pace_speed_kph/3.6
	if entry.speed_mps <= pace or target+.001 < maxf(pace,_yellow_slowdown_speed(entry.speed_mps)):
		return Vector2.INF
	if elapsed < YELLOW_LIFT_SECONDS:
		return Vector2(entry.throttle*(1.0-elapsed/YELLOW_LIFT_SECONDS),0.0)
	# Coast through small speed errors before asking for either pedal.
	var overspeed: float = car.speed_mps-target
	var throttle_limit := clampf((-overspeed-2.0)/4.0,0.0,1.0)
	var brake := clampf((overspeed-.75)*.05,0.0,.18)
	return Vector2(throttle_limit,brake)

func _sync_drivers(delta: float) -> void:
	for car in queue:
		car.player_state.fuel_burn_factor = FUEL_FACTOR
		var driver = car.get_node_or_null("Driver")
		if driver == null:
			continue
		# Once the leader goes, preserve each follower's formation command until
		# its local reaction has elapsed; never put a released car back in formation.
		if restart_launch != null and restart_launch.launched and (driver.mode == driver.Mode.FORMATION or restart_launch.has_released(car)):
			continue
		if driver.mode == driver.Mode.RACING:
			var lateral: float = driver.racecraft.coordinates(driver,car).y if driver.racecraft.enabled else 0.0
			driver.start_formation(lateral,main.track_data.pace_speed_kph)
		if driver.mode == driver.Mode.FORMATION:
			var slot := queue.find(car)
			var yield_lane := 0.0
			if slot > 0 and progress[queue[slot-1]]-progress[car] < 8.0:
				# A wave car can also overshoot its predecessor. Leave a separate
				# lane while yielding rather than blocking the passing group.
				yield_lane = -1.0 if wave_pending.has(car) else 5.0
				if emergency_fuel_stops.get(car) == EmergencyStop.REJOINING and driver.formation_lane_m <= 0.0:
					# If the car is already on the inside, keep it clear of the train.
					yield_lane = -5.0
			elif phase == Phase.CLOSED and _earlier_queue_traffic_nearby(slot):
				# Catch the assigned slot using a separate lane when the front and tail overlap.
				yield_lane = 5.0
			elif wave_pending.has(car) and slot > 0 and (wave_pending.has(queue[slot-1]) or progress[queue[slot-1]]-progress[car] > 80.0):
				yield_lane = 3.5
			driver.formation_lane_m = move_toward(driver.formation_lane_m,yield_lane,delta*.7)
			driver.formation_speed_kph = target_speed(car)*3.6

func _earlier_queue_traffic_nearby(slot: int) -> bool:
	var at: float = progress[queue[slot]]
	if progress[queue[0]]-at < length-CATCHUP_LANE_LOOKAHEAD_M:
		return false
	for i in range(slot):
		var distance: float = progress[queue[i]]-at
		var track_gap := wrapf(distance,-length*.5,length*.5)
		# Cars nearly a lap apart in queue progress can share the same piece of track.
		if distance >= length-CATCHUP_LANE_LOOKAHEAD_M and absf(track_gap) <= CATCHUP_LANE_LOOKAHEAD_M:
			return true
	return false

func caution_heading() -> String:
	if not active():
		return ""
	var seconds := maxi(0,int(main.lap_timing.clock-caution_started))
	var title: String = ["","YELLOW — PITS CLOSED","YELLOW — PITS OPEN","ONE TO GREEN — PITS OPEN","PACE CAR IN — PITS OPEN","WAVE-AROUND — PITS CLOSED"][phase]
	return "%s   •   %d:%02d" % [title,int(seconds/60.0),seconds%60]

func caution_status() -> String:
	if not active():
		return ""
	if main.lap_timing.clock-restart_cancelled_at < 10.0:
		return "Restart cancelled — "+reason
	if phase == Phase.CLOSED and elapsed < 10.0 and not reason.is_empty():
		return reason
	if queue.is_empty():
		return "Waiting for cars to return from pit lane"
	if not wave_pending.is_empty():
		return "Catching the tail — %d still to rejoin" % wave_pending.size()
	if phase != Phase.RESTART and not main.pace_car.caution_picked_up:
		if main.pace_car.phase == main.pace_car.Phase.DEPLOYING:
			return "Pace car deploying"
		var distance := fposmod(main.pace_car.caution_at-position_of(queue[0]),length)
		return "Leader catching pace car — %d m to go" % ceili(distance)
	if phase != Phase.CLOSED and phase != Phase.RESTART:
		var count := _ai_pit_count()+int(_player_pitting())
		if count > 0:
			return "Pit stops in progress — %d still to finish" % count
	if phase == Phase.OPEN and not _open_window_complete():
		if reopened_after_wave:
			return "Wave-around complete — preparing for restart"
		var fraction: float = (main.pace_car.caution_distance-phase_distance)/length
		return "Open pit lap — %d%% complete" % clampi(int(fraction*100),0,99)
	if not _leader_in_position():
		return "Leader closing up behind the pace car"
	var opening := phase == Phase.CLOSED
	var formed := _formed_count(OPENING_GAP_M if opening else QUEUE_GAP+20.0)
	if formed == 0:
		return "Field slowing and sorting out the order"
	if formed < (_opening_group_size() if opening else queue.size()):
		var gap: float = progress[queue[formed-1]]-progress[queue[formed]]
		var goal := "Pit opening" if opening else "Restart"
		return "%s — %d/%d in line  •  %d m gap" % [goal,formed,queue.size(),ceili(gap)]
	if opening:
		if elapsed < MIN_CLOSED_SECONDS:
			return "Field settling behind the pace car"
		return "Waiting for the tail to clear pit entry"
	if phase == Phase.ONE_TO_GREEN:
		return "Pace car pulling off in %d m" % maxi(0,ceili(pull_away_at-main.pace_car.caution_distance))
	if phase == Phase.RESTART:
		if not main.pace_car.clear_of_track:
			return "Waiting for the pace car to clear"
		if restart_launch != null:
			if _pit_lane_traffic(queue[0]):
				return "Waiting for the leader to rejoin"
			if restart_launch.leader_has_control:
				return "Leader in the restart zone"
			var path: Curve3D = restart_launch.circuit
			var at := path.get_closest_offset(main.get_node("MileOval").to_local(queue[0].global_position))
			return "Restart zone in %d m" % ceili(fposmod(restart_launch.zone_start-at,path.get_baked_length()))
		return "Approaching the restart zone"
	return "Checking restart order"

func player_instruction() -> String:
	if not active():
		return ""
	var guidance := player_guidance()
	var label := caution_heading()+"\n"+caution_status()+"\n"+str(guidance.action)
	if guidance.has("ahead"):
		label += (": " if guidance.action == "LET THROUGH" else " ") + str(guidance.ahead.get_meta("driver_name","Player"))
	if guidance.has("speed_mps"):
		label += "  •  %.0f km/h" % (guidance.speed_mps*3.6)
	return label

# The assigned car can differ from both the car ahead on track and the one in the standings.
func player_guidance() -> Dictionary:
	var car: Node3D = main.player
	if _in_pits(car):
		if _is_emergency_fuel_stop(car):
			if pits_open() and (car.player_state.pit_stall_state == car.player_state.StallState.NONE or not car.player_state.service_fuel_only):
				return {"action": "NORMAL SERVICE — REJOIN AT REAR"}
			return {"action": "EMERGENCY FUEL ONLY — REJOIN AT REAR"}
		return {"action": "WAIT FOR PITS TO OPEN" if not may_service(car) else "REJOIN IN BLEND LINE ORDER"}
	if _pit_lane_traffic(car) and emergency_merge_must_wait(car):
		return {"action": "WAIT FOR THE REAR OF THE FIELD"}
	if phase == Phase.RESTART and restart_launch != null and main.pace_car.clear_of_track:
		return {"action": restart_launch.instruction()}
	var speed := target_speed(car)
	if wave_pending.has(car):
		return {"action": "PASS PACE CAR SAFELY — CATCH REAR OF FIELD", "speed_mps": speed}
	var slot := queue.find(car)
	if slot > 0:
		var ahead := queue[slot-1]
		var gap: float = progress[ahead]-progress[car]
		var action := "LET THROUGH" if gap < 5.0 else ("REJOIN BEHIND" if merging.has(car) else "FOLLOW")
		return {"action": action, "ahead": ahead, "speed_mps": speed}
	return {"action": "HOLD PACE UNTIL GREEN" if phase == Phase.RESTART else "FOLLOW PACE CAR", "speed_mps": speed}

func performance_race_fraction() -> float:
	if main.session.session_type != main.session.SessionType.RACE or main.session.status in [main.session.Status.NOT_STARTED,main.session.Status.FORMATION]:
		return -1.0
	# All drivers use the leader's scored distance, including lapped/pitting
	# cars. Cache the field scan once per physics tick and never move backwards.
	var tick := Engine.get_physics_frames()
	if tick != performance_progress_tick:
		performance_progress_tick = tick
		performance_distance_fraction = maxf(performance_distance_fraction,clampf(_race_progress()/maxi(1,main.session.race_laps),0.0,1.0))
	return performance_distance_fraction

func projected_laps_to_flag(car: Node3D) -> float:
	var leader: float = maxf(0.0,performance_race_fraction())*main.session.race_laps
	var entry: Dictionary = timing_entries.get(car,{})
	if not entry.get("armed",false):
		return maxf(0.0,main.session.race_laps-leader)
	# At equal pace, a lapped car still has to reach its next crossing
	# after the leader finishes. Keep partial laps after pit exit/restarts.
	var own: float = (main.lap_timing._track_progress(entry)-1.0)/main.lap_timing.gates.size()
	var laps_down := maxi(0,floori(leader-own+.00001))
	return maxf(0.0,main.session.race_laps-laps_down-own)

func finish_fuel_target_gal(car: Node3D) -> float:
	# The checkered flag falls when the leader finishes. Budget green-flag
	# consumption even under yellow, with two laps for pit exit and variance.
	var state = car.player_state
	var lap_length: float = main.track_data.circuit_length_m
	var driver = car.get_node_or_null("Driver")
	if driver != null:
		lap_length = maxf(lap_length,driver.race_length_m)
	var burn_per_lap: float = lap_length*state.fuel_per_lap_gal/state.fuel_reference_lap_m
	var laps_to_go := maxf(0.0,main.session.race_laps-_race_progress())
	if laps_to_go*burn_per_lap > state.fuel_capacity_gal:
		return INF
	return minf(state.fuel_capacity_gal,(laps_to_go+2.0)*burn_per_lap)

func _race_progress() -> float:
	var leading := 0.0
	var timing = main.lap_timing
	for entry in timing.entries:
		if not entry.get("retired",false):
			leading = maxf(leading,(timing._track_progress(entry)-1.0)/timing.gates.size())
	return leading

func scripted_incident_allowed() -> bool:
	return main.session.status == main.session.Status.RUNNING and not active() and _race_progress() >= scripted_incident_until

func in_turn(car: Node3D) -> bool:
	var at := position_of(car)
	var before := circuit.sample_baked(fposmod(at-15.0,length))
	var point := circuit.sample_baked(at)
	var after := circuit.sample_baked(fposmod(at+15.0,length))
	var incoming := Vector2(point.x-before.x,point.z-before.z)
	var outgoing := Vector2(after.x-point.x,after.z-point.z)
	return absf(incoming.angle_to(outgoing)) > .025

func incident_edge(at: float, outside: bool) -> Vector3:
	var point := circuit.sample_baked(at)
	# Use the authored racing corridor when available, including banking.
	if not main.ai_cars.is_empty():
		var driver = main.ai_cars[0].get_node("Driver")
		if driver.racecraft.enabled:
			var nearest := 0
			var fraction := 0.0
			var best_distance := INF
			for i in range(driver.race.size()):
				var next_index: int = (i+1)%driver.race.size()
				var a: Vector3 = driver.race[i]
				var b: Vector3 = driver.race[next_index]
				var t := clampf((point-a).dot(b-a)/maxf(.001,a.distance_squared_to(b)),0,1)
				var separation := point.distance_squared_to(a.lerp(b,t))
				if separation < best_distance:
					best_distance = separation
					nearest = i
					fraction = t
			var next: int = (nearest+1)%driver.race.size()
			var edge: PackedVector3Array = driver.racecraft.outer if outside else driver.racecraft.inner
			var result := edge[nearest].lerp(edge[next],fraction)
			return result if outside else result+(result-point).normalized()*3.0
	var ahead := circuit.sample_baked(fposmod(at+2.0,length))
	return point+(ahead-point).normalized().cross(Vector3.UP)*(10.0 if outside else -13.0)

func _restart(release_field: bool = true) -> void:
	if release_field: restart_launch = null
	var returning_to_green: bool = phase != Phase.GREEN and main.session.status == main.session.Status.RUNNING
	if returning_to_green:
		scripted_incident_until = _race_progress()+SCRIPTED_INCIDENT_GAP_LAPS
	phase = Phase.GREEN
	if release_field:
		for car in main.ai_cars:
			if not car.get_meta("retired",false):
				car.get_node("Driver").release_to_race()
	for entry in main.lap_timing.entries:
		entry.car.player_state.fuel_burn_factor = 1.0
	queue.clear()
	yellow_entries.clear()
	committed.clear()
	emergency_fuel_stops.clear()
	caution_emergency_services.clear()
	merging.clear()
	caution_pit_decisions.clear()
	caution_topup_decisions.clear()
	caution_strategy_leader = null
	wave_pending.clear()
	wave_processed = false
	caution_service_targets.clear()
	if returning_to_green:
		record_incident("Green flag", "Racing resumed")
		green_flag.emit()

func _finish() -> void:
	# A lap-limited race may finish under yellow; no extra green lap is added.
	restart_launch = null
	checkered_under_yellow = main.session.is_cooldown() and phase != Phase.GREEN
	if phase != Phase.GREEN:
		main.pace_car.return_from_caution()
		_restart()
