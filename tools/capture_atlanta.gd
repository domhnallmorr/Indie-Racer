extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1600,900)
	DirAccess.make_dir_recursive_absolute("res://tmp")
	root.set_meta("roster_selection", {"track_id":"atlanta","session_mode":"private_testing","player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
	var camera: Camera3D = main.get_node("InspectionCamera")
	camera.follow_player = false
	camera.target = Vector3.ZERO
	camera.distance = 800
	camera.yaw = .15
	camera.pitch = 1.25
	camera._update_camera()
	camera.make_current()
	for frame in range(8): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/atlanta_overview.png")
	camera.target = main.get_node("MileOval").pit_focus
	camera.distance = 90
	camera.yaw = -.3
	camera.pitch = .65
	camera._update_camera()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/atlanta_pits.png")
	await shot(camera,Vector3(-75,3,252),Vector3(100,19,290),"grandstand")
	await shot(camera,Vector3(0,40,130),Vector3(0,24,295),"front")
	await shot(camera,Vector3(425,45,150),Vector3(475,5,0),"corner")
	await shot(camera,Vector3(-382,10,109),Vector3(-440,31,177),"turn_four_suites")
	await shot(camera,Vector3(-460,11,28),Vector3(-398,24,204),"turn_four_approach")
	await shot(camera,Vector3(-310,155,-20),Vector3(-345,15,215),"turn_four_overview")
	await shot(camera,Vector3(-298,9,-234),Vector3(-458,25,-142),"turn_three_approach")
	await shot(camera,Vector3(-319,20,-116),Vector3(-462,29,-164),"turn_three_grandstand")
	await shot(camera,Vector3(-215,215,-40),Vector3(-435,13,-118),"turn_three_overview")
	await shot(camera,Vector3(0,85,-80),Vector3(0,12,-307),"backstretch_grandstand")
	await shot(camera,Vector3(235,7,-249),Vector3(-30,18,-299),"backstretch_approach")
	await shot(camera,Vector3(-275,38,-225),Vector3(-245,12,-310),"backstretch_bank_end")
	await shot(camera,Vector3(305,27,-235),Vector3(245,11,-307),"backstretch_bank_turn_two")
	await shot(camera,Vector3(0,10,-252),Vector3(0,22,-323),"backstretch_skybox")
	main.free()
	quit()

func shot(camera: Camera3D,eye: Vector3,target: Vector3,file: String) -> void:
	camera.position = eye
	camera.look_at(target)
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/atlanta_"+file+".png")
