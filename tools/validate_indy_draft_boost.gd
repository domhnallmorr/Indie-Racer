extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("validate")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.get_node("AI_Fisher")
	var leader = main.get_node("AI_Boat")
	var driver = car.get_node("Driver")
	var fixture = load("res://tools/validate_racecraft.gd").new()
	for vehicle in main.ai_cars:
		check(vehicle.ai_draft_scale == 1.5,"Indianapolis AI must start with +50% draft")
		vehicle.collision_layer = 0
	for vehicle in [car,leader]:
		vehicle.collision_layer = 1
		vehicle.player_state.request_departure()
		vehicle.player_state.is_in_pit_lane = false
		vehicle.player_state.is_in_pit_speed_zone = false
		vehicle.set_meta("pit_ghost",false)
	main.player.collision_layer = 0
	var start: float = driver.race_distances[1800]
	fixture.place(car,start,0,100)
	fixture.place(leader,start+10,0,100)
	car.slipstream_sampler.reset()
	car.slipstream_strength = 1
	car.slipstream_speed_fraction = 0
	car.dirty_air_strength = .4
	car.update_slipstream(1.0/120)
	check(car.slipstream_strength > .5,"Fixed draft must retain the sampled wake")
	check(is_equal_approx(car.slipstream_drag_reduction,car.slipstream_strength*.135),"AI must use the permanent 13.5% maximum drag saving")
	check(is_equal_approx(load("res://game/vehicle/slipstream.gd").MAX_DRAG_REDUCTION,.09),"Shared player draft coefficient must remain9%")
	main.player.sim.slipstream_strength = 1
	main.player.sim.slipstream_target = 1
	main.player.sim.advance(.001,0,0,0)
	check(is_equal_approx(main.player.sim.slipstream_drag_reduction,.09),"Actual player model must retain normal draft")
	check(not root.has_node("ProfilePlannerControl"),"Retired draft comparison shortcut must not be installed")
	fixture.free()
	main.free()
	for failure in failures: push_error(failure)
	print("INDY DRAFT BOOST PASSED" if failures.is_empty() else "INDY DRAFT BOOST FAILED")
	quit(0 if failures.is_empty() else 1)
