extends SceneTree
## Full-field pit placement, service-zone coverage and rendered layout review.
func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001_indy500/manifest.json","seed":42,"session_mode":"practice","ai_telemetry":false,"incident_mode":"off"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	var track: Node3D = main.get_node("MileOval")
	var divider := track.get_node("PitWallReturn") as MeshInstance3D
	assert(divider.find_children("*","CollisionShape3D",true,false).size() == 1)
	var barrier := divider.get_aabb()
	assert(absf(barrier.size.y-.525) < .001)
	var channel := track.get_node("SignalTrough") as MeshInstance3D
	assert(absf(channel.get_aabb().size.z-1.32) < .01)
	for vertex in track.get_node("PitGuide").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if vertex.x > barrier.position.x and vertex.x < barrier.end.x:
			assert(barrier.position.z-vertex.z > 3.5,"Signal wall too close to pit guide")
	var stations: Node3D = track.get_node("PitStations")
	assert(stations.stations.size() == 34)
	assert(stations.get_node("TyreStacks").multimesh.instance_count == 204)
	assert(stations.get_node("TyreStacks").get_meta("stack_count") == 68)
	assert(stations.find_children("*","CollisionObject3D",true,false).is_empty())
	var apron := stations.get_node("WorkstationApron") as MeshInstance3D
	var apron_material := apron.get_active_material(0) as ShaderMaterial
	assert(float(apron_material.get_shader_parameter("concrete_panel_m")) > 0.0)
	assert(apron.mesh.get_surface_count() == 1 and apron.mesh.surface_get_array_len(0) == 18)
	var concourse := track.get_node("TerraceInfield")
	for mesh_name in ["asphalt","concrete","paint","BrickLine"]:
		assert(concourse.get_node(mesh_name).mesh.get_aabb().has_volume())
	assert(concourse.find_children("*","CollisionObject3D",true,false).is_empty())
	var terrace := track.get_node("Grandstands/TowerTerrace")
	assert(absf(terrace.get_meta("pit_wall_clearance_m")-10.475) < .001)
	var entry := track.get_node("PitEntryAccess") as MeshInstance3D
	var entry_x := entry.get_aabb().position.x
	var apron_min := apron.to_local(track.to_global(Vector3(entry_x,0,320.0)))
	assert(absf(apron_min.x-apron.get_aabb().position.x) < .05,"Apron does not reach pit entry")
	var walkway: Vector3 = concourse.walkway_edge()
	assert(_on_apron(apron,Vector3(terrace.global_position.x,0,walkway.z)),"Apron misses the rear walkway")
	for tier in [terrace]+terrace.find_children("UpperSection*","Node3D",false,false):
		var benches := tier.get_node("Benches") as MeshInstance3D
		for corner in range(8):
			var at := benches.to_global(benches.get_aabb().get_endpoint(corner))
			assert(_on_apron(apron,at),"Apron does not cover "+str(tier.name))
	# Indianapolis stations are ordered from pit entry to exit.
	var cars: Array = main.ai_cars.duplicate()
	cars.append(main.player)
	assert(cars.size() == 34)
	var ids := {}
	for car in cars:
		car.set_physics_process(false)
		if car != main.player: car.get_node("Driver").set_physics_process(false)
	await physics_frame
	await physics_frame
	var rays := 0
	for i in range(cars.size()):
		var car = cars[i]
		var pose: Transform3D = main.track_data.pit_box_transform(i)
		var station: Node3D = stations.stations[i]
		assert(station.get_meta("pit_box_id") == car.player_state.assigned_pit_box_id)
		assert(absf((station.position-pose.origin).dot(-pose.basis.x)-8.5) < .001)
		# Check actual workstation geometry: between the wall and moved stand,
		# with equipment contained within its assigned longitudinal bay.
		for mesh: MeshInstance3D in station.find_children("*","MeshInstance3D",true,false):
			var bounds := mesh.mesh.get_aabb()
			for corner in range(8):
				var at := track.to_local(mesh.to_global(bounds.get_endpoint(corner)))
				var offset := at-pose.origin
				var infield := 17.5+offset.dot(-pose.basis.x)
				assert(infield > 22.05 and infield < 32.525,"Equipment clearance")
				assert(absf(offset.dot(-pose.basis.z)) < 7.15,"Equipment crosses pit box boundary")
				assert(_on_apron(apron,track.to_global(at)),
					"Workstation footprint extends beyond the concrete apron")
		assert(car.global_position.distance_to(track.to_global(pose.origin)) < .1)
		assert(car.player_state.inside_stall(),"Service target mismatch at stall "+str(i))
		assert(not ids.has(car.player_state.assigned_pit_box_id))
		ids[car.player_state.assigned_pit_box_id] = true
		if i > 0:
			assert(absf(pose.origin.distance_to(main.track_data.pit_box_transform(i-1).origin)-14.3) < .001)
		for longitudinal in [-7.0,0.0,7.0]:
			for lateral in [-2.9,0.0,2.9]:
				var local: Vector3 = pose*Vector3(lateral,0,longitudinal)
				assert(main.track_data.contains_pit_lane(local),"Outside pit service area")
				assert(main.track_data.contains_speed_limit_zone(local),"Outside speed limit zone")
				var world := track.to_global(local)
				var query := PhysicsRayQueryParameters3D.create(world+Vector3.UP*2,world-Vector3.UP,1)
				var exclude: Array[RID] = []
				for other in cars: exclude.append(other.get_rid())
				query.exclude = exclude
				var hit := root.world_3d.direct_space_state.intersect_ray(query)
				assert(not hit.is_empty() and absf(hit.position.y-track.global_position.y) < .01,"Missing pit pavement")
				rays += 1
	assert(main.track_data.contains_pit_lane(main.track_data.pace_car_box.origin))
	assert(main.track_data.contains_speed_limit_zone(main.track_data.pace_car_box.origin))
	print("INDY PIT LAYOUT PASS: 34 unique cars; 14.3 m spacing; ",rays," pavement/zone probes; service targets; separate pace bay")
	if DisplayServer.get_name() != "headless":
		main.get_node("HUD").hide()
		for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
		var camera := Camera3D.new()
		root.add_child(camera)
		camera.near = 2
		camera.far = 3000
		camera.position = track.to_global(Vector3(80,255,555))
		camera.look_at(track.to_global(Vector3(80,0,326)))
		camera.make_current()
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_34_pit_boxes.png")
		var station: Node3D = stations.stations[10]
		camera.position = station.global_position+Vector3(-13,9,22)
		camera.look_at(station.global_position+Vector3(1,1,0))
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://tmp/indianapolis_pit_canopies.png") == OK)
		camera.fov = 58.0
		camera.position = track.to_global(Vector3(38,235,430))
		camera.look_at(track.to_global(Vector3(35,0,250)))
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://tmp/indianapolis_terrace_infield.png") == OK)
		camera.fov = 64.0
		camera.position = track.to_global(Vector3(-132,232,451))
		camera.look_at(track.to_global(Vector3(-132,0,306)))
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://tmp/indianapolis_extended_concrete_apron.png") == OK)
	main.free()
	quit()

func _on_apron(apron: MeshInstance3D, at: Vector3) -> bool:
	var local := apron.to_local(at)
	return Geometry2D.is_point_in_polygon(Vector2(local.x,local.z),apron.get_meta("footprint"))
