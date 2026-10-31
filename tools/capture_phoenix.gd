extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1280,720)
	root.msaa_3d = Viewport.MSAA_4X
	root.set_meta("roster_selection", {"track_id":"phoenix","session_mode":"private_testing","player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
	var camera: Camera3D = main.get_node("InspectionCamera")
	camera.follow_player = false
	camera.target = Vector3.ZERO
	camera.distance = 520
	camera.yaw = .15
	camera.pitch = 1.25
	camera._update_camera()
	camera.make_current()
	for frame in range(8): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_overview.png")
	camera.target = main.get_node("MileOval").pit_focus
	camera.distance = 90
	camera.yaw = -.3
	camera.pitch = .65
	camera._update_camera()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_pits.png")
	var suites: Node3D = main.get_node("MileOval/Turn1Suites")
	camera.target = suites.to_global(Vector3(0, 9, 0))
	var view_direction := suites.global_basis * Vector3(-0.35, 0, -1).normalized()
	camera.yaw = atan2(view_direction.x, view_direction.z)
	camera.pitch = 0.28
	camera.distance = 98
	camera._update_camera()
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_suites.png")
	camera.target = Vector3(30, 12, 205)
	camera.yaw = -2.9
	camera.pitch = 0.43
	camera.distance = 310
	camera._update_camera()
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_grandstands.png")
	camera.target = Vector3(36, 23, 214)
	camera.yaw = -2.95
	camera.pitch = 0.12
	camera.distance = 60
	camera._update_camera()
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_booth.png")
	# Low view approaching the Turn 3/4 apex, looking out toward the hill.
	camera.position = Vector3(-302, 5.2, -10)
	camera.look_at(Vector3(-405, 32, 220))
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_turn4_hill.png")
	# Turn 2 exit: broad backstretch ridge on the right, open ground to its left.
	camera.position = Vector3(230, 5.3, -65)
	camera.look_at(Vector3(-180, 20, -240))
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_turn2_hill.png")
	camera.position = Vector3(410, 230, 120)
	camera.look_at(Vector3(-220, 15, -60))
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_hill_gap.png")
	camera.position = Vector3(375, 105, 225)
	camera.look_at(Vector3(255, 0, 70))
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_pit_out.png")
	camera.position = Vector3(190, 65, 115)
	camera.look_at(Vector3(290, 1, 55))
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_pit_out_close.png")
	camera.position = Vector3(-340, 240, -400)
	camera.look_at(Vector3(-90, 0, -50))
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_backstretch_verge.png")
	camera.position = Vector3(325, 65, -30)
	camera.look_at(Vector3(-50, 0, -150))
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_pit_merge.png")
	camera.position = Vector3(-296, 3.8, 74)
	camera.look_at(Vector3(-210, 8, 168))
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/phoenix_turn4_bridge.png")
	# Phoenix material/Turn 2 reference views.
	for shot in [
		["turn2_stand", Vector3(160,65,90), Vector3(320,19,-10)],
		["turn2_driver", Vector3(309,4.7,85), Vector3(296,10,-38)],
		["turn1_surface", Vector3(248,14,161), Vector3(323,3,35)],
		["pitwall_frontstraight", Vector3(-220,100,260), Vector3(0,2,162)],
		["pitwall_turn4", Vector3(-350,180,220), Vector3(-230,1,130)],
		["pitwall_lane", Vector3(-105,4,157), Vector3(190,4,158)]]:
		camera.position = shot[1]
		camera.look_at(shot[2])
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/phoenix_" + shot[0] + ".png")
	main.free()
	quit()
