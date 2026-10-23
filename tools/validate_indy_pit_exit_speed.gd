extends SceneTree
## Exercise Indy departure speed, road tracking, limiter and merge yielding.
const DT := 1.0/60.0
var failures: Array[String] = []

func _initialize() -> void:
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/icr2_test/manifest.json","seed":123,"session_mode":"practice","incident_mode":"off","ai_telemetry":false})
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func validate() -> void:
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.telemetry.stop()
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	var baseline := "--baseline" in OS.get_cmdline_user_args()
	if baseline: driver.pit_profile.cruise_kph = 140
	driver.practice_cycle = false
	driver.release_delay = 0
	driver.rivals.clear()
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	var marks := [500.0,800.0,1150.0,1305.0]
	var speeds: Array[float] = []
	var maximum_error := 0.0
	var limiter_peak := 0.0
	var supported := true
	for tick in range(6000):
		await physics_frame
		driver._physics_process(DT)
		if car.player_state.is_in_pit_speed_zone:
			limiter_peak = maxf(limiter_peak,car.speed_mps*3.6)
		if driver.mode == driver.Mode.PIT_EXIT:
			maximum_error = maxf(maximum_error,driver.current_line_error)
			supported = supported and car.global_position.y > -.5
			var at: Vector2 = driver.racecraft.coordinates(driver,car)
			if speeds.size() < marks.size() and at.x >= marks[speeds.size()] and at.x < 1800:
				speeds.append(car.speed_mps*3.6)
		if driver.mode == driver.Mode.RACING: break
	check(driver.mode == driver.Mode.RACING,"Departure failed to reach racing mode")
	check(supported and maximum_error < 2.0,"Departure lost road support or route tracking")
	check(limiter_peak <= car.track_data.speed_limit_kph+.1,"Pit speed limit exceeded")
	check(speeds.size() == marks.size(),"Did not sample all pit-exit landmarks")
	if not baseline and speeds.size() == marks.size():
		check(speeds[0] > 200 and speeds[1] > 230 and speeds[2] > 240 and speeds[3] > 270,"Pit exit remained too slow through turns 1/2")
	print("INDY PIT EXIT baseline=",baseline," marks_m=",marks," speeds_kph=",speeds," merge_kph=",car.speed_mps*3.6," max_error_m=",maximum_error," limiter_peak_kph=",limiter_peak)
	# Block the final join, then clear it: the higher cruise must still yield.
	driver.mode = driver.Mode.PIT_EXIT
	driver.merge_committed = false
	for i in range(driver.route.size()):
		if driver.route_distances[i] <= driver.merge_gate_m: driver.index = i
	car.global_position = car.track.to_global(driver.route[driver.index])
	car.reset_dynamics()
	var other = main.ai_cars[1]
	var other_driver = other.get_node("Driver")
	other_driver.mode = other_driver.Mode.RACING
	other.set_meta("pit_ghost",false)
	other_driver.index = driver.route_join_index
	other.global_position = car.track.to_global(driver.route[-1])
	other.speed_mps = 0
	driver.rivals.assign([other])
	check(driver._pit_exit_speed() == 0 and not driver.merge_committed,"Blocked merge did not yield")
	other_driver.index = (driver.route_join_index+100)%driver.race.size()
	other.global_position = car.track.to_global(driver.race[other_driver.index])
	check(driver._pit_exit_speed() > 0 and driver.merge_committed,"Cleared merge did not restart")
	main.free()
	for failure in failures: push_error(failure)
	print("INDY PIT EXIT failures=",failures)
	quit(0 if failures.is_empty() else 1)
