extends SceneTree
const Rules = preload("res://game/race/incident_rules.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	check(is_equal_approx(Rules.distance_scale(100,200,true),0.5),"Indy half distance")
	check(is_equal_approx(Rules.distance_scale(50,200,true),0.25),"Quarter distance")
	check(is_equal_approx(Rules.distance_scale(200,200,true),1.0),"Full distance")
	check(is_equal_approx(Rules.distance_scale(300,200,true),1.0),"Above full distance capped")
	check(is_equal_approx(Rules.distance_scale(10,200,false),1.0),"Disabled preserves baseline")
	var full := 0
	var half := 0
	var mechanical := 0
	var indy_mechanical := 0
	var debris_full := 0
	var debris_half := 0
	for seed_value in range(20000):
		var baseline := Rules.schedule(seed_value,200)
		var scaled := Rules.schedule(seed_value,100,0.5,150.0)
		var indy := Rules.schedule(seed_value,200,1.0,500.0)
		if baseline.kind in [Rules.Kind.PUNCTURE,Rules.Kind.CRASH]:
			check(indy == baseline,"Mileage preserves spins and punctures")
		else:
			mechanical += int(is_finite(baseline.progress))
			indy_mechanical += int(is_finite(indy.progress))
			check(indy == Rules.schedule(seed_value,200,0.5,500.0),"Mechanical risk uses mileage once")
			if is_finite(baseline.progress):
				check(indy == baseline,"Longer races retain baseline failures and relative timing")
		check(baseline == Rules.schedule(seed_value,200,1.0),"Default schedule compatibility")
		check(not is_finite(Rules.schedule(seed_value,100,0.0,0.0).progress),"Zero chance")
		if is_finite(baseline.progress):
			full += 1
		if is_finite(scaled.progress):
			half += 1
			check(is_finite(baseline.progress) and baseline.kind == scaled.kind,"Scaling only removes events")
			check(is_equal_approx(baseline.progress*0.5,scaled.progress),"Retained events keep relative timing")
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value ^ 0xDEB215
		var draw := rng.randf()
		debris_full += int(draw < Rules.DEBRIS_CHANCE)
		debris_half += int(draw < Rules.DEBRIS_CHANCE*0.5)
	check(full > 3600 and full < 4400 and half > 1800 and half < 2200,"20% baseline and 10% half-distance event budgets")
	check(debris_full > 1400 and debris_full < 1800 and debris_half > 650 and debris_half < 950,"8% baseline and 4% half-distance debris budgets")
	print("Mechanical failures per 20000 cars at 300 and 500 miles: ",mechanical," / ",indy_mechanical)
	check(abs(mechanical-3000)<250 and abs(indy_mechanical-5000)<300,"15% and 25% mechanical risk")
	for track in ["indianapolis","michigan","surfers_paradise"]:
		var data = preload("res://game/race/track_session_data.gd").new()
		check(data.load_config("res://content/tracks/"+track+"/session.json") == OK,"Track config loads: "+track)
		check(data.full_distance_laps == {"indianapolis":200,"michigan":250,"surfers_paradise":65}[track],"Track-specific reference: "+track)
	# Exercise actual scene wiring and both incident schedulers before physics runs.
	root.set_meta("roster_selection",{"session_mode":"race","track_id":"indianapolis","race_laps":100,"seed":42,
		"scale_incidents_with_race_length":true,"ai_telemetry":false,"player_telemetry":false,
		"file":"res://content/rosters/icr2_full/manifest.json"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	check(is_equal_approx(main.session.incident_chance_scale(),0.5),"Session uses selected distance and saved option")
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		var event := Rules.schedule(int(driver.ratings.variation_seed),100,0.5,250.0)
		check(driver.race_plan.failure_progress == event.progress and driver.race_plan.failure_type == event.kind,"AI receives scaled schedule")
	var skipped_spins := 0
	for seed_value in range(1000):
		var event := Rules.schedule(seed_value ^ int("player_incidents".hash()),100,0.5,250.0)
		if seed_value >= 100 and not is_finite(event.progress):
			continue
		main.active_seed = seed_value
		var incidents = preload("res://game/race/session_incidents.gd").new()
		incidents.configure(main)
		if event.kind == Rules.Kind.CRASH:
			skipped_spins += int(is_finite(event.progress))
			check(not is_finite(incidents.failure_progress),"Player spin becomes an incident-free race")
		else:
			check(incidents.failure_progress == event.progress and incidents.failure_type == event.kind,"Player retains original failure or puncture timing")
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value ^ 0xDEB215
		var expected := INF
		if rng.randf() < Rules.DEBRIS_CHANCE*0.5:
			expected = rng.randf_range(.10,.90)*100
		check(incidents.debris_progress == expected,"Debris receives scaled chance")
		incidents.free()
	check(skipped_spins > 0,"Test includes scheduled spins")
	main.free()
	print("INCIDENT SCALING full=",full," half=",half," debris_full=",debris_full," debris_half=",debris_half," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
