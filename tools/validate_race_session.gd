extends SceneTree
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	Engine.physics_ticks_per_second = 120
	Engine.time_scale = 8.0
	root.set_meta("roster_selection",{"file":"res://content/rosters/icr2_full/manifest.json","seed":42,"session_mode":"race"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var session = main.session
	check(session.session_type == session.SessionType.RACE,"Race session selected")
	check(session.status == session.Status.FORMATION,"Race begins under formation")
	check(session.race_laps == 10,"Race is ten laps")
	check(main.ai_cars.size() == 15,"Full field loaded")
	var cars: Array = main.ai_cars.duplicate()
	cars.append(main.player)
	for car in cars:
		var slot: int = main.grid_ids.find(main._car_id(car))
		check(slot >= 0,"Every entrant has a grid slot")
		var expected: Transform3D = main.track_data.grid_transform(slot)
		var actual: Transform3D = main.get_node("MileOval").global_transform.affine_inverse()*car.global_transform
		check(actual.origin.distance_to(expected.origin) < .01,"Grid slot %d position" % slot)
	if main.ai_cars.size() >= 2:
		check(main.ai_cars[0].get_node("Driver").mode == 3,"AI uses formation mode")
		check(is_equal_approx(main.ai_cars[0].get_node("Driver").formation_speed_kph,80.0),"AI formation speed")
		check(main.ai_cars[0].global_position.distance_to(main.player.global_position) > 4.9,"Two-wide lane spacing")
		for frame in range(1800):
			await physics_frame
			if session.status == session.Status.RUNNING:
				break
		if session.status != session.Status.RUNNING:
			for vehicle in main.ai_cars:
				var driver = vehicle.get_node("Driver")
				print("FORMATION DIAGNOSTIC ",vehicle.name," pos=",main.get_node("MileOval").to_local(vehicle.global_position)," speed=",vehicle.speed_mps*3.6," mode=",driver.mode," index=",driver.index," error=",driver.current_line_error)
		check(session.status == session.Status.RUNNING,"AI completes formation lap and receives Turn-four green")
		check(main.ai_cars[0].get_node("Driver").mode == 2,"Green releases AI to race")
		check(main.player.driving_enabled,"Player remains fully controlled")
	var timing = main.lap_timing
	timing.entries[1].laps = 10
	timing._check_for_checkered()
	check(session.is_cooldown(),"First finisher starts the cooldown")
	check(timing.entries[1].car.player_state.cooling_down,"Winner takes the checkered flag")
	main._finish_when_parked()
	check(session.is_cooldown(),"Race waits for the field to park")
	for car in cars:
		car.player_state.park_after_race()
	main._finish_when_parked()
	check(session.status == session.Status.FINISHED,"Parking completes the race")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("RACE SESSION CHECK PASSED: grid, formation, green, player control, checkered and pit return.")
	quit(0 if failures.is_empty() else 1)
