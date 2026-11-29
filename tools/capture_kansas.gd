extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1280,720)
	root.set_meta("roster_selection", {"track_id":"kansas","session_mode":"private_testing","player_telemetry":false})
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
		["overview",Vector3(450,720,480),Vector3(0,5,0)],
		["frontstands",Vector3(55,30,170),Vector3(0,27,343)],
		["backstretch",Vector3(-50,7,-260),Vector3(80,8,-350)],
		["grassbanks",Vector3(425,7,35),Vector3(530,11,-85)],
		["embankment",Vector3(610,70,-260),Vector3(400,4,-75)],
		["infield",Vector3(-510,360,-430),Vector3(20,3,50)],
		["pits",Vector3(-280,18,140),Vector3(20,.25,168)],
		["pit_overview",Vector3(0,230,-40),Vector3(0,0,210)],
		["pit_entry",Vector3(-325,35,110),Vector3(-235,.25,169)],
		["pit_exit",Vector3(315,35,100),Vector3(245,.25,165)]]
	views.append(["road_detail",Vector3(0,2.6,280),Vector3(24,1.5,278)])
	views.append(["grass_detail",Vector3(0,1.4,238),Vector3(3,.2,232)])
	views.append(["pit_surface_detail",Vector3(-8,1.6,168),Vector3(15,.25,168)])
	views.append(["concrete_detail",Vector3(-8,2.2,159),Vector3(15,.25,159)])
	for view in views:
		camera.near = 1.0 if view[1].y > 100.0 else 0.1
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		var path := "res://tmp/kansas_"+str(view[0])+".png"
		assert(root.get_texture().get_image().save_png(path) == OK)
		print("CAPTURE: ",path)
	# Use the real car and mirror cameras too, with a pose taken from the source
	# path so the eye is above the banked road rather than under its outside edge.
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/kansas/ai/reference_paths.json"))
	var points: Array = paths.reference_path
	for view in [[Vector2(0,280),"cockpit"],[Vector2(455,0),"cockpit_banks"]]:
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
		assert(root.get_texture().get_image().save_png("res://tmp/kansas_"+view[1]+".png") == OK)
		print("CAPTURE: res://tmp/kansas_",view[1],".png")
	main.free()
	quit()
