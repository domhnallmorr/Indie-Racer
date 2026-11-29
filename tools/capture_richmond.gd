extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1280,720)
	root.set_meta("roster_selection", {"track_id":"richmond","session_mode":"private_testing","player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
	main.set_process(false)
	main.set_physics_process(false)
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.far = 3000
	camera.fov = 65
	camera.make_current()
	DirAccess.make_dir_recursive_absolute("res://tmp")
	var views := [
		["overview",Vector3(370,340,-400),Vector3(0,5,5)],
		["frontstands",Vector3(80,23,-65),Vector3(-45,19,-172)],
		["backstretch",Vector3(-45,15,78),Vector3(15,23,194)],
		["dogwood",Vector3(-110,28,-10),Vector3(-262,24,35)],
		["infield",Vector3(280,180,250),Vector3(0,0,0)],
		["pits",Vector3(100,7,-60),Vector3(-100,1,-65)],
		["pit_entry",Vector3(290,115,-90),Vector3(190,1,-38)],
		["pit_limiter",Vector3(222,7,3),Vector3(184,1,-37)],
		["pit_exit",Vector3(-295,115,-55),Vector3(-185,1,-25)],
		["turns12",Vector3(-115,65,20),Vector3(-225,3,30)],
		["turns34",Vector3(110,65,25),Vector3(225,3,25)],
		["surface_detail",Vector3(-206,7,-34),Vector3(-245,4,18)],
		["grass_detail",Vector3(20,2,98),Vector3(28,.12,103)]]
	for view in views:
		camera.near = 1.0 if view[1].y > 100.0 else 0.1
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		var path := "res://tmp/richmond_"+str(view[0])+".png"
		assert(root.get_texture().get_image().save_png(path) == OK)
		print("CAPTURE: ",path)
	# Use the real car and mirror cameras too, with a pose taken from the source
	# path so the eye is above the banked road rather than under its outside edge.
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/ai/reference_paths.json"))
	var points: Array = paths.reference_path
	var best := 0
	var best_distance := INF
	for i in range(points.size()-1):
		var p: Array = points[i]
		var distance := Vector2(float(p[0])-45.0,float(p[2])+125.0).length_squared()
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
	assert(root.get_texture().get_image().save_png("res://tmp/richmond_cockpit.png") == OK)
	print("CAPTURE: res://tmp/richmond_cockpit.png")
	main.free()
	quit()
