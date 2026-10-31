extends SceneTree
## Live Indianapolis state: shadow observer purity, JSONL and rollback.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func stable(value):
	if value is Object:
		return value.get_instance_id() if is_instance_valid(value) else 0
	if value is Dictionary:
		var result := {}
		for key in value:
			result[stable(key)] = stable(value[key])
		return result
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(stable(item))
		return result
	return value

func script_state(object: Object, excluded: Array[String] = []) -> Dictionary:
	var result := {}
	for property in object.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.name not in excluded:
			result[property.name] = stable(object.get(property.name))
	return result

func live_state(driver) -> PackedByteArray:
	# Binary snapshots compare preserved NaN/INF values too, unlike float equality.
	return var_to_bytes({"driver":script_state(driver,["profile_planner","profile_planner_error","profile_planner_directory"]),
		"craft":script_state(driver.racecraft),
		"groove":script_state(driver.groove_speed),
		"car":script_state(driver.car),
		"transform":driver.car.global_transform,
		"velocity":driver.car.velocity})

func saved_properties(object: Object, excluded: Array[String] = []) -> Dictionary:
	var result := {}
	for property in object.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.name not in excluded:
			var value = object.get(property.name)
			result[property.name] = value.duplicate(true) if value is Dictionary or value is Array else value
	return result

func restore_properties(object: Object, saved: Dictionary) -> void:
	for key in saved:
		object.set(key,saved[key])

func finite_tree(value) -> bool:
	if value is float:
		return is_finite(value)
	if value is Array:
		for item in value:
			if not finite_tree(item): return false
	if value is Dictionary:
		for key in value:
			if not finite_tree(value[key]): return false
	return true

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var follower = main.get_node("AI_Fisher")
	var leader = main.get_node("AI_Boat")
	var driver = follower.get_node("Driver")
	var other = leader.get_node("Driver")
	var fixture = load("res://tools/validate_racecraft.gd").new()
	check(driver.profile_planner == null,"Default Indianapolis driver must allocate no shadow planner")
	for car in [follower,leader]:
		car.player_state.request_departure()
		car.player_state.is_in_pit_lane = false
		car.player_state.is_in_pit_speed_zone = false
		car.get_node("Driver").rivals.assign([follower,leader])
		car.get_node("Driver").performance.enabled = false
		car.get_node("Driver").car_ghost = false
	fixture.place(follower,driver.race_distances[760],0,100)
	fixture.place(leader,driver.race_distances[760]+24,0,92)
	driver.requested_speed = 104
	other.requested_speed = 94
	driver.racecraft.launch_weight = 0.0
	driver.racecraft.green_launch_lane_hold_remaining_s = 0.0
	driver.racecraft.update(driver,1.0/15.0)
	var before_configure := live_state(driver)
	var configured: bool = driver.set_profile_planner_mode("shadow","res://tmp/indy_profile_shadow_validation")
	check(configured and driver.profile_planner != null,"Explicit shadow mode must configure Indianapolis profiles")
	check(before_configure == live_state(driver),"Profile preparation must preserve existing driver/car/craft state")
	var path := ""
	if configured and driver.profile_planner != null:
		var observer = driver.profile_planner
		path = observer.log_path
		var before := live_state(driver)
		observer.observe(driver,1.0)
		check(before == live_state(driver),"Shadow observation must preserve driver/car/legacy craft/groove state and projection caches")
		check(not observer.last_decision.is_empty(),"Observer must evaluate the actual traffic snapshot")
		check(finite_tree(observer.last_decision),"Decision records must contain no nonfinite numbers")
		check(other.profile_planner == null,"Opting one driver in must not enable another driver")
		var prior_evaluations: int = observer.evaluation_count
		driver.car_ghost = true
		observer.observe(driver,1.0)
		check(observer.evaluation_count == prior_evaluations,"Ghost cars must not produce racing decisions")
		driver.car_ghost = false
		observer.decision_count = observer.MAX_DECISION_ROWS
		observer.observe(driver,1.0)
		check(observer.log_limit_reached and observer.log_file == null,"Row limit must flush and close logging")
		prior_evaluations = observer.evaluation_count
		observer.observe(driver,1.0)
		check(observer.evaluation_count == prior_evaluations,"Exhausted logs must stop observer work")
	check(driver.set_profile_planner_mode("off"),"Explicit off must succeed")
	check(driver.profile_planner == null,"Off must release the observer and close its log")
	# Replay an identical scheduled legacy tick with and without the observer.
	# Save real controller state, rather than reimplementing its decision rules.
	driver.traffic_cache_valid = false
	var saved_driver := saved_properties(driver,["profile_planner","profile_planner_error","profile_planner_directory"])
	var saved_craft := saved_properties(driver.racecraft)
	var saved_groove := saved_properties(driver.groove_speed)
	driver._advance_traffic(1.0,12345)
	var scheduled_baseline := live_state(driver)
	restore_properties(driver,saved_driver)
	restore_properties(driver.racecraft,saved_craft)
	restore_properties(driver.groove_speed,saved_groove)
	check(driver.set_profile_planner_mode("shadow","res://tmp/indy_profile_shadow_validation"),"Scheduled replay observer must configure")
	driver._advance_traffic(1.0,12345)
	check(scheduled_baseline == live_state(driver),"Scheduled shadow tick must produce exactly the same legacy state as off")
	if driver.profile_planner != null:
		check(driver.profile_planner.evaluation_count == 1,"Traffic refresh must dispatch one shadow observation")
	driver.set_profile_planner_mode("off")
	if not path.is_empty():
		check(FileAccess.file_exists(path),"Shadow mode must create a separate decision log")
		var rows := 0
		var file := FileAccess.open(path,FileAccess.READ)
		if file != null:
			while not file.eof_reached():
				var line := file.get_line()
				if line.is_empty(): continue
				var parsed = JSON.parse_string(line)
				check(parsed is Dictionary and finite_tree(parsed),"Every JSONL line must be a finite JSON object")
				if parsed is Dictionary and parsed.get("type") == "decision" and parsed.has("snapshot"):
					var replay: Dictionary = load("res://game/ai/profile_tactical_planner.gd").new().evaluate(parsed.snapshot)
					check(replay.chosen_lane == parsed.decision.chosen_lane and replay.reason == parsed.decision.reason,"Logged snapshots must reproduce the alternative decision")
				rows += 1
			file.close()
		check(rows >= 2,"Log must contain profile/run metadata and a decision")
	# Unsupported control modes must never switch the car away from legacy AI.
	check(not driver.set_profile_planner_mode("unknown"),"Unknown modes must be rejected")
	check(driver.profile_planner == null,"Invalid mode must fail closed to existing AI")
	var original_directory: String = driver.profile_planner_directory
	driver.profile_planner_directory = "res://content/tracks/phoenix/ai/"
	check(not driver.set_profile_planner_mode("shadow"),"Other tracks must reject the Indianapolis-only prototype")
	check(driver.profile_planner == null,"Other-track request must retain the existing planner")
	driver.profile_planner_directory = original_directory
	var before_rollback := live_state(driver)
	check(driver.set_profile_planner_mode("off"),"Repeated rollback must be idempotent")
	check(before_rollback == live_state(driver),"Repeated off must not touch the legacy controller")
	fixture.free()
	main.free()
	for failure in failures:
		push_error(failure)
	print("INDY PROFILE SHADOW PASSED: actual traffic snapshot purity, separate JSONL, default off, per-driver opt-in and rollback." if failures.is_empty() else "INDY PROFILE SHADOW FAILED")
	quit(0 if failures.is_empty() else 1)
