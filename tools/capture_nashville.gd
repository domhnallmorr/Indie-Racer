extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1280,720)
	root.set_meta("roster_selection", {"track_id":"nashville","session_mode":"private_testing","player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
	main.set_process(false)
	main.set_physics_process(false)
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.far = 12000
	camera.fov = 65
	camera.make_current()
	DirAccess.make_dir_recursive_absolute("res://tmp")
	var views := [
		["overview",Vector3(-450,850,450),Vector3(-40,5,-50)],
		["frontstands",Vector3(125,21,35),Vector3(287,29,6)],
		["backstretch",Vector3(-210,7,140),Vector3(-275,10,-230)],
		["water_tower",Vector3(-290,15,-435),Vector3(-405,35,-555)],
		["infield",Vector3(-400,470,330),Vector3(30,3,0)],
		["pits",Vector3(123,3.5,210),Vector3(119,1,-120)],
		["pit_stall",Vector3(124,5,-211),Vector3(107,1,-232)],
		["pit_overview",Vector3(360,250,330),Vector3(137,1,0)],
		["pit_entry",Vector3(145,12,310),Vector3(136,1,215)],
		["pit_exit",Vector3(145,12,-310),Vector3(124,1,-225)]]
	for view in views:
		camera.near = 1.0 if view[1].y > 100.0 else 0.1
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		var path := "res://tmp/nashville_"+str(view[0])+".png"
		assert(root.get_texture().get_image().save_png(path) == OK)
		print("CAPTURE: ",path)
	# Use the real car and mirror cameras too, with a pose taken from the source
	# path so the eye is above the banked road rather than under its outside edge.
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/nashville/ai/reference_paths.json"))
	var points: Array = paths.reference_path
	for view in [[Vector2(218,10),"cockpit"],[Vector2(-90,-414),"cockpit_turn2"]]:
		var best := 0
		var best_distance := INF
		for i in range(points.size()-1):
			var p: Array = points[i]
			var distance: float = (Vector2(float(p[0]),float(p[2]))-view[0]).length_squared()
			if distance < best_distance:
				best_distance = distance
				best = i
		var a := Vector3(points[best][0],points[best][1],points[best][2])
		var b := Vector3(points[best+1][0],points[best+1][1],points[best+1][2])
		main.player.set_physics_process(false)
		main.player_state.request_departure()
		main.player.global_position = a+Vector3.UP*0.10
		main.player.rotation.y = atan2(-(b-a).x,-(b-a).z)
		main.player.get_node("Cockpit").activate()
		for canvas in main.player.get_node("Cockpit").find_children("*","CanvasLayer",true,false):
			canvas.show()
		for frame in range(12): await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://tmp/nashville_"+view[1]+".png") == OK)
		print("CAPTURE: res://tmp/nashville_",view[1],".png")
	main.free()
	quit()
