extends SceneTree
var failures: Array[String] = []
const RaceControl = preload("res://game/race/race_control.gd")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	for band in [[100.0,0.0],[70.0,0.0],[69.99,.15],[60.0,.15],[59.99,.30],[40.0,.30],[39.99,.50],[30.0,.50],[29.99,1.0]]:
		check(is_equal_approx(RaceControl.caution_pit_chance(band[0],100,1,120),band[1]),"Fuel band boundary: "+str(band[0]))
	check(RaceControl.caution_pit_chance(11,100,1,10) == 0,"Fuel to finish plus reserve overrides low percentage")
	check(RaceControl.caution_pit_chance(10,100,1,10) == 1,"Finish calculation requires the reserve lap")
	check(RaceControl.caution_pit_chance(90,100,1,99) == 1,"Full tank to finish overrides high percentage")
	check(RaceControl.caution_pit_chance(90,100,1,100) == 0,"Full tank also needs the reserve lap")
	# A 40-lap tank with 20 laps left, including one lap of reserve.
	for group in [[[1,11],.65,.10],[[12,22],.85,.25],[[23,33],.95,.50]]:
		for position in group[0]:
			for laps in [75,115]:
				check(is_equal_approx(RaceControl.caution_pit_chance(20,40,1,laps,position,33,false),group[1]),"Same stop count at P%d, %d laps" % [position,laps])
			for laps in [55,95]:
				check(is_equal_approx(RaceControl.caution_pit_chance(20,40,1,laps,position,33),group[2]),"Extra stop at P%d, %d laps" % [position,laps])
	check(RaceControl.caution_pit_chance(20,40,1,35,1,33) == 1,"Finish window overrides midfield fuel strategy")
	check(is_equal_approx(RaceControl.caution_pit_chance(40,100,1,120,1,17),.10),"40% starts weighted band")
	check(is_equal_approx(RaceControl.caution_pit_chance(59.99,100,1,120,17,17),.50),"Just below 60% still weighted")
	for field_size in [18,33]:
		for position in range(1,field_size+1):
			var expected := .66 if position > field_size-5 else (.40 if position > field_size-10 else 0.0)
			for fuel in [70.0,100.0]:
				check(is_equal_approx(RaceControl.caution_pit_chance(fuel,100,1,120,position,field_size),expected),"High-fuel position band: %d/%d fuel=%s" % [position,field_size,fuel])
			check(is_equal_approx(RaceControl.caution_pit_chance(60,100,1,120,position,field_size),.15),"Position leaves lower fuel bands unchanged")
	for position in range(1,34):
		check(RaceControl.caution_pit_chance(75,100,1,120,position,33,false) == 0,"Leader pitting disables high-fuel top-ups")
	check(is_equal_approx(RaceControl.caution_pit_chance(60,100,1,120,33,33,false),.15),"Leader stop leaves ordinary fuel bands unchanged")
	check(RaceControl.caution_pit_chance(75,100,1,90,33,33,false) == 1,"Finish-reaching stop still overrides leader choice")
	for position in range(1,18):
		check(RaceControl.caution_pit_chance(75,100,1,120,position,17) == 0,"Small field keeps high-fuel stay-out rule")
	check(RaceControl.caution_pit_chance(75,100,1,70,18,18) == 0,"Fuel to finish overrides backmarker top-up")
	check(RaceControl.caution_pit_chance(75,100,1,90,9,18) == 1,"Full tank to finish overrides position chance")
	root.set_meta("roster_selection",{"session_mode":"race","race_laps":120,"file":"res://content/rosters/irl_2001/manifest.json","seed":42,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	var control = main.race_control
	var driver = main.ai_cars[0].get_node("Driver")
	var state = driver.car.player_state
	state.fuel_capacity_gal = 100
	state.fuel_per_lap_gal = 1
	state.fuel_gal = 50
	control.phase = control.Phase.OPEN
	control.caution_count = 1
	# Force unambiguous scored positions; the player is part of the active field.
	main.session.race_laps = 240
	var entries = main.lap_timing.entries
	check(entries.size() >= 18,"Integration fixture has a large field")
	for i in range(entries.size()):
		entries[i].laps = entries.size()-i
	main.player.player_state.is_in_pit_lane = false
	var active_count: int = entries.size()
	for offset in [0,5,10]:
		var back_driver = entries[active_count-1-offset].car.get_node("Driver")
		var back_state = back_driver.car.player_state
		back_state.fuel_capacity_gal = 100
		back_state.fuel_per_lap_gal = 1
		back_state.fuel_gal = 75
		var topup_hits := 0
		for seed_value in range(1000):
			back_driver.ratings.variation_seed = seed_value
			control._plan_caution_pits()
			topup_hits += int(control.should_pit(back_driver))
		var target := 660 if offset == 0 else (400 if offset == 5 else 0)
		check(absi(topup_hits-target) < 60,"Scored position top-up draws: offset=%d hits=%d" % [offset,topup_hits])
	var tail_driver = entries[-1].car.get_node("Driver")
	# Player leader: a later pit commitment cancels pending top-ups, not low-fuel stops.
	var found_topup := false
	for seed_value in range(100):
		tail_driver.ratings.variation_seed = seed_value
		control._plan_caution_pits()
		if control.should_pit(tail_driver):
			found_topup = true
			break
	check(found_topup,"Player leader staying out permits top-ups")
	control.commit_pit(main.player)
	check(not control.should_pit(tail_driver),"Player leader pit commitment suppresses pending top-up")
	control._plan_caution_pits()
	check(not control.should_pit(tail_driver),"Already committed leader disables top-up planning")
	tail_driver.car.player_state.fuel_gal = tail_driver.pit_fuel_trigger_gal
	check(control.should_pit(tail_driver),"Leader stop does not suppress emergency fuel override")
	tail_driver.car.player_state.fuel_gal = 75
	control.committed.clear()
	control.pit_pending.erase(main.player)
	# AI leader's fuel stop must be resolved before the backmarkers' choices.
	entries[1].laps = active_count+1
	state.fuel_gal = .5
	for seed_value in range(100):
		tail_driver.ratings.variation_seed = seed_value
		control._plan_caution_pits()
		check(control.should_pit(driver),"AI leader chooses necessary fuel stop")
		check(not control.should_pit(tail_driver),"AI leader choosing to pit disables top-ups")
	entries[1].laps = active_count-1
	state.fuel_gal = 50
	# Remove enough cars to leave 17 runners, retaining the last-place AI.
	for i in range(active_count-17):
		if i % 2 == 0:
			entries[i]["retired"] = true
		else:
			entries[i].car.set_meta("withdrawing",true)
	var last_driver = entries[-1].car.get_node("Driver")
	for seed_value in range(100):
		last_driver.ratings.variation_seed = seed_value
		control._plan_caution_pits()
		check(not control.should_pit(last_driver),"17 active runners disable high-fuel top-ups")
	for entry in entries:
		entry["retired"] = false
		entry.car.remove_meta("withdrawing")
		entry.laps = 0
	main.session.race_laps = 120
	entries[1].laps = 1
	var hits := 0
	for seed_value in range(1000):
		driver.ratings.variation_seed = seed_value
		control._plan_caution_pits()
		var decision: bool = control.should_pit(driver)
		hits += int(decision)
		control._plan_caution_pits()
		check(control.should_pit(driver) == decision,"Same driver and caution seed repeat")
	check(hits > 60 and hits < 140,"Front runner takes an extra stop about 10% of the time")
	entries[1].laps = 0
	state.fuel_gal = 75
	control._plan_caution_pits()
	check(not control.should_pit(driver),"High fuel stays out")
	state.fuel_gal = 20
	for i in range(100):
		check(not control.should_pit(driver),"Decision stays fixed as fuel burns")
	control.phase = control.Phase.ONE_TO_GREEN
	control.call_caution("Additional incident")
	check(not control.should_pit(driver),"Additional incident does not reroll strategy")
	state.fuel_gal = driver.pit_fuel_trigger_gal
	check(control.should_pit(driver),"Low fuel overrides stay-out decision")
	control.phase = control.Phase.CLOSED
	state.fuel_gal = 1
	check(control.should_pit(driver),"Closed-pit emergency stop remains available")
	state.fuel_gal = 20
	check(not control.should_pit(driver),"Closed pits prohibit normal strategy stops")
	control._restart()
	check(control.caution_pit_decisions.is_empty(),"Restart clears old decisions")
	control.call_caution("Next caution")
	control.phase = control.Phase.OPEN
	control._plan_caution_pits()
	check(control.should_pit(driver),"New caution uses current fuel for a fresh decision")
	control.commit_pit(driver.car)
	check(not control.should_pit(driver),"Pit commitment consumes strategic stop")
	control._plan_caution_pits()
	check(not control.should_pit(driver),"Committed car is not assigned another stop")
	# Leader's progress, rather than a lapped driver's own score, sets range.
	control.committed.clear()
	main.lap_timing.entries[2].laps = 115
	main.lap_timing.entries[2].armed = true
	main.lap_timing.entries[2].expected = 1
	state.fuel_gal = 10
	control._plan_caution_pits()
	check(not control.should_pit(driver),"Lapped car with fuel to reach leader's finish stays out")
	print("CAUTION STRATEGY draws=",hits,"/1000 ","PASSED" if failures.is_empty() else failures)
	main.free()
	quit(0 if failures.is_empty() else 1)
