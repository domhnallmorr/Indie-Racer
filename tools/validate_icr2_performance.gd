extends SceneTree
const PaceVariation = preload("res://game/ai/icr2_performance.gd")
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var reordered := 0
	var weekend_changes := 0
	var roster = preload("res://game/race/roster_data.gd").new()
	check(roster.load_roster("res://content/rosters/irl_2001/manifest.json"),"2001 roster loads")
	for seed_value in range(64):
		var fast = PaceVariation.new()
		var repeat = PaceVariation.new()
		fast.configure(seed_value,"fast",85.0)
		repeat.configure(seed_value,"fast",85.0)
		check(fast.offset(true) == repeat.offset(true),"Qualifying repeats for the same seed")
		var next_weekend = PaceVariation.new()
		next_weekend.configure(seed_value+1,"fast",85.0)
		check(fast.qualifying_aptitude == next_weekend.qualifying_aptitude,"Driver aptitude survives weekend changes")
		if fast.weekend != next_weekend.weekend:
			weekend_changes += 1
		var qualifying_order: Array = []
		var race_order: Array = []
		for entry in roster.entries:
			var sampled: Dictionary = roster.sample(entry,seed_value)
			var model = PaceVariation.new()
			model.configure(int(sampled.variation_seed),str(entry.id),float(sampled.consistency),entry.get("icr2_performance",{}))
			qualifying_order.append({"id":entry.id,"pace":entry.icr2_lap_s*(1.0+model.offset(true))})
			race_order.append({"id":entry.id,"pace":entry.icr2_lap_s*(1.0+model.offset(false))})
		qualifying_order.sort_custom(func(a,b): return a.pace < b.pace)
		race_order.sort_custom(func(a,b): return a.pace < b.pace)
		if qualifying_order.map(func(e): return e.id) != race_order.map(func(e): return e.id):
			reordered += 1
		var original_weekend: float = fast.weekend
		var previous: float = fast.offset(false)
		var initial_stint := 0.0
		var form_changed := false
		for second in range(2400):
			var set_id := second/800
			fast.advance(1.0,set_id,40.0)
			repeat.advance(1.0,set_id,40.0)
			check(fast.offset(false) == repeat.offset(false),"Race sequence repeats across tyre changes")
			check(absf(fast.offset(false)) <= 0.0095,"Combined pace stays below one percent")
			check(absf(fast.offset(false)-previous) < 0.0001,"Pace changes smoothly, including tyre replacements")
			check(40.0*(1.0+fast.offset(false)) < 40.916*(1.0-0.0095),"Historical front-to-back hierarchy survives variation")
			previous = fast.offset(false)
			if second == 0:
				initial_stint = fast.stint_start
			if second == 800:
				check(fast.stint_start != initial_stint,"Fresh tyres draw fresh stint character")
			if absf(fast.race_form) > 0.0001:
				form_changed = true
		check(form_changed,"Race form develops over green running")
		check(fast.weekend == original_weekend,"Weekend form survives race and pit stops")
	check(reordered > 0,"Some close drivers swap qualifying and race order")
	check(weekend_changes == 64,"New weekends vary performance")
	# Load real controllers to verify target integration and session gating.
	root.set_meta("roster_selection",{"file":"res://content/rosters/icr2_test/manifest.json","seed":1234,"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var driver = main.ai_cars[0].get_node("Driver")
	var session = main.session
	var state = driver.car.player_state
	session.start_qualifying()
	var qualifying_offset: float = driver.performance_pace_offset()
	driver.mode = driver.Mode.RACING
	driver._update_performance(500.0)
	check(driver.performance.stint_laps == 0.0,"Qualifying does not advance race layers")
	check(is_equal_approx(driver.target_lap_s(),(driver.base_lap_target_s*(1.0+qualifying_offset)+driver.fuel_pace_penalty_s()+state.tyre_pace_penalty_s())/(driver.baseline_speed_scale*driver.strength_speed_scale)),"Qualifying offset reaches actual lap target")
	session.start_race(100)
	driver._update_performance(100.0)
	check(driver.performance.stint_laps == 0.0,"Formation does not advance race layers")
	session.show_green()
	driver._update_performance(100.0)
	check(driver.performance.stint_laps > 0.0,"Green racing advances performance")
	var age: float = driver.performance.stint_laps
	driver.mode = driver.Mode.PIT_ENTRY
	driver._update_performance(100.0)
	check(driver.performance.stint_laps == age,"Pit travel pauses performance")
	driver.mode = driver.Mode.RACING
	main.race_control.phase = main.race_control.Phase.CLOSED
	driver._update_performance(100.0)
	check(driver.performance.stint_laps == age,"Cautions pause performance")
	main.race_control.phase = main.race_control.Phase.GREEN
	state.replace_tyres()
	driver._update_performance(1.0)
	check(driver.performance.tyre_set == state.tyre_set_id and driver.performance.stint_laps < age,"Tyre service starts a new stint")
	var varied: float = driver.target_lap_s()
	var offset: float = driver.performance_pace_offset()
	driver.performance.enabled = false
	check(is_equal_approx(varied-driver.target_lap_s(),driver.base_lap_target_s*offset/(driver.baseline_speed_scale*driver.strength_speed_scale)),"Race layers reach the shared native/GDScript lap target")
	driver.performance.enabled = true
	# Exercise the live planner and vehicle with evolving form, in clean air.
	session.start_practice()
	driver.practice_cycle = false
	driver.rivals.clear()
	driver.car.collision_layer = 0
	var fixture = load("res://tools/validate_racecraft.gd").new()
	fixture.place(driver.car,100.0,0.0,70.0)
	driver.diagnostic = FileAccess.open("res://builds/icr2_performance_rows.csv",FileAccess.WRITE)
	check(driver.diagnostic != null,"Open diagnostic fixture")
	driver._drive_step(0.11)
	check(not driver.pending_log_rows.is_empty(),"Live performance telemetry is recorded")
	if not driver.pending_log_rows.is_empty():
		var columns: PackedStringArray = driver.pending_log_rows[-1].split(",")
		check(columns.size() == 30,"Telemetry includes performance and race-trend columns")
		check(absf(float(columns[-1])-driver.performance_pace_offset()) < 0.000001,"Telemetry reports the applied pace offset")
	driver._flush_diagnostic()
	driver.diagnostic.close()
	driver.diagnostic = null
	var initial_laps: int = main.lap_timing.entries[1].laps
	var initial_form: float = driver.performance.race_form
	for tick in range(60*Engine.physics_ticks_per_second):
		await physics_frame
	check(main.lap_timing.entries[1].laps > initial_laps,"Live AI completes timed laps with performance variation")
	check(driver.performance.race_form != initial_form,"Live driving updates race form")
	var native_report: Dictionary = preload("res://game/ai/native_ai.gd").report()
	check(native_report.failures == 0,"Native and reference speed planning agree")
	if native_report.verify:
		check(native_report.speed_checks > 0,"Live drive exercises native/reference parity checks")
	fixture.free()
	main.free()
	for failure in failures:
		push_error(failure)
	print("ICR2 PERFORMANCE PASSED: %d/64 qualifying/race order changes" % reordered if failures.is_empty() else "ICR2 PERFORMANCE FAILED: "+str(failures))
	quit(0 if failures.is_empty() else 1)
