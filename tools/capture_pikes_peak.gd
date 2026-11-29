extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1280,720)
	root.set_meta("roster_selection", {"track_id":"pikes_peak","session_mode":"private_testing","player_telemetry":false})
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
		["finish_detail",Vector3(0,5,153),Vector3(0,4.6,187)],
		["pit_entry",Vector3(-420,240,-230),Vector3(-230,0,-20)],
		["pit_exit",Vector3(420,210,130),Vector3(230,0,0)],
		["pit_lane_detail",Vector3(-120,65,185),Vector3(0,0,128)],
		["overview",Vector3(350,360,-390),Vector3(0,0,15)],
		["grandstands",Vector3(-185,22,78),Vector3(15,12,220)],
		["infield",Vector3(300,130,-190),Vector3(-50,0,20)],
		["frontstretch",Vector3(-146,2.8,152.46),Vector3(30,3,173)],
		["mountains",Vector3(175,3,-163),Vector3(-130,15,235)],
		["pits",Vector3(-93,3.0,143),Vector3(10,5.0,148)]]
	for view in views:
		camera.near = 1.0 if view[1].y > 100.0 else 0.1
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		var path := "res://tmp/pikes_peak_"+str(view[0])+".png"
		assert(root.get_texture().get_image().save_png(path) == OK)
		print("CAPTURE: ",path)
	# Use the real car and mirror cameras too, with a pose taken from the source
	# path so the eye is above the banked road rather than under its outside edge.
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/pikes_peak/ai/reference_paths.json"))
	var points: Array = paths.reference_path
	var best := 0
	var best_distance := INF
	for i in range(points.size()-1):
		var p: Array = points[i]
		var distance := Vector2(float(p[0])+145.0,float(p[2])-153.0).length_squared()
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
	assert(root.get_texture().get_image().save_png("res://tmp/pikes_peak_cockpit.png") == OK)
	print("CAPTURE: res://tmp/pikes_peak_cockpit.png")
	main.free()
	quit()
