extends SceneTree
## Render scenery and check RV/perimeter and paddock/plateau footprint clearance.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1440,900)
	root.msaa_3d = Viewport.MSAA_4X
	root.set_meta("roster_selection", {"track_id":"phoenix", "session_mode":"private_testing", "player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
	var infield = main.get_node("MileOval/InfieldAndFence/PeriodInfield")
	var failures: Array[String] = []
	for item in infield.footprints:
		for p in item.corners:
			var bounds: PackedVector2Array = infield.perimeter if item.label == "RV" else infield.plateau
			if not Geometry2D.is_point_in_polygon(p,bounds):
				failures.append("%s outside supported interior at %s" % [item.label,p])
	print("Phoenix infield: %d prop footprints, floor %.3f m, %d clearance failures" % [infield.footprints.size(),infield.floor_height,failures.size()])
	for message in failures: push_error(message)
	if "--verify" in OS.get_cmdline_user_args():
		main.free()
		quit(0 if failures.is_empty() else 1)
		return
	var camera: Camera3D = main.get_node("InspectionCamera")
	camera.follow_player = false
	camera.make_current()
	camera.fov = 55
	for shot in [
		["infield_overview",Vector3(-80,480,380),Vector3(0,0,0)],
		["infield_camp",Vector3(240,80,-115),Vector3(105,1,-38)],
		["infield_paddock",Vector3(-145,95,200),Vector3(18,0,69)],
		["infield_backstretch_driver",Vector3(174,4.5,-91),Vector3(62,2,-50)],
		["infield_rv_close",Vector3(165,11,-105),Vector3(130,2,-60)],
		["ads_predogleg",Vector3(220,7,-61),Vector3(100,7,-145)],
		["ads_turn3",Vector3(-150,15,-95),Vector3(-280,7,-80)],
		["ads_turn4",Vector3(-290,7,20),Vector3(-285,7,145)],
		["ads_pitwall_driver",Vector3(-70,5.3,175),Vector3(80,4.4,169)],
		["rv_extension",Vector3(-190,80,-220),Vector3(-85,1,-80)]]:
		camera.position = shot[1]
		camera.look_at(shot[2])
		for frame in range(10): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/phoenix_"+shot[0]+".png")
	main.free()
	quit(0 if failures.is_empty() else 1)
