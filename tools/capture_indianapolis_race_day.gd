extends SceneTree
## Integrated smoke test for the infield, session timing, starter and wear.
func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var mode := "race"
	for option in ["practice","qualifying","private_testing"]:
		if "--"+option in OS.get_cmdline_user_args(): mode = option
	root.set_meta("roster_selection",{"track_id":"indianapolis","session_mode":mode,
		"file":"res://content/rosters/irl_2001_indy500/manifest.json","seed":42,
		"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.get_node("SpotterAudio").enabled = false
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.get_node("HUD").hide()
	main.get_node("PitMonitor").hardware.hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false): canvas.hide()
	await process_frame
	var track = main.get_node("MileOval")
	var signals = track.get_node("RaceSignals")
	var pylon = track.get_node("ScoringPylon")
	assert(pylon.get_node("Pedestal").get_aabb().size.z > 10)
	var crew = track.get_node_or_null("BoardCrew")
	assert((crew != null) == (mode == "race"))
	var fascia = track.get_node("Pagoda/RunningOrder")
	var event = track.get_node_or_null("RaceDay")
	if mode == "private_testing":
		assert(event == null and signals.starter == null)
	else:
		assert(event != null and event.find_children("*","CollisionObject3D",true,false).is_empty())
		print("Turn 3 ",mode," parking ",event.parked)
		assert(event.parked > 0 and event.get_node("ViewingHill").get_child_count() == 8)
		var entries: Array = main.lap_timing.entries
		var leader: Dictionary = entries[1]
		var car_number := str(leader.car.get_meta("roster_entry").number)
		var pit_ids := {}
		for entry in entries:
			pit_ids[entry.car.player_state.assigned_pit_box_id] = str(entry.car.get_meta("roster_entry",{}).get("number","P"))
		for i in range(track.get_node("PitStations").stations.size()):
			var station = track.get_node("PitStations").stations[i]
			assert(event.get_node("PitNumber%d"%i).text == pit_ids.get(station.get_meta("pit_box_id"),""))
			assert(event.get_node("TeamKit%d"%i).material_override == station.red)
		if mode == "race":
			assert(not crew.visible and crew.holders.size() == entries.size())
			for holder in crew.holders:
				var id = holder.entry.car.player_state.assigned_pit_box_id
				assert(holder.number.text == pit_ids[id])
				assert(absf(holder.man.position.x-pylon.position.x) > 5.4)
				assert(absf(holder.man.position.z-pylon.position.z) < .66)
			assert(event.parked > 650 and pylon.captions[0].text == "GRID")
			assert(signals.starter.flag == "yellow" and pylon.beacons[0].visible)
			main.session.show_green()
			var holder_test = crew.holders[1]
			var car = holder_test.entry.car
			var saved: Vector3 = car.global_position
			var in_lane: bool = car.player_state.is_in_pit_lane
			var lowered: Vector3 = holder_test.number.global_position
			car.global_position = track.to_global(Vector3(holder_test.man.position.x-100,0,350))
			car.player_state.is_in_pit_lane = true
			crew._process(.8)
			assert(crew.visible and holder_test.reach == 0)
			car.player_state.is_in_pit_lane = false
			crew._process(.25)
			assert(holder_test.reach > 0 and holder_test.reach < 1)
			crew._process(.4)
			assert(holder_test.reach == 1 and holder_test.number.global_position.y > lowered.y+.4)
			assert(track.to_local(holder_test.number.global_position).z > 340.13)
			var figure = holder_test.figure
			var head: Basis = figure.basis * figure.rig.get_bone_pose(figure.joints.Head).basis
			assert((head * Vector3.FORWARD).x < -.8)
			# Headless rendering has no MultiMesh readback. Measure the grip
			# positions relative to the moving number on the board face.
			for hand in ["HandL","HandR"]:
				var bone: Transform3D = figure.rig.get_bone_pose(figure.joints[hand])
				var palm: Vector3 = figure.transform * (bone * (Vector3.DOWN * .08))
				var grip := Vector3(-.685 if hand == "HandL" else -.935,.025,-.028)
				assert(palm.distance_to(holder_test.number.transform * grip) < .01)
			car.global_position = track.to_global(Vector3(holder_test.man.position.x+5,0,350))
			crew._process(.8)
			assert(holder_test.number.global_position.is_equal_approx(lowered))
			car.global_position = saved
			car.player_state.is_in_pit_lane = in_lane
			assert(signals.starter.flag == "green" and not pylon.beacons[0].visible)
			leader.laps = 2
			signals.refresh()
			assert(pylon.captions[0].text == "LAP 003" and signals.wear > 0)
			assert(signals.road.get_shader_parameter("session_wear") > 0)
		else:
			leader.best = 39.8
			leader.qualifying_total = 79.0
			signals.refresh()
			assert(event.parked < 650)
		assert(pylon.places[0].text.ends_with(car_number) and pylon.places[33].text == pylon.places[0].text)
		assert(fascia.text.begins_with(car_number))
		if mode == "race":
			main.race_control.phase = main.race_control.Phase.CLOSED
			main.race_control.yellow_out_debris.emit()
			assert(signals.starter.flag == "yellow" and pylon.beacons[1].visible)
			main.race_control.phase = main.race_control.Phase.GREEN
			main.race_control.green_flag.emit()
			assert(signals.starter.flag == "green")
			signals.green_seconds = 0
			leader.laps = main.session.race_laps-1
			signals.refresh()
			assert(signals.starter.flag == "white")
			leader.laps += 1
			main.session.show_checkered(400)
			assert(signals.starter.flag == "checkered")
			signals.starter._process(.15)
	print("IMS RACE DAY PASS ",mode)
	if DisplayServer.get_name() != "headless":
		var camera: Camera3D = main.get_node("InspectionCamera")
		camera.make_current()
		camera.near = .25
		root.msaa_3d = Viewport.MSAA_4X
		var stand: Vector3 = track.get_node("FlagStand").position
		for view in [
			["turn3",Vector3(-767,107,-353),Vector3(-534,0,-184),49],
			["hill",Vector3(-576,8,-348),Vector3(-613,2,-281),29],
			["parking",Vector3(-519,9,-177),Vector3(-483,1,-208),38],
			["starter",stand+Vector3(-9,8,-9),stand+Vector3(0,7.54,-2.62),20],
			["tower",Vector3(235,16,349),pylon.position+Vector3.UP*18,37],
			["garages",Vector3(257,13,353),Vector3(309,10,277),30],
			["paddock",Vector3(201,105,234),Vector3(386,0,140),47],
			["pits",Vector3(61,5,339),Vector3(88,1.3,318),35],
			["blimp",Vector3(-98,5,348),Vector3(930,153,-250),12],
			["road",Vector3(-365,23,-345),Vector3(-566,0,-344),17]]:
			camera.look_at_from_position(track.to_global(view[1]),track.to_global(view[2]))
			camera.fov = view[3]
			camera.reset_physics_interpolation()
			for i in range(4): await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shot.resize(1104,621,Image.INTERPOLATE_LANCZOS)
			assert(shot.save_jpg("res://tmp/ims_event_"+view[0]+".jpg",.95) == OK)
	main.free()
	quit()
