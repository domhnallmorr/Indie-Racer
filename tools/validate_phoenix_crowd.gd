extends SceneTree
## Check race-only attendance and optionally capture the actual track with --capture.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/geometry.json"))
	for mode in ["private_testing", "practice", "qualifying", "race"]:
		root.set_meta("roster_selection", {"track_id": "phoenix", "session_mode": mode, "player_telemetry": false, "ai_telemetry": false})
		var stands := Node3D.new()
		stands.set_script(load("res://content/tracks/phoenix/front_grandstands.gd"))
		root.add_child(stands)
		stands.build(data)
		var crowds := stands.find_children("RaceCrowd*", "MultiMeshInstance3D", false, false)
		if crowds.size() != (3 if mode == "race" else 0): failures.append(mode + ": crowd presence")
		for crowd in crowds:
			var capacity := int(crowd.get_meta("seat_capacity"))
			var filled: int = crowd.multimesh.instance_count
			if filled != roundi(capacity * 0.66): failures.append("Incorrect occupancy")
			if crowd.multimesh.mesh.get_class() != "QuadMesh": failures.append("Crowd must use 2D sprite cards")
			if not crowd.multimesh.use_custom_data or not crowd.multimesh.use_colors: failures.append("Missing sprite variation")
			print(mode, " ", crowd.name, ": ", filled, "/", capacity, " occupied (", snappedf(100.0 * filled / capacity, 0.01), "%)")
		stands.free()
	if "--capture" in OS.get_cmdline_user_args():
		root.size = Vector2i(1600, 900)
		root.set_meta("roster_selection", {"track_id": "phoenix", "session_mode": "race", "seed": 42, "incident_mode": "off", "player_telemetry": false, "ai_telemetry": false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		main.set_physics_process(false)
		main.get_node("HUD").hide()
		for canvas in main.player.find_children("*", "CanvasLayer", true, false): canvas.hide()
		var camera := Camera3D.new()
		main.add_child(camera)
		camera.far = 2500
		camera.make_current()
		var stands: Node3D = main.get_node("MileOval/FrontStraightGrandstands")
		var rows: Array = []
		for strip in data.strips:
			if strip.name == "OuterWall": rows = strip.rows
		var pose: Transform3D = stands._wall_pose(rows, 0.0)
		for shot in [
			["overview", Vector3(20, 52, -180), Vector3(10, 10, 12)],
			["close", Vector3(28, 12, -14), Vector3(20, 7, 10)]]:
			camera.global_position = stands.to_global(pose * shot[1])
			camera.look_at(stands.to_global(pose * shot[2]))
			for frame in range(6): await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://tmp/phoenix_crowd_" + shot[0] + ".png")
		main.free()
	for failure in failures: push_error(failure)
	print("PHOENIX CROWD: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
