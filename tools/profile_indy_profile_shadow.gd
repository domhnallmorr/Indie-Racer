extends SceneTree
## Opt-in static full-field observer smoke. CPU time is not rendered FPS or
## evidence of improved race quality; no vehicle trajectories are simulated.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("profile")

func option(key: String, fallback: String) -> String:
	var result := fallback
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--"+key+"="):
			result = argument.substr(key.length()+3)
	return result

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func profile() -> void:
	if option("indy-planner","off") != "shadow":
		push_error("This smoke test requires explicit --indy-planner=shadow. Normal AI remains off by default.")
		quit(1)
		return
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var setup_started := Time.get_ticks_usec()
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var setup_ms := float(Time.get_ticks_usec()-setup_started)/1000.0
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var drivers: Array = []
	var enabled_count := 0
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		drivers.append(driver)
		driver.rivals.assign(main.ai_cars)
		if driver.profile_planner != null:
			enabled_count += 1
	check(drivers.size() == 32,"Smoke fixture must load the expected32-car Indianapolis field")
	check(enabled_count == drivers.size(),"Explicit shadow CLI must automatically configure every Indianapolis observer")
	var layouts: Array[Dictionary] = []
	var observed: Dictionary = {}
	var disagreements := 0
	for layout in ["queue","two_wide"]:
		for at in range(drivers.size()):
			var driver = drivers[at]
			var craft = driver.racecraft
			driver.car.player_state.request_departure()
			driver.car.player_state.is_in_pit_lane = false
			driver.car.player_state.is_in_pit_speed_zone = false
			driver.car_ghost = false
			craft.launch_weight = 0.0
			craft.green_launch_lane_hold_remaining_s = 0.0
			craft.opponent = null
			craft.draft_leader = null
			craft.corner_id = ""
			craft.cooldown_s = 0.0
			craft.committed_s = 0.0
			var start: float = driver.race_distances[760]
			var distance: float = start+float(at)*12.0
			var lane := 0.0
			if layout == "two_wide":
				distance = start+float(at/2)*14.0
				lane = -.6 if at%2 == 0 else .6
			fixture.place(driver.car,fposmod(distance,driver.race_length_m),lane,100-float(at)*.3)
			driver.requested_speed = driver.car.speed_mps+2.0
			driver.desired_speed_kph = 390.0
		var field_times: Array[float] = []
		var legacy_times: Array[float] = []
		var rows := 0
		var layout_disagreements := 0
		for sample in range(3):
			var legacy_started := Time.get_ticks_usec()
			for driver in drivers:
				driver.simulated_seconds += 1.0
				driver.racecraft.update(driver,1.0)
			legacy_times.append(float(Time.get_ticks_usec()-legacy_started)/1000.0)
			var observer_started := Time.get_ticks_usec()
			for driver in drivers:
				if driver.profile_planner == null:
					continue
				var observer = driver.profile_planner
				var before: int = observer.decision_count
				# Deliberately sample every observer with the existing traffic
				# snapshot; this does not call a control or physics update.
				observer.observe(driver,1.0)
				if observer.decision_count > before:
					rows += 1
					observed[str(driver.car.name)] = true
					if not is_equal_approx(float(observer.last_decision.chosen_lane),driver.racecraft.target_lane):
						layout_disagreements += 1
			field_times.append(float(Time.get_ticks_usec()-observer_started)/1000.0)
		field_times.sort()
		legacy_times.sort()
		disagreements += layout_disagreements
		var result := {"layout":layout,"cars":drivers.size(),"field_samples":3,"decision_rows":rows,"disagreements":layout_disagreements,"observer_field_median_ms":field_times[1],"observer_field_max_ms":field_times[-1],"legacy_snapshot_field_median_ms":legacy_times[1]}
		layouts.append(result)
		check(rows == drivers.size()*3,"Every observer must emit three decision rows in layout "+layout)
		print("INDY PROFILE SHADOW CPU ",JSON.stringify(result))
	var log_paths: Array[Dictionary] = []
	var rollback_count := 0
	for driver in drivers:
		var status: Dictionary = driver.get_profile_planner_status()
		var path: String = status.get("log_path","")
		var decisions: int = int(status.get("decision_count",0))
		if driver.set_profile_planner_mode("off") and driver.profile_planner == null and driver.get_profile_planner_status().mode == "off":
			rollback_count += 1
		if not path.is_empty():
			var file := FileAccess.open(path,FileAccess.READ)
			var line_count := 0
			if file != null:
				while not file.eof_reached():
					var line := file.get_line()
					if line.is_empty():
						continue
					line_count += 1
					check(JSON.parse_string(line) is Dictionary,"Each flushed JSONL record must parse")
				file.close()
			check(line_count == decisions+1,"Rollback must flush profile header and every decision for "+str(driver.car.name))
			log_paths.append({"car":str(driver.car.name),"path":ProjectSettings.globalize_path(path),"decision_rows":decisions,"jsonl_rows":line_count})
	check(rollback_count == drivers.size(),"Runtime off must remove every observer")
	check(observed.size() == drivers.size(),"Every configured observer must produce evidence")
	var report := {"schema_version":1,"scope":"static_observer_smoke_not_race_quality","track":"indianapolis","seed":42,"observer_mode":"shadow","field_cars":drivers.size(),"automatically_enabled_cars":enabled_count,"observed_cars":observed.size(),"rollback_removed_observers":rollback_count,"setup_ms":setup_ms,"disagreements":disagreements,"layouts":layouts,"logs":log_paths,"failures":failures}
	var output := option("output","res://builds/indy_profile_shadow_smoke.json")
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file == null:
		check(false,"Cannot write smoke summary: "+output)
	else:
		file.store_string(JSON.stringify(report,"  "))
		file.close()
	fixture.free()
	main.free()
	for failure in failures:
		push_error(failure)
	print("INDY PROFILE SHADOW SMOKE PASSED" if failures.is_empty() else "INDY PROFILE SHADOW SMOKE FAILED")
	quit(0 if failures.is_empty() else 1)
