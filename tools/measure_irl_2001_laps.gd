extends SceneTree
## Supplement the statistical target sweep with actual clean-air timed laps.
const IDS := ["Hornish","Lazier","Sharpe","GregRay","Castroneves","DeFerran","Cheever","JaquesLazier","Buhl","MichaelAndretti"]

func _initialize() -> void:
	call_deferred("measure")

func measure() -> void:
	var report := {"track":"mile_oval","conditions":"Ghost cars, identical starting position/speed, fixed 20-gallon fuel and fresh tyre condition; first two laps excluded","runs":[]}
	var quickest_counts := {}
	var fixture = load("res://tools/validate_racecraft.gd").new()
	for seed_value in range(8):
		root.set_meta("roster_selection",{"file":"res://content/rosters/irl_2001/manifest.json","track_id":"mile_oval","seed":seed_value,"session_mode":"practice","ai_telemetry":false,"player_telemetry":false,"incident_mode":"off"})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		main.player.process_mode = Node.PROCESS_MODE_DISABLED
		main.player.collision_layer = 0
		var active: Array = []
		var laps := {}
		for car in main.ai_cars:
			car.collision_layer = 0
			car.collision_mask = 1
			var driver = car.get_node("Driver")
			driver.rivals.clear()
			if car.get_meta("roster_entry").id not in IDS:
				car.process_mode = Node.PROCESS_MODE_DISABLED
				continue
			driver.practice_cycle = false
			fixture.place(car,100.0,0.0,70.0)
			active.append(car)
			laps[car.name] = []
		main.lap_timing.lap_completed.connect(func(entry, seconds):
			if laps.has(entry.car.name):
				laps[entry.car.name].append(seconds))
		for tick in range(180*Engine.physics_ticks_per_second):
			for car in active:
				car.player_state.fuel_gal = 20.0
				car.player_state.tyre_condition = 1.0
				car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
			await physics_frame
		var means := {}
		var best := INF
		var quickest := ""
		for car in active:
			var times: Array = laps[car.name]
			if times.size() < 5:
				push_error("Insufficient clean-air laps for "+str(car.name))
				quit(1)
				return
			var total := 0.0
			for seconds in times.slice(2):
				total += seconds
			var mean: float = total/(times.size()-2)
			var identity: String = car.get_meta("roster_entry").id
			means[identity] = {"mean_s":mean,"laps":times}
			if mean < best:
				best = mean
				quickest = identity
		quickest_counts[quickest] = quickest_counts.get(quickest,0)+1
		report.runs.append({"seed":seed_value,"quickest":quickest,"drivers":means})
		print("TIMED LAPS seed=",seed_value," quickest=",quickest," mean=",best)
		main.free()
		await process_frame
	fixture.free()
	report["quickest_counts"] = quickest_counts
	var file = FileAccess.open("res://builds/irl_2001_timed_laps.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	if quickest_counts.size() < 2:
		push_error("Timed lap sweep needs different quickest drivers")
		quit(1)
	else:
		print("2001 TIMED LAPS PASSED: ",quickest_counts)
		quit()
