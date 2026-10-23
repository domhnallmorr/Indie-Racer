extends "res://tools/validate_indy_road_lookup.gd"
## Real Indy support plus both update orders for AI/player contacts, high-speed
## thin barriers, glancing response, stationary support and fallback activation.

func step_vehicle(vehicle: Node3D) -> void:
	if vehicle.has_method("reference_step"):
		step(vehicle)
	else:
		# Exercise the player's existing movement/contact path with prescribed
		# velocity, isolating impulses from throttle, tyres and suspension tuning.
		vehicle._move_with_car_contacts(DT)

func validate() -> void:
	main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	lookup = main.player.track.get_meta("ai_road_lookup",null)
	check(lookup != null,"Prototype must enable the road lookup")
	if lookup == null:
		main.free()
		quit(1)
		return
	var cars: Array = [main.ai_cars[0],main.ai_cars[1],main.player]
	for vehicle in cars:
		for rival in vehicle.get_collision_exceptions(): vehicle.remove_collision_exception_with(rival)
	await physics_frame
	await physics_frame
	var starting_sweeps: int = cars[0].swept_movement_queries
	for scenario in ["rear_ai","side_ai","ai_into_player","player_into_ai"]:
		for reverse_order in [false,true]:
			for i in range(cars.size()):
				place(cars[i],Vector3(-350+i*12,.04,350),-PI/2,Vector3.ZERO)
			var first: Node3D = cars[2] if scenario == "player_into_ai" else cars[0]
			var second: Node3D = cars[2] if scenario == "ai_into_player" else cars[1]
			var side: bool = scenario == "side_ai"
			place(first,Vector3(-200,.04,352.0 if side else 353.4),-PI/2,Vector3(70,0,2 if side else 0))
			place(second,Vector3(-200 if side else -195.4,.04,354.0 if side else 353.4),-PI/2,Vector3(70 if side else 65,0,0))
			var contacted := false
			var first_supported_ticks := 0
			for tick in range(100):
				await physics_frame
				step_vehicle(second if reverse_order else first)
				step_vehicle(first if reverse_order else second)
				contacted = contacted or first.car_contact_this_step or second.car_contact_this_step
				check(first.speed_mps > 55 and second.speed_mps > 55,scenario+" must preserve racing momentum")
				check(absf(first.velocity.y) < 1 and absf(second.velocity.y) < 1,scenario+" must not launch vertically")
				if first.has_method("reference_step") and first.swept_movement_active: first_supported_ticks += 1
			check(contacted,scenario+" must produce contact under both update orders")
			if first.has_method("reference_step"): check(first_supported_ticks > 90,scenario+" must exercise custom movement")
	# Continuous sweep against a 5 cm barrier placed inside the supported road.
	var barrier := StaticBody3D.new()
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200,2,.05)
	shape_node.shape = box
	barrier.add_child(shape_node)
	root.add_child(barrier)
	barrier.global_position = cars[0].track.to_global(Vector3(0,.7,354.5))
	for vehicle in cars.slice(1): place(vehicle,Vector3(-350,.04,350),-PI/2,Vector3.ZERO)
	await physics_frame
	for glancing in [false,true]:
		place(cars[0],Vector3(-2 if glancing else 0,.04,351),-PI/2 if glancing else PI,Vector3(70,0,5) if glancing else Vector3(0,0,150))
		var impact := false
		for tick in range(90):
			await physics_frame
			step(cars[0])
			impact = impact or not cars[0].wall_impact_this_step.is_empty()
			check(cars[0].global_position.z < barrier.global_position.z,"Continuous sweep must not tunnel through thin barrier")
			if glancing: check(cars[0].speed_mps > 60,"Glancing scrape must preserve tangential racing speed")
		check(impact,"Thin barrier must produce a wall impulse; glancing="+str(glancing))
	barrier.free()
	place(cars[0],Vector3(0,.001,353.4),-PI/2,Vector3.ZERO)
	for tick in range(120):
		await physics_frame
		step(cars[0])
		check(cars[0].has_road_support(),"Stationary car must retain table support")
	check(cars[0].swept_movement_queries > starting_sweeps,"Fixture must exercise real sweeps")
	check(cars[0].swept_movement_limit_ticks == 0,"Fixtures must not exhaust the sweep budget")
	cars[0].set_meta("pit_ghost",true)
	await physics_frame
	step(cars[0])
	check(not cars[0].swept_movement_active and not cars[0].road_lookup_active,"Pit ghost must return to native movement")
	print("INDY AI SWEEPS ","PASSED" if failures.is_empty() else "FAILED"," checks=",checks," failures=",failures.size()," queries=",cars[0].swept_movement_queries)
	for failure in failures.slice(0,20): push_error(failure)
	main.free()
	quit(0 if failures.is_empty() else 1)
