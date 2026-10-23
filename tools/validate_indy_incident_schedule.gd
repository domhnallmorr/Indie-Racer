extends SceneTree
## Test naturally scheduled incidents with the reported full-distance setup.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	root.set_meta("roster_selection",{"session_mode":"race","track_id":"indianapolis","race_laps":200,"scale_incidents_with_race_length":true,"incident_mode":"everyone","file":"res://content/rosters/irl_2001/manifest.json","seed":1234,"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	check(is_equal_approx(main.session.incident_chance_scale(),1.0),"Full-distance scaling is 100%")
	var scheduled := 0
	var early := 0
	var cautions := 0
	for entry in main.lap_timing.entries.slice(1):
		var car = entry.car
		var driver = car.get_node("Driver")
		var plan = driver.race_plan
		if not is_finite(plan.failure_progress): continue
		scheduled += 1
		early += int(plan.failure_progress <= 75.0)
		print("SCHEDULE ",entry.name," lap=",plan.failure_progress," kind=",plan.failure_name())
		entry.armed = true
		entry.expected = 1
		entry.laps = ceili(plan.failure_progress)
		var control = main.race_control
		control.phase = control.Phase.GREEN
		control.scripted_incident_until = -INF
		# Advance to the scheduled lap, retaining the selected incident type.
		for metre in range(50,int(control.length)-50,5):
			car.global_position = car.track.to_global(control.circuit.sample_baked(float(metre)))
			if control.in_turn(car): break
		car.player_state.is_in_pit_lane = false
		driver.mode = driver.Mode.RACING
		plan.update(driver,1.0/60.0)
		check(plan.retired or plan.returning,"Natural event executes: "+entry.name)
		if control.active(): cautions += 1
	check(scheduled > 0 and early > 0,"Seeded full field includes events in first 75 laps")
	check(cautions > 0,"Scheduled stopped cars cause cautions")
	print("INDY INCIDENT SCHEDULE scheduled=",scheduled," by_lap_75=",early," cautions=",cautions," failures=",failures.size())
	main.free()
	quit(0 if failures.is_empty() else 1)
