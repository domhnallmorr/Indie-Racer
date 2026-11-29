extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1280,720)
	root.set_meta("roster_selection", {"track_id":"kentucky","session_mode":"private_testing","player_telemetry":false})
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
		["overview",Vector3(530,850,-560),Vector3(0,5,20)],
		["frontstands",Vector3(65,23,163),Vector3(0,27,360)],
		["turn_one",Vector3(410,10,50),Vector3(405,17,180)],
		["backstretch",Vector3(-50,8,-267),Vector3(100,14,-440)],
		["hills",Vector3(-625,90,-400),Vector3(-1250,25,-1100)],
		["infield",Vector3(425,450,-350),Vector3(-20,3,10)],
		["pits",Vector3(-240,7,170),Vector3(40,.25,155)],
		["pit_overview",Vector3(0,250,-30),Vector3(0,0,175)],
		["pit_entry",Vector3(-350,35,90),Vector3(-255,.25,160)],
		["pit_exit",Vector3(360,35,90),Vector3(260,.25,155)]]
	for view in views:
		camera.near = 1.0 if view[1].y > 100.0 else 0.1
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		var path := "res://tmp/kentucky_"+str(view[0])+".png"
		assert(root.get_texture().get_image().save_png(path) == OK)
		print("CAPTURE: ",path)
	# Use the real car and mirror cameras too, with a pose taken from the source
	# path so the eye is above the banked road rather than under its outside edge.
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/kentucky/ai/reference_paths.json"))
	var points: Array = paths.reference_path
	for view in [[Vector2(0,279),"cockpit"],[Vector2(440,-60),"cockpit_turn2"]]:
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
		assert(root.get_texture().get_image().save_png("res://tmp/kentucky_"+view[1]+".png") == OK)
		print("CAPTURE: res://tmp/kentucky_",view[1],".png")
	main.free()
	quit()
