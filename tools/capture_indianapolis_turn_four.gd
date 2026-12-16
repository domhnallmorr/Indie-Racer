extends SceneTree
## Check the six displays, barrier clearances and views approaching pit lane.
func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	root.set_meta("roster_selection",{"session_mode":"race","track_id":"indianapolis",
		"file":"res://content/rosters/irl_2001_indy500/manifest.json","player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	main.player_telemetry_enabled = false
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var track: Node3D = main.get_node("MileOval")
	var scenery := track.get_node("TurnFourInfield") as Node3D
	if not scenery.has_node("Replay"):
		push_error("Missing Turn 4 display geometry")
		quit(1)
		return
	assert(scenery.find_children("*","CollisionObject3D",true,false).is_empty())
	var faces := scenery.get_node("Replay") as MeshInstance3D
	assert(faces.mesh.surface_get_array_len(0) == 6*4)
	# Check the actual display mesh in the Pagoda's infield coordinate frame.
	var pits = track.get_node("GasolineAlley")
	var screen: Vector3 = pits.MEDIA_SCREEN
	assert(screen.x > 21.5 and screen.z < -53.225,"Media screen must sit behind Tower Terrace")
	var corners := 0
	for vertex in faces.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var point: Vector3 = pits.to_local(faces.to_global(vertex))
		if absf(point.z-screen.z) < 5 and absf(point.x-screen.x) < 1:
			assert(point.y > pits.MEDIA_ROOF)
			corners += 1
	assert(corners == 4,"Expected one screen on the Media Center roof")
	var replay: Texture2D = faces.material_override.get_shader_parameter("replay")
	assert(replay.get_size() == Vector2(192,144)*8)
	var lane: PackedVector3Array = scenery.get_node("asphalt").mesh.get_faces()
	for i in range(0,lane.size(),3):
		assert((lane[i+2]-lane[i]).cross(lane[i+1]-lane[i]).y > 0,"Service road faces down")
	var wall := track.get_node("InnerWall") as MeshInstance3D
	var wall_points: PackedVector3Array = wall.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var limit := {}
	for p in wall_points:
		if p.z > 300 and p.x > -560 and p.x < -50:
			var x := roundi(p.x)
			limit[x] = minf(limit.get(x,INF),p.z)
	var clearance := INF
	for mesh: MeshInstance3D in scenery.find_children("*","MeshInstance3D",true,false):
		for p in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var x := roundi(p.x)
			var nearest := minf(limit.get(x,INF),minf(limit.get(x-1,INF),limit.get(x+1,INF)))
			clearance = minf(clearance,nearest-p.z)
	assert(clearance > 1.5)
	print("IMS TURN 4 PASS: 6 screens, no colliders, inner wall clearance (m) ",clearance)
	if DisplayServer.get_name() == "headless":
		main.free()
		quit()
		return
	main.get_node("HUD").hide()
	main.get_node("PitMonitor").hardware.hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false):
		canvas.hide()
	root.msaa_3d = Viewport.MSAA_4X
	var camera: Camera3D = main.get_node("InspectionCamera")
	camera.make_current()
	for view in [
		["exit",Vector3(-557,1.86,342.5),Vector3(-473,3,354),53],
		["approach",Vector3(-612,1.7,321),Vector3(-516,4,350),43],
		["board",Vector3(-453,7,358),Vector3(-406,10,302),23],
		["post",Vector3(-314,9,335),Vector3(-287,1.5,296),28],
		["overview",Vector3(-386,147,490),Vector3(-382,0,305),53],
		["terrace",Vector3(-323,6,350),Vector3(-190,14,291),25],
		["tower",Vector3(-458,8,303),Vector3(-438,5,281),30]]:
		camera.look_at_from_position(track.to_global(view[1]),track.to_global(view[2]))
		camera.near = .5 if view[0] != "overview" else 3.0
		camera.fov = view[3]
		camera.reset_physics_interpolation()
		await _save(view[0])
	var player: Node3D = main.player
	player.global_transform = track.global_transform*Transform3D(Basis.looking_at(Vector3(38,.08,8)),Vector3(-557.17,.70,342.48))
	player.reset_dynamics()
	player.reset_physics_interpolation()
	player.get_node("Cockpit").dashboard.refresh()
	main.driver_eye.make_current()
	await _save("cockpit")
	main.free()
	quit()

func _save(view: String) -> void:
	for i in range(5): await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://tmp/indianapolis_turn_four_"+view+".png"
	var error := root.get_texture().get_image().save_png(path)
	assert(error == OK)
