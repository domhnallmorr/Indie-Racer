extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1600,900)
	DirAccess.make_dir_recursive_absolute("res://tmp")
	root.set_meta("roster_selection", {"track_id":"homestead","session_mode":"private_testing","player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
	var camera: Camera3D = main.get_node("InspectionCamera")
	camera.set_process(false)
	camera.set_physics_process(false)
	camera.follow_player = false
	camera.fov = 48
	camera.position = Vector3(650,660,-670)
	camera.look_at(Vector3(0,0,30))
	camera.make_current()
	for frame in range(8): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/homestead_overview.png")
	camera.fov = 75
	camera.target = main.get_node("MileOval").pit_focus
	camera.distance = 90
	camera.yaw = -.3
	camera.pitch = .65
	camera._update_camera()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/homestead_pits.png")
	# Close, track-level view toward the main stand, like the supplied photograph.
	await shot(camera,Vector3(-115,2.2,208),Vector3(65,18,272),"grandstand")
	await shot(camera,Vector3(-175,2.3,213),Vector3(80,1.0,208),"pit_wall_driver")
	await shot(camera,Vector3(-145,40,247),Vector3(-30,0,193),"pit_wall")
	await shot(camera,Vector3(30,28,105),Vector3(-15,22,270),"grandstand_front")
	await shot(camera,Vector3(275,55,-145),Vector3(0,9,-237),"palms")
	await shot(camera,Vector3(430,35,165),Vector3(466,1,-24),"rubber")
	await shot(camera,Vector3(0,760,-15),Vector3(0,0,0),"infield")
	await shot(camera,Vector3(720,550,70),Vector3(350,0,0),"pit_exit")
	await shot(camera,Vector3(440,190,-270),Vector3(330,0,-160),"pit_exit_merge")
	await shot(camera,Vector3(-650,340,-200),Vector3(-350,0,0),"pit_entry")
	await shot(camera,Vector3(-400,130,260),Vector3(-290,0,175),"pit_entry_join")
	await shot(camera,Vector3(-300,50,220),Vector3(-20,0,175),"pit_lane_inner_wall")
	await shot(camera,Vector3(15,28,-175),Vector3(5,20,-244),"flags")
	await shot(camera,Vector3(480,160,-310),Vector3(0,0,-222),"palm_row")
	await shot(camera,Vector3(-120,65,235),Vector3(0,0,176),"pit_stalls")
	await shot(camera,Vector3(-130,7,195),Vector3(-118,4.4,153),"pit_garage_terraces")
	await shot(camera,Vector3(-225,18,218),Vector3(-180,0,188),"pit_speed_start")
	await shot(camera,Vector3(215,18,220),Vector3(170,0,185),"pit_speed_end")
	camera.fov = 55
	await shot(camera,Vector3(-17,8,224),Vector3(-17,6,150),"victory_lane_front")
	await shot(camera,Vector3(-88,47,206),Vector3(-20,5,146),"victory_lane_overview")
	main.free()
	for frame in range(3): await process_frame
	quit()

func shot(camera: Camera3D, eye: Vector3, target: Vector3, file: String) -> void:
	camera.position = eye
	camera.look_at(target)
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/homestead_"+file+".png")
