extends SceneTree
## Run rendered with -- --capture for frozen before/after imagery.
var failures: Array[String] = []

func _initialize() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":1180272082,"incident_mode":"off","ai_telemetry":false})
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func triangles_by_material(mesh: MeshInstance3D, counts: Dictionary) -> int:
	var total := 0
	for surface in range(mesh.mesh.get_surface_count()):
		var arrays: Array = mesh.mesh.surface_get_arrays(surface)
		var count: int = (arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] != null and not arrays[Mesh.ARRAY_INDEX].is_empty() else arrays[Mesh.ARRAY_VERTEX].size())/3
		var material := mesh.get_active_material(surface)
		var key := material.get_instance_id() if material != null else 0
		counts[key] = counts.get(key,0)+count
		total += count
	return total

func validate() -> void:
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var source_meshes := 0
	var batch_meshes := 0
	var triangles := 0
	for car in main.ai_cars:
		check(car.has_meta("visual_batches"),"AI missing batches")
		var batching = car.get_meta("visual_batches")
		var original := {}
		var combined := {}
		for source in batching.sources:
			check(source.node.layers == 0,"Original chassis rendered twice")
			if source.suspend_updates: check(not source.node.visible and not source.node.is_transform_notification_enabled(),"Hidden source still updates renderer")
			triangles += triangles_by_material(source.node,original)
		for batch in batching.batches: triangles_by_material(batch,combined)
		check(original == combined,"Triangles or original material identities changed")
		check(batching.batches.size() < batching.sources.size()/2,"Too few draw calls removed")
		source_meshes += batching.sources.size()
		batch_meshes += batching.batches.size()
		var wheel_animation = car.get_node("WheelVisuals")
		var before: Basis = wheel_animation.wheels[0].node.basis
		wheel_animation.advance_distance(.7)
		check(wheel_animation.wheels[0].node.basis != before,"Wheel animation stopped")
		for wheel in wheel_animation.wheels:
			check(wheel.node.layers != 0,"Wheel was hidden by batching")
			for marking in wheel.node.get_children():
				if marking is MeshInstance3D: check(marking.layers != 0,"Animated tyre marking was batched")
		batching.set_enabled(false)
		for source in batching.sources:
			check(source.node.layers == source.layers and source.node.visible,"Original visibility did not restore")
			check(source.node.is_transform_notification_enabled() == source.notify_transform,"Original transform notifications did not restore")
		batching.set_enabled(true)
	if "--capture" in OS.get_cmdline_user_args():
		main.player.get_node("Cockpit").deactivate()
		main.get_node("HUD").hide()
		main.player.hide()
		var fixture = load("res://tools/validate_racecraft.gd").new()
		for i in range(main.ai_cars.size()):
			if i > 1: main.ai_cars[i].hide()
			else: fixture.place(main.ai_cars[i],220, -.4 if i == 0 else .4,0)
		fixture.free()
		var car: Node3D = main.ai_cars[0]
		# The same visual transform carries both original pieces and batches.
		car.get_node("Visual").rotation.z = .15
		var camera := Camera3D.new()
		root.add_child(camera)
		camera.make_current()
		for view in ["front","rear"]:
			camera.global_position = car.global_transform*Vector3(6,2.8,-7 if view == "front" else 7)
			camera.look_at(car.global_position+Vector3.UP*.5)
			for enabled in [false,true]:
				for vehicle in main.ai_cars: vehicle.get_meta("visual_batches").set_enabled(enabled)
				for frame in range(8): await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://builds/indy_spread_performance/car_"+view+("_after" if enabled else "_before")+".png")
		camera.free()
	print("AI VISUAL BATCHES ","PASSED" if failures.is_empty() else "FAILED",": ",source_meshes," source meshes -> ",batch_meshes," batches; ",triangles," triangles and material identities preserved across ",main.ai_cars.size()," cars.")
	for failure in failures.slice(0,20): push_error(failure)
	main.free()
	quit(0 if failures.is_empty() else 1)
