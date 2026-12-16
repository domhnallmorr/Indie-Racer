extends SceneTree
## Use --headless for assertions only, or run with a renderer for stills.
func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var scene = load("res://game/main/main.tscn").instantiate()
	scene.roster_file = "res://content/rosters/icr2_test/manifest.json"
	scene.ai_telemetry_enabled = false
	scene.player_telemetry_enabled = false
	root.add_child(scene)
	for i in 5:
		await physics_frame
	scene.get_node("HUD").hide()
	scene.get_node("PitMonitor").hardware.hide()
	scene.player.get_node("Cockpit").deactivate()
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	var crew = scene.get_node("MileOval/PlayerPitCrew")
	var state = scene.player_state
	var car = scene.player
	var pose: Transform3D = crew.global_transform
	assert(crew.transform.is_equal_approx(scene.track_data.pit_box_transform()))
	assert(crew.get_meta("pit_box_id") == state.assigned_pit_box_id)
	assert(crew.find_children("*","CollisionObject3D",true,false).is_empty())
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.far = 1500.0
	camera.near = .035
	camera.fov = 49.0
	camera.cull_mask = 1+2+16
	camera.make_current()
	camera.global_position = pose*Vector3(0,20,280)
	camera.look_at(pose.origin)
	crew._process(.2)
	assert(crew.find_children("*","Sprite3D",true,false).is_empty())
	assert(crew.distant.visible and crew.distant is MeshInstance3D)
	assert(crew.distant.mesh.get_surface_count() == 1 and crew.distant.skin == null)
	assert(crew.distant.mesh.get_aabb().size.z > 5)
	assert(crew.distant.mesh.get_aabb().size.y > 1.75)
	camera.global_position = pose*Vector3(0,3,-36)
	camera.look_at(pose.origin)
	crew._process(.25)
	assert(crew.detail.spares.size() == 4 and crew.detail.jacks.is_empty())
	for spare in crew.detail.spares:
		assert(spare.is_visible_in_tree())
	assert(crew.detail.crew[0].suit.mesh != crew.detail.crew[1].suit.mesh)
	camera.global_position = pose*Vector3(4,3,-6)
	camera.look_at(pose.origin)
	crew._process(.2)
	var detail = crew.detail
	assert(detail.find_children("*","Skeleton3D",true,false).size() == 7)
	assert(not crew.distant.visible)
	var before: Transform3D = car.global_transform
	var base_height: float = car.get_node("Visual").position.y
	state.fuel_gal = 2.0
	state.start_refuelling(11,35,true)
	for view in [
		["pit_crew_approach",0,Vector3(.4,1.3,5.6),Vector3(-1.2,1,-1.7)],
		["pit_crew_guide",0,Vector3(-.6,1.27,-1.66),Vector3(-1.7,1.18,-3.7)],
		["pit_crew_run",.86,Vector3(5,2.4,-5.7),Vector3(-.4,.78,0)],
		["pit_crew_box",2.0,Vector3(5.1,3.55,-6),Vector3(-.4,.63,0)],
		["pit_crew_detail",2.0,Vector3(3.35,1.04,-3.17),Vector3(1.47,.65,-1.31)],
		["pit_crew_swap",2.9,Vector3(3.4,1.5,-3.8),Vector3(1.27,.62,-1.2)],
		["pit_crew_fuel",3.3,Vector3(-4.3,2.5,-3.65),Vector3(-.91,.54,.07)],
		["pit_crew_cockpit",4.08,Vector3.ZERO,Vector3.ZERO],
		["pit_crew_clear",5.91,Vector3(5,2.4,-5.7),Vector3(-.4,.78,0)],
	]:
		if view[0] == "pit_crew_cockpit":
			scene.player.get_node("Cockpit").activate()
		else:
			scene.player.get_node("Cockpit").deactivate()
			camera.make_current()
			camera.global_position = pose*view[2]
			camera.look_at(pose*view[3])
		state.update_pit_service(view[1],state.service_duration_seconds)
		crew._process(.25)
		assert(car.global_transform == before)
		if view[1] == 2.0:
			assert(car.pit_lift_m > .1)
			for i in 4:
				var target: Vector3 = detail.wheels[i].global_position + car.global_basis.x*(.155 if i%2 else -.155)
				assert(detail.crew[i+1].tool.global_position.distance_to(target)<.01)
		if view[1] == 2.9:
			for i in 4:
				assert(not detail.wheels[i].visible and detail.hubs[i].visible)
				assert(detail.used[i].visible and detail.spares[i].visible)
		if view[1] > 5.9:
			assert(is_zero_approx(car.pit_lift_m))
			for wheel in detail.wheels:
				assert(wheel.visible)
		if DisplayServer.get_name() == "headless":
			continue
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var error := shot.save_png("res://builds/%s.png" % view[0])
		assert(error == OK)
	assert(is_equal_approx(car.get_node("Visual").position.y,base_height))
	state.fuel_gal = 2
	state.start_refuelling(11,35,false)
	state.update_pit_service(3,state.service_duration_seconds)
	crew._process(.2)
	assert(is_zero_approx(car.pit_lift_m))
	assert(detail.hoses.get_surface_count()==1)
	state.start_refuelling(11,state.fuel_gal,true)
	# An off-centre stop should move the mechanic's target with the hub.
	car.global_transform = before * Transform3D(Basis(Vector3.UP,.085),Vector3(.32,0,-.26))
	state.update_pit_service(2,state.service_duration_seconds)
	crew._process(.2)
	var offset_hub: Vector3 = detail.wheels[1].global_position + car.global_basis.x*.155
	assert(detail.crew[2].tool.global_position.distance_to(offset_hub)<.01)
	state.update_pit_service(3,state.service_duration_seconds)
	crew._process(.2)
	assert(detail.hoses.get_surface_count()==1)
	assert(not detail.wheels[0].visible)
	# Cuts across both former distance thresholds must not restore the wheels
	# or throttle the service animation, even on adjacent rendered frames.
	var time := 3.0
	for distance in [80,280,8]:
		camera.global_position = pose*Vector3(0,5,distance)
		camera.look_at(pose.origin)
		time += .01
		state.update_pit_service(time,state.service_duration_seconds)
		crew._process(.01)
		assert(not crew.distant.visible and detail.visible and detail.servicing)
		assert(is_equal_approx(detail.previous_t,time))
		assert(car.pit_lift_m > .10 and not detail.wheels[0].visible)
		assert(detail.used[0].visible and detail.spares[0].visible)
	camera.global_position = pose*Vector3(0,5,280)
	state.pit_stall_state = state.StallState.RELEASING
	state.pit_stall_changed.emit()
	crew._process(.01)
	assert(crew.wave_remaining > 0 and detail.wheels[0].visible)
	assert(detail.visible and not crew.distant.visible)
	assert(is_zero_approx(car.pit_lift_m))
	crew._process(1.3)
	assert(crew.distant.visible and not detail.visible)
	# A second car with AI smoothing and visual batching, including a delayed wheel change.
	var ai = scene.get_node("MileOval/AIPitCrew1")
	var rival = scene.ai_cars[0]
	camera.global_position = ai.global_transform*Vector3(3,25,-300)
	camera.look_at(ai.global_position)
	var other = rival.player_state
	other.fuel_gal = 2.0
	other.start_refuelling(11,2,true)
	other.service_fault = other.PitFault.TYRES
	other.service_fault_seconds = 2.0
	other.service_duration_seconds += 2.0
	other.update_pit_service(3,8)
	ai._process(.25)
	assert(ai.colour == Color.html(rival.get_meta("roster_entry").colour))
	assert(ai.detail.wheels[0] != detail.wheels[0])
	assert(not ai.detail.wheels[0].visible and detail.wheels[0].visible)
	other.update_pit_service(6,8)
	ai._process(.25)
	assert(rival.pit_lift_m > .10)
	other.update_pit_service(7.98,8)
	ai._process(.25)
	assert(ai.detail.wheels[0].visible and is_zero_approx(rival.pit_lift_m))
	print("PIT CREW CHECK PASSED")
	quit()
