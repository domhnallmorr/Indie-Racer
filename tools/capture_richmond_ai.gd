extends SceneTree
## Actual 2001 IRL roster on the curved Richmond starting grid.
func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size=Vector2i(1280,720)
	root.set_meta("roster_selection",{"track_id":"richmond","session_mode":"race","file":"res://content/rosters/irl_2001_richmond/manifest.json","seed":42,"incident_mode":"off","player_telemetry":false,"ai_telemetry":false})
	var main=load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode=Node.PROCESS_MODE_DISABLED
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false):canvas.hide()
	var camera:=Camera3D.new()
	main.add_child(camera)
	camera.far=1800
	camera.fov=58
	camera.position=Vector3(80,90,-45)
	camera.look_at(Vector3(-20,3,-123))
	camera.make_current()
	for i in range(8):await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("res://tmp/richmond_ai_grid.png")==OK)
	print("RICHMOND GRID CAPTURE: ",main.ai_cars.size()," AI plus player; res://tmp/richmond_ai_grid.png")
	main.free()
	quit()
