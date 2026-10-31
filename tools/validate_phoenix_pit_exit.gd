extends SceneTree
## Phoenix must yield before the authored route first enters the racing surface.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"phoenix","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	var other = main.ai_cars[1]
	var other_driver = other.get_node("Driver")
	driver.mode = driver.Mode.PIT_EXIT
	driver.practice_cycle = false
	driver.rivals.assign([other])
	for i in range(driver.route.size()):
		if driver.route_distances[i] <= driver.merge_gate_m: driver.index = i
	car.global_position = car.track.to_global(driver.route[driver.index])
	car.speed_mps = 0
	var at: Vector2 = driver.racecraft.coordinates(driver,car)
	var half_width: float = driver.racecraft.lateral_half_width(driver.racecraft.inner[driver.route_join_index],driver.racecraft.outer[driver.route_join_index])+1.7
	check(at.y < -half_width-1.5,"Yield gate is clear of the racing surface")
	other_driver.mode = driver.Mode.RACING
	other_driver.index = driver.route_join_index
	other.global_position = car.track.to_global(driver.route[-1])
	other.set_meta("pit_ghost",false)
	other.speed_mps = 0
	check(driver._pit_exit_speed() == 0 and not driver.merge_committed,"Occupied crossing blocks a stopped departure")
	other_driver.index = (driver.route_join_index+150)%driver.race.size()
	other.global_position = car.track.to_global(driver.race[other_driver.index])
	check(driver._pit_exit_speed() > 0 and driver.merge_committed,"Clear crossing releases a stopped departure")
	print("PHOENIX PIT EXIT ",JSON.stringify({"gate_lateral_m":at.y,"road_half_width_m":half_width,"errors":failures}))
	main.free()
	quit(0 if failures.is_empty() else 1)
