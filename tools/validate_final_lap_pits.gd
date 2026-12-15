extends SceneTree
## Exercise the actual pit decision point, including a route with an offset timing line.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	var track := "mile_oval" if "--mile" in OS.get_cmdline_user_args() else "homestead"
	root.set_meta("roster_selection",{"track_id":track,"session_mode":"race","race_laps":10,
		"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off",
		"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var control = main.race_control
	var car = main.ai_cars[0]
	var other = main.ai_cars[1]
	var driver = car.get_node("Driver")
	var state = car.player_state
	var start: float = driver.race_distances[driver.pit_entry_index]
	fixture.place(car,start,0,65)
	fixture.place(other,start+100,0,65)
	var entry: Dictionary = control.timing_entries[car]
	var rival: Dictionary = control.timing_entries[other]
	for row in [entry,rival]:
		row.armed = true
		row.expected = 0
		row.previous = car.track.to_local(row.car.global_position)
		row.laps = main.session.race_laps-2
	var burn: float = state.fuel_per_lap_gal/state.fuel_reference_lap_m
	state.fuel_gal = driver.race_length_m*burn*.85
	check(state.fuel_gal < driver.pit_fuel_trigger_gal and control.should_pit(driver),"Penultimate lap still requires a stop")
	rival.laps += 1
	check(not control.should_pit(driver),"Lapped car following the leader to the flag stays out")
	fixture.place(other,start-100,0,65)
	rival.previous = car.track.to_local(other.global_position)
	check(control.should_pit(driver),"Lapped car crossing first must budget another lap")
	entry.laps += 1
	check(not control.should_pit(driver),"Leader can finish below the normal pit threshold")
	fixture.place(other,start+100,0,65)
	rival.previous = car.track.to_local(other.global_position)
	check(not control.should_pit(driver),"Another lead-lap finisher stays out")
	state.punctured = true
	check(control.should_pit(driver),"A puncture still requires service")
	state.punctured = false
	state.fuel_gal = 25.0*burn
	check(control.should_pit(driver),"Insufficient fuel to reach the flag still triggers a stop")
	state.fuel_gal = driver.race_length_m*burn*.85
	for offset in range(8):
		driver.index = driver.pit_entry_index+offset
		driver._update_race_pits()
		check(driver.mode == driver.Mode.RACING,"Stay on track throughout the pit decision window")
	state.cooling_down = true
	driver._update_race_pits()
	check(driver.mode == driver.Mode.PIT_ENTRY,"Return to the pits after taking the flag")
	fixture.free()
	main.free()
	for failure in failures: push_error(failure)
	print("FINAL LAP PITS ",track," PASSED" if failures.is_empty() else " FAILED")
	quit(0 if failures.is_empty() else 1)
