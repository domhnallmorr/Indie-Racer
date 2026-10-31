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
	var samples: Array = []
	for scale in [1.0,1.5]:
		car.ai_draft_scale = scale
		car.slipstream_sampler.reset()
		car.slipstream_strength = 1
		car.slipstream_speed_fraction = 0
		car.dirty_air_strength = .4
		car.update_slipstream(1.0/120)
		samples.append({"wake":car.slipstream_strength,"drag":car.slipstream_drag_reduction,"speed":car.slipstream_speed_fraction,"dirty":car.dirty_air_strength,"acceleration":car.available_acceleration(100)})
	check(samples[0].wake > .5 and is_equal_approx(samples[0].wake,samples[1].wake),"Scaling must retain the sampled wake shape and smoothing")
	check(is_equal_approx(samples[1].drag,samples[0].drag*1.5),"AI drag saving must increase by exactly 50%")
	check(samples[1].speed > samples[0].speed and samples[1].acceleration > samples[0].acceleration,"Both pace target and actual tow acceleration must increase")
	check(is_equal_approx(samples[0].dirty,samples[1].dirty),"Stronger draft must retain existing dirty-air loss")
	check(is_equal_approx(load("res://game/vehicle/slipstream.gd").MAX_DRAG_REDUCTION,.09),"Shared player draft coefficient must remain9%")
	main.player.sim.slipstream_strength = 1
	main.player.sim.slipstream_target = 1
	main.player.sim.advance(.001,0,0,0)
	check(is_equal_approx(main.player.sim.slipstream_drag_reduction,.09),"Actual player model must retain normal draft")
	var control = root.get_node("ProfilePlannerControl")
	for vehicle in main.ai_cars: vehicle.ai_draft_scale = 1.5
	var event := InputEventKey.new()
	event.keycode = KEY_F9
	event.pressed = true
	event.ctrl_pressed = true
	control._input(event)
	for vehicle in main.ai_cars:
		check(vehicle.ai_draft_scale == 1 and vehicle.get_node("Driver").get_profile_planner_status().mode == "active","Ctrl+F9 must restore standard draft without disabling the default planner")
	check("AI draft: normal" in control.badge.text,"Badge must show normal draft")
	control._input(event)
	for vehicle in main.ai_cars: check(vehicle.ai_draft_scale == 1.5,"Ctrl+F9 must re-enable boosted draft")
	check("AI draft: +50%" in control.badge.text,"Badge must show boosted draft")
	event.ctrl_pressed = false
	control._input(event)
	check(driver.get_profile_planner_status().mode == "off" and car.ai_draft_scale == 1.5,"F9 rollback must preserve draft selection")
	control._input(event)
	car.ai_draft_scale = 1
	car.slipstream_sampler.reset()
	car.slipstream_strength = 1
	car.update_slipstream(1.0/120)
	check(is_equal_approx(car.slipstream_drag_reduction,car.slipstream_strength*.09),"Rollback must restore the original AI drag formula")
	print("INDY DRAFT SAMPLES ",JSON.stringify(samples))
	fixture.free()
	main.free()
	for failure in failures: push_error(failure)
	print("INDY DRAFT BOOST PASSED" if failures.is_empty() else "INDY DRAFT BOOST FAILED")
	quit(0 if failures.is_empty() else 1)
