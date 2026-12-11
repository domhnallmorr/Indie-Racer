extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1280,720)
	var args := OS.get_cmdline_user_args()
	var night := args.has("--night")
	var race := night or args.has("--race")
	var output := "res://tmp"
	if race:
		output += "/richmond_night" if night else "/richmond_twilight"
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		output += "/vulkan"
	var selection := {"track_id":"richmond","session_mode":"private_testing","player_telemetry":false}
	if race:
		selection.merge({
			"session_mode":"race","file":"res://content/rosters/irl_2001_richmond/manifest.json",
			"seed":42,"incident_mode":"off","ai_telemetry":false
		}, true)
	root.set_meta("roster_selection", selection)
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	if race:
		assert(not main.ai_cars.is_empty())
	if night:
		main.session.status = main.session.Status.RUNNING
		var track = main.get_node("MileOval")
		main.lap_timing.clock = main.session.race_laps * track.RACE_REFERENCE_LAP_SECONDS * track.NIGHT_PROGRESS
		track._process(0.0)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.far = 3000
	camera.fov = 65
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(output)
	var views := [
		["overview",Vector3(370,340,-400),Vector3(0,5,5)],
		["frontstands",Vector3(80,23,-65),Vector3(-45,19,-172)],
		["starter",Vector3(80,12,-124),Vector3(57,10,-142)],
		["backstretch",Vector3(-45,15,78),Vector3(15,23,194)],
		["dogwood",Vector3(-110,28,-10),Vector3(-262,24,35)],
		["infield",Vector3(280,180,250),Vector3(0,0,0)],
		["pits",Vector3(100,7,-60),Vector3(-100,1,-65)],
		["pit_equipment",Vector3(-145,3.8,-49),Vector3(-163,1.0,-40)],
		["pit_entry",Vector3(290,115,-90),Vector3(190,1,-38)],
		["pit_limiter",Vector3(222,7,3),Vector3(184,1,-37)],
		["pit_exit",Vector3(-295,115,-55),Vector3(-185,1,-25)],
		["turns12",Vector3(-115,65,20),Vector3(-225,3,30)],
		["turns34",Vector3(110,65,25),Vector3(225,3,25)],
		["surface_detail",Vector3(-206,7,-34),Vector3(-245,4,18)],
		["grass_detail",Vector3(20,2,98),Vector3(28,.12,103)]]
	if race:
		views.append(["grid",Vector3(80,69,-55),Vector3(-20,3,-123)])
	for view in views:
		camera.near = 1.0 if view[1].y > 100.0 else 0.1
		camera.position = view[1]
		camera.look_at(view[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		var path := output+"/richmond_"+str(view[0])+".png"
		assert(root.get_texture().get_image().save_png(path) == OK)
		print("CAPTURE: ",path)
	# Use the real car and mirror cameras too, with a pose taken from the source
	# path so the eye is above the banked road rather than under its outside edge.
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/ai/reference_paths.json"))
	var points: Array = paths.reference_path
	var best := 0
	var best_distance := INF
	var focus := Vector2(-105,125) if race else Vector2(45,-125)
	for i in range(points.size()-1):
		var p: Array = points[i]
		var distance := Vector2(p[0],p[2]).distance_squared_to(focus)
		if distance < best_distance:
			best_distance = distance
			best = i
	main.player.set_physics_process(false)
	main.player_state.request_departure()
	_pose_car(main.player,points,best)
	var cockpit = main.player.get_node("Cockpit")
	cockpit.activate()
	cockpit._process(0.0)
	main.get_node("PitMonitor")._process(0.0)
	for canvas in cockpit.find_children("*","CanvasLayer",true,false):
		canvas.show()
	for frame in range(12): await process_frame
	await RenderingServer.frame_post_draw
	var cockpit_path := output+"/richmond_cockpit.png"
	assert(root.get_texture().get_image().save_png(cockpit_path) == OK)
	print("CAPTURE: ",cockpit_path)
	if args.has("--motion"):
		var sequence := output+"/cockpit_sequence"
		DirAccess.make_dir_recursive_absolute(sequence)
		var station := best
		for i in range(32):
			_pose_car(main.player,points,station)
			cockpit._process(0.0)
			await process_frame
			await RenderingServer.frame_post_draw
			var path := sequence+"/%03d.png" % i
			assert(root.get_texture().get_image().save_png(path) == OK)
			station = (station+3) % (points.size()-1)
		print("CAPTURE: ",sequence)
	main.free()
	quit()

func _pose_car(car: Node3D, points: Array, index: int) -> void:
	var a := Vector3(points[index][0],points[index][1],points[index][2])
	var b := Vector3(points[index+1][0],points[index+1][1],points[index+1][2])
	car.global_position = a+Vector3.UP*0.10
	car.rotation.y = atan2(-(b-a).x,-(b-a).z)
