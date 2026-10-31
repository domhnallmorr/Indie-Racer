extends RefCounted
## Indianapolis shadow observation or guarded experimental lane selection.
const Adapter = preload("res://game/ai/line_profile_adapter.gd")
const Planner = preload("res://game/ai/profile_tactical_planner.gd")
const SAMPLE_SECONDS := 1.0
const MAX_DECISION_ROWS := 3600
var adapter = Adapter.new()
var planner = Planner.new()
var last_decision: Dictionary = {}
var log_path := ""
var error := ""
var decision_count := 0
var evaluation_count := 0
var elapsed := 0.0
var log_file: FileAccess
var log_limit_reached := false
var mode := "shadow"
var control_elapsed := 1.0
var last_outcome: Dictionary = {}
var outcome_counts: Dictionary = {}
var pending_row: Dictionary = {}
var run_planner = preload("res://game/ai/profile_run_planner.gd").new()
var run_decision: Dictionary = {}
var run_leader: Node3D
var run_elapsed := 1.0
var run_attack_car: Node3D
var run_attack_lane := 0.0
# Six-car comparisons have not established a race-quality improvement. Keep
# this extra controller opt-in while active profile mode records its proposals.
var run_actions_enabled := "--indy-run-actions" in OS.get_cmdline_user_args()

func outside_approach_allowed(driver, wait_s: float = 0.0) -> bool:
	var craft = driver.racecraft
	if mode != "active" or driver.mode != driver.Mode.RACING or driver.car_ghost or not craft.enabled or craft.launch_weight > 0.0 or craft.green_launch_lane_hold_remaining_s > 0.0 or not craft.corner_id.is_empty() or craft.next_corner_indices.is_empty():
		return false
	var entry: int = craft.next_corner_indices[posmod(driver.index,craft.next_corner_indices.size())]
	if entry < 0: return false
	var speed: float = driver.car.speed_mps
	if speed <= 0.0 or driver.requested_speed < speed-.5: return false
	var distance := fposmod(driver.race_distances[entry]-craft.own.x,driver.race_length_m)
	var leader: Node3D
	var gap := INF
	for other in craft.nearby:
		if other.gap > 0.0 and other.gap < gap and (other.car == craft.opponent or absf(other.lateral-craft.own.y) < 5.0):
			leader = other.car
			gap = other.gap
	if not is_instance_valid(leader): return false
	var closing: float = speed-leader.speed_mps
	if closing <= craft.closing_speed_mps: return false
	var rival = leader.get_node_or_null("Driver")
	if rival != null and rival.requested_speed < leader.speed_mps-.5: return false
	var clearance: float = gap+craft._body_end_extent(driver.car,true)+craft._body_end_extent(leader,false)+craft.rear_merge_bumper_margin_m
	var blend_s: float = absf(1.0-craft.lane)*craft.lane_blend_distance_m/maxf(8.0,speed)
	# Conservative: reserve the lane blend separately from the constant-speed
	# clearance estimate, then retain the existing rear-merge settling margin.
	return clearance/closing+blend_s+craft.rear_merge_settle_s+maxf(0,wait_s) < distance/maxf(8.0,speed)

func _outcome(driver, legacy: float, selected: float, reason: String) -> float:
	last_outcome = {"evaluation_id":evaluation_count,"legacy_choice":legacy,
		"requested_choice":selected,"reason":reason,"run_actions_enabled":run_actions_enabled and mode == "active"}
	if not run_decision.is_empty(): last_outcome["run"] = run_decision
	outcome_counts[reason] = int(outcome_counts.get(reason,0))+1
	return selected

func applied(driver) -> void:
	if pending_row.is_empty(): return
	var craft = driver.racecraft
	var application := last_outcome.duplicate(true)
	application["final_target_lane"] = craft.target_lane
	application["physical_lane"] = craft.lane
	application["lane_change_blocked"] = craft.lane_change_blocked
	application["pass_committed_s"] = craft.committed_s
	application["final_gate_changed_request"] = not is_equal_approx(float(application.get("requested_choice",craft.target_lane)),craft.target_lane)
	pending_row["application"] = application
	_write(pending_row)
	pending_row = {}
	if log_file != null and decision_count%4 == 0: log_file.flush()

func active_choice(driver, legacy_choice: float, delta: float) -> float:
	var craft = driver.racecraft
	if mode != "active" or driver.mode != driver.Mode.RACING or driver.car_ghost or craft.launch_weight > 0.0 or craft.green_launch_lane_hold_remaining_s > 0.0 or not craft.corner_id.is_empty() or craft._alongside_for_corner():
		run_decision = {}
		run_leader = null
		return _outcome(driver,legacy_choice,legacy_choice,"phase_or_corner_hold")
	run_elapsed += delta
	if craft.cooldown_s > 0.0 and craft.opponent == null:
		run_decision = {}
		return _outcome(driver,legacy_choice,legacy_choice,"recovery_cooldown")
	control_elapsed += delta
	if control_elapsed >= .5:
		control_elapsed = 0.0
		observe(driver,1.0,legacy_choice)
	# Static travel times cannot value a measured tow run. Keep an accepted
	# attack under the legacy progress/abandonment rules, and arbitrate new runs
	# with the same live acceleration forecast used by the speed guard.
	var run: Dictionary = _run_choice(driver,legacy_choice)
	if not run.is_empty():
		return _outcome(driver,legacy_choice,float(run.lane),run.reason)
	if last_decision.is_empty() or not last_decision.valid or last_decision.reason == "no_eligible_candidate":
		return _outcome(driver,legacy_choice,legacy_choice,"no_eligible_profile_choice")
	var choice: float = last_decision.chosen_lane
	if is_equal_approx(choice,legacy_choice):
		return _outcome(driver,legacy_choice,legacy_choice,"agrees_with_legacy")
	# Cached preferences are rechecked against CURRENT traffic every update.
	if not craft._lane_change_fits_before_corner(driver,choice):
		return _outcome(driver,legacy_choice,legacy_choice,"corner_transition_veto")
	if not craft.lane_clear(driver,choice):
		return _outcome(driver,legacy_choice,legacy_choice,"current_clearance_veto")
	var leader: Node3D
	var gap := INF
	for other in craft.nearby:
		if other.gap > 0 and other.gap < gap and absf(other.lateral-craft.own.y) < 5.0:
			leader = other.car
			gap = other.gap
	var continuing: bool = is_equal_approx(choice,craft.target_lane) and craft.opponent == leader
	# Static profile scores must not spend a tow before the live closure and
	# pull-out budget releases it. Keep accepted attacks under their own rules.
	if choice != 0.0 and is_zero_approx(legacy_choice) and is_zero_approx(craft.lane) and is_zero_approx(craft.target_lane) and leader != null and craft.draft_leader == leader:
		return _outcome(driver,legacy_choice,legacy_choice,"preserve_tow")
	if not continuing and choice != 0.0 and leader != null and not driver.passing_lane_viable(choice,leader,gap):
		return _outcome(driver,legacy_choice,legacy_choice,"pass_viability_veto")
	if continuing:
		return _outcome(driver,legacy_choice,choice,"continue_existing_choice")
	_accept_choice(driver,choice,leader,gap)
	return _outcome(driver,legacy_choice,choice,"new_profile_choice")

func _run_choice(driver, legacy: float) -> Dictionary:
	var craft = driver.racecraft
	if run_actions_enabled and is_instance_valid(run_attack_car) and craft.opponent == run_attack_car and is_equal_approx(legacy,run_attack_lane):
		run_decision = {"action":"pull_now","reason":"existing_attack","lane":legacy,"leader":str(craft.opponent.name)}
		return {"lane":legacy,"reason":"preserve_run_attack"}
	run_attack_car = null
	var leader: Dictionary = {}
	for other in craft.nearby:
		if other.gap > craft.alongside_gap_m and other.gap < craft.passing_commit_max_gap_m and absf(other.lateral-craft.own.y) < 5.0 and (leader.is_empty() or other.gap < leader.gap):
			leader = other
	if leader.is_empty() or craft.cooldown_s > 0.0 or craft.state in ["alongside","leaving_room","returning"] or not is_zero_approx(legacy) or not is_equal_approx(craft.lane,legacy) or not is_equal_approx(craft.lane,craft.target_lane) or not craft._tow_run_conditions(driver,leader.car):
		run_decision = {}
		run_leader = null
		return {}
	if run_leader != leader.car or run_elapsed >= .5 or run_decision.is_empty() or run_decision.reason == "existing_attack":
		run_decision = run_planner.evaluate(driver,leader,legacy)
		run_leader = leader.car
		run_elapsed = 0.0
	if not run_actions_enabled: return {}
	var choice: float = run_decision.lane
	# A cached run never grants clearance: recheck the current swept path,
	# stopping room and corner budget on every traffic update.
	if run_decision.action != "abandon" and not run_planner.escape_clear(driver,choice,leader,float(run_decision.hold_s)):
		run_decision = {"action":"abandon","reason":"escape_closed","lane":legacy,"leader":str(leader.car.name)}
		craft.tow_run_car = null
		craft.tow_run_lane = NAN
		return {"lane":legacy,"reason":"run_escape_veto"}
	if run_decision.action == "pull_now":
		_accept_choice(driver,choice,leader.car,leader.gap)
		run_attack_car = leader.car
		run_attack_lane = choice
		return {"lane":choice,"reason":"run_pull_now"}
	if run_decision.action == "build_tow" and craft.lane_clear(driver,legacy,null,leader.car):
		craft.draft_leader = leader.car
		craft.tow_run_car = leader.car
		craft.tow_run_lane = choice
		craft.passing_wait_reason = "building_run"
		craft.state = "drafting"
		return {"lane":legacy,"reason":"run_build_tow"}
	if run_decision.action == "build_tow":
		run_decision = {"action":"abandon","reason":"following_path_blocked","lane":legacy,"leader":str(leader.car.name)}
	# Abandon only the extra proposal; the existing profile/legacy handoff
	# retains its normal viability checks and already checked tow preparation.
	return {}

func _accept_choice(driver, choice: float, leader: Node3D, gap: float) -> void:
	var craft = driver.racecraft
	craft.opponent = leader if choice != 0.0 else null
	craft.draft_leader = null
	craft.tow_run_car = null
	craft.tow_run_lane = NAN
	craft.committed_s = 0.0
	craft.best_opponent_gap = gap
	craft.no_progress_s = 0.0
	craft.losing_attempt_s = 0.0
	craft.stalled_attempt_s = 0.0
	if choice != 0.0 and leader != null: craft.attempts += 1
	craft.state = "profile_inside" if choice < 0 else ("profile_outside" if choice > 0 else "returning")

func configure(driver, directory: String) -> bool:
	var caps := PackedFloat64Array()
	var inside := PackedFloat64Array()
	var outside := PackedFloat64Array()
	for at in range(driver.race.size()):
		# Keep the current driver's station-dependent rating calibration. Fuel,
		# tyre and form scale is applied at observation time, not cached here.
		caps.append(driver._scaled_reference_speed(driver.reference_speeds[at],1.0))
		inside.append(driver.groove_speed.speed_factor(at,-1.0))
		outside.append(driver.groove_speed.speed_factor(at,1.0))
	if not adapter.configure(driver.race,driver.racecraft.inside,driver.racecraft.outside,caps,inside,outside,driver.car.braking_limit):
		error = adapter.error
		return false
	# Default active driving has no trace file; explicit diagnostic directories
	# and shadow observation retain the existing bounded logging workflow.
	if mode == "active" and directory.is_empty(): return true
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		error = "log_directory_unavailable"
		return false
	log_path = directory.path_join("indy_profile_"+str(driver.car.name).validate_filename()+"_"+str(Time.get_ticks_usec())+".jsonl")
	log_file = FileAccess.open(log_path,FileAccess.WRITE)
	if log_file == null:
		error = "log_file_unavailable"
		return false
	# Spread one-second samples across the field instead of one logging burst.
	elapsed = posmod(hash(str(driver.car.name)),1000)/1000.0
	_write({"type":"profile","schema_version":3 if mode == "active" else 2,"mode":mode,"car":str(driver.car.name),
		"profile":adapter.summary(),"policy":"profile_time_with_live_run_v2" if mode == "active" else "adapted_profile_time_v1",
		"run_actions_enabled":run_actions_enabled if mode == "active" else false,
		"limits":["static_reference_caps","station_aligned_preview","uniform_live_pace_scale","open_loop_full_clearance_run_forecast" if mode == "active" else "no_tow_or_acceleration_forecast"],
		"sample_seconds":.5 if mode == "active" else SAMPLE_SECONDS,"max_decision_rows":MAX_DECISION_ROWS})
	log_file.flush()
	return true

func observe(driver, delta: float, legacy_choice: float = NAN) -> void:
	var craft = driver.racecraft
	if (log_limit_reached and mode == "shadow") or not adapter.ready or driver.mode != driver.Mode.RACING or driver.car_ghost or not craft.enabled or craft.launch_weight > 0.0 or craft.green_launch_lane_hold_remaining_s > 0.0:
		return
	if driver.index < 0 or driver.index >= adapter.station_count or not is_finite(driver.car.speed_mps) or driver.car.speed_mps < 0.0 or not is_finite(craft.lane) or not is_finite(craft.target_lane):
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	elapsed += delta
	if elapsed < SAMPLE_SECONDS:
		return
	elapsed = fmod(elapsed,SAMPLE_SECONDS)
	# All position/traffic data were already collected by the legacy update.
	# Calling coordinates() here would mutate its projection cache.
	var horizon := clampf(driver.car.speed_mps*6.0,60.0,600.0)
	var scale: float = driver.base_lap_target_s/maxf(.001,driver.target_lap_s())
	if not is_finite(scale) or scale <= 0.0:
		return
	var encounters: Array[Dictionary] = []
	for other in craft.nearby:
		if is_instance_valid(other.car) and is_finite(other.gap) and is_finite(other.lateral) and is_finite(other.car.speed_mps) and other.car.speed_mps >= 0.0:
			encounters.append({"id":str(other.car.name),"gap_m":other.gap,"lateral_m":other.lateral,"speed_mps":other.car.speed_mps})
	var candidates: Array[Dictionary] = []
	for choice in [-1.0,0.0,1.0]:
		candidates.append({"lane":choice,"travel_time_s":adapter.forward_time(choice,driver.index,horizon,scale),
			"lateral_m":craft._lane_lateral(driver,choice,0.0),
			"clear":craft._lane_clear(driver,choice,null,craft.draft_leader),
			"fits_before_corner":craft._lane_change_fits_before_corner(driver,choice)})
	var snapshot := {"index":driver.index,"own_speed_mps":driver.car.speed_mps,"current_lane":craft.lane,
		"legacy_target_lane":craft.target_lane if is_nan(legacy_choice) else legacy_choice,"horizon_m":horizon,"candidates":candidates,"encounters":encounters,
		"overlap_width_m":2.5,"following_margin_m":6.0}
	last_decision = planner.evaluate(snapshot)
	evaluation_count += 1
	if log_file == null:
		return
	if decision_count >= MAX_DECISION_ROWS:
		log_limit_reached = true
		_write({"type":"log_limit","max_decision_rows":MAX_DECISION_ROWS})
		close()
		return
	var row := {"type":"decision","schema_version":1,"mode":mode,"simulation_time_s":driver.simulated_seconds,
		"car":str(driver.car.name),"index":driver.index,"current_lane":craft.lane,"legacy_target_lane":snapshot.legacy_target_lane,
		"legacy_state":craft.state,"horizon_m":horizon,"speed_scale":scale,"own_speed_mps":driver.car.speed_mps,
		"encounters":encounters,"conditions":adapter.upcoming_conditions(driver.index,horizon,2.5),
		"decision":last_decision,"disagrees":not is_equal_approx(float(last_decision.chosen_lane),float(snapshot.legacy_target_lane))}
	if last_decision.valid:
		# Store the pure evaluator's input so a disagreement can be replayed.
		row["snapshot"] = snapshot
	row["schema_version"] = 3 if mode == "active" else 2
	row["evaluation_id"] = evaluation_count
	if mode == "active":
		if not pending_row.is_empty():
			pending_row["application"] = {"reason":"evaluation_only"}
			_write(pending_row)
		pending_row = row
	else:
		_write(row)
	decision_count += 1
	# Bound disk traffic. Explicit rollback/exit always flushes pending rows.
	if decision_count%4 == 0:
		log_file.flush()

func _write(row: Dictionary) -> void:
	if log_file != null:
		log_file.store_line(JSON.stringify(row))

func close() -> void:
	if log_file != null:
		if not pending_row.is_empty():
			pending_row["application"] = {"reason":"evaluation_only"}
			_write(pending_row)
			pending_row = {}
		if mode == "active": _write({"type":"control_summary","outcome_counts":outcome_counts})
		log_file.flush()
		log_file.close()
		log_file = null

func status() -> Dictionary:
	return {"mode":mode,"ready":adapter.ready,"error":error,"log_path":log_path,
		"decision_count":decision_count,"evaluation_count":evaluation_count,"log_limit_reached":log_limit_reached,
		"run_actions_enabled":run_actions_enabled and mode == "active","last_outcome":last_outcome,"outcome_counts":outcome_counts}
