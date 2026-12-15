extends SceneTree
## Exercise the real menu/session, collision skin, pit route and ordered timing.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func vec(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func run() -> void:
	root.set_meta("roster_selection", {"track_id":"chicagoland","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._on_setup_continue_pressed()
	check(menu.selected_track_name.contains("Chicagoland"), "Chicagoland is selectable")
	for name in ["Practice", "Qualifying", "Race", "PrivateTesting"]:
		check(not menu.session_board.get_node(name).disabled, name+" available in Race Weekend")
	menu.free()
	root.set_meta("roster_selection", {"track_id":"chicagoland","session_mode":"private_testing","file":"res://missing_roster.json","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	var original_environment: Environment = main.get_node("WorldEnvironment").environment
	var original_sun_energy: float = main.get_node("Sun").light_energy
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Private Testing starts solo")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	for i in range(3): check(not panel.session_choice.is_item_disabled(i), "Restart AI mode available")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/chicagoland/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	for path in ["MainFrontstretch/Seats","TurnOneWing/Seats","TurnFourWing/Seats","CentralPressBox/Glass","Paddock/Roof","CatchFencing/Wire","Infield/Grass","GrassBanks/Grass","Camping/White","OuterGrounds/Water","GrandstandFixtures/Steel","DistantTrees"]:
		check(track.has_node("Scenery/"+path),"Scenery built: "+path)
	if not failures.is_empty():
		for failure in failures: push_error(failure)
		main.free()
		quit(1)
		return
	check(not track.has_node("Scenery/TrackLighting"),"Post-2008 track floodlights absent")
	check(track.find_children("RaceCrowd*","MultiMeshInstance3D",true,false).is_empty(),"No grandstand crowd in private testing")
	check(not track.has_node("Scenery/StartFinish/Flagstand/Officials"),"No race starter in private testing")
	check_campsites(track)
	for profile in track.get_node("Scenery/GrassBanks").get_meta("validation_profiles",[]):
		check(profile[1].y-profile[0].y > 5.0,"Backstretch camping ridge rises above verge")
		for point in profile:
			var p: Vector3 = track.to_global(point)
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*20,p-Vector3.UP*10,1))
			check(not hit.is_empty(),"Bank collision present")
			if not hit.is_empty(): check(absf(hit.position.y-p.y)<0.2,"Bank collision matches mesh")
	check(main.get_node("WorldEnvironment").environment != original_environment,"Track environment isolated")
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/chicagoland/banking.json"))
	for i in range(0, banking.samples.size()-1, 7):
		var sample: Dictionary = banking.samples[i]
		# From Turn 2 to Turn 3 the grass and its service crossings follow
		# the local apron. The narrowest gap to the inner wall is about 31 m.
		if sample.distance_m >= 850 and sample.distance_m <= 1550:
			var edge := vec(sample.inner)
			var inward := edge-vec(sample.outer)
			inward.y = 0
			inward = inward.normalized()
			for offset in [2, 10, 18, 26, 30]:
				var p := track.to_global(edge+inward*(7.5+offset))
				var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*5,p-Vector3.UP*5,1))
				check(not hit.is_empty() and absf(hit.position.y-p.y)<.12,
					"Backstretch runoff differs from apron at %.1f m, %d m onto grass" % [sample.distance_m,offset])
		for band in sample.bands:
			var outer := vec(band.outer)
			var inner := vec(band.inner)
			var measured: Array[Vector3] = []
			# Stay clear of the outer wall and use the road interior on both sides.
			for fraction in [.12, .88]:
				var p := track.to_global(outer.lerp(inner, fraction))
				var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*8, p-Vector3.UP*2, 1))
				check(not hit.is_empty(), "Banking collision missing")
				if not hit.is_empty(): measured.append(hit.position)
			if measured.size() == 2:
				var across := measured[1]-measured[0]
				var angle := rad_to_deg(atan2(-across.y, Vector2(across.x,across.z).length()))
				check(absf(angle-float(band.banking_deg)) < .08, "Collision bank differs from DAT at "+str(sample.distance_m))
	# Verify actual collision triangles across the whole circuit and pit route.
	for key in ["reference_path", "pit_path"]:
		for i in range(0, reference[key].size(), 4):
			var p: Vector3 = track.to_global(vec(reference[key][i]))
			var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP*8, p-Vector3.UP*2, 1)
			var hit := root.world_3d.direct_space_state.intersect_ray(query)
			check(not hit.is_empty(), key+": missing collision "+str(i))
			if not hit.is_empty():
				check(absf(hit.position.y-p.y) < .08, key+": road height mismatch "+str(i))
	var timing = main.lap_timing
	check(timing.entries.size() == 1, "Player-only timing")
	var entry: Dictionary = timing.entries[0]
	entry.previous = vec(reference.reference_path[-2])
	for i in range(reference.reference_path.size()):
		timing.sample(entry, vec(reference.reference_path[i]), float(i)*.05, float(i+1)*.05)
	check(entry.laps == 1 and entry.best > 0, "Ordered circuit traversal completes timed lap")
	main.player_state.request_departure()
	check(main.player_state.pit_stall_state != main.player_state.StallState.STOPPED, "Pit departure permitted")
	var event := InputEventKey.new()
	event.keycode = KEY_R
	event.pressed = true
	main._unhandled_input(event)
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Reset returns to stall")
	main.remove_child(track)
	check(main.get_node("WorldEnvironment").environment == original_environment,"Shared environment restored")
	check(is_equal_approx(main.get_node("Sun").light_energy,original_sun_energy),"Shared sunlight restored")
	track.free()
	main.free()
	await check_race()
	for failure in failures: push_error(failure)
	print("CHICAGOLAND VALIDATION: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)

func check_campsites(track: Node3D) -> void:
	var infield := 0
	var ridge := 0
	var space := root.world_3d.direct_space_state
	const models = preload("res://content/tracks/mile_oval/camping/rvs.gd")
	for key in models.MODEL_NAMES:
		var batch := track.get_node("Scenery/Weekend/"+key) as MultiMeshInstance3D
		var bounds := batch.multimesh.mesh.get_aabb()
		var placements: Array = batch.get_meta("placements")
		check(placements.size()==batch.multimesh.instance_count, "All campsites included in "+key)
		for i in placements.size():
			var pose: Transform3D = placements[i]
			var inside := pose.origin.y < 1.0
			if inside: infield += 1
			else: ridge += 1
			for x in [bounds.position.x,bounds.end.x]:
				for z in [bounds.position.z,bounds.end.z]:
					var p := batch.to_global(pose*Vector3(x,0,z))
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*6,p-Vector3.UP*6,1))
					var expected := "Scenery/Infield/Grass" if inside else "Scenery/GrassBanks/Grass"
					check(not hit.is_empty() and hit.collider.get_parent() == track.get_node(expected)
						and absf(hit.position.y-p.y)<.2, "%s %d footprint is off its campsite at %s" % [key,i,p])
	check(infield >= 60 and ridge >= 50, "Both camping areas populated")
	print("Campsites checked: ",infield," infield, ",ridge," on ridge")

func check_race() -> void:
	root.set_meta("roster_selection",{"track_id":"chicagoland","session_mode":"race",
		"file":"res://content/rosters/irl_2001_chicagoland/manifest.json","seed":42,
		"incident_mode":"off","race_laps":10,"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	var track = main.get_node("MileOval")
	check_campsites(track)
	var tower = track.get_node("Scenery/ScoringPylon")
	var starter = track.get_node("Scenery/StartFinish/Flagstand/Officials")
	var spectators := 0
	for batch in track.find_children("RaceCrowd*","MultiMeshInstance3D",true,false):
		spectators += batch.multimesh.instance_count
	check(spectators>25000,"Race crowd includes upper sections")
	check(tower._caption=="GRID" and tower._faces.size()==4, "Formation order on all four faces")
	check(starter.flag=="yellow","Formation flag")
	main.session.show_green()
	check(starter.flag=="green" and starter.cloth.visible,"Green flag shown")
	var leader: Dictionary = main.lap_timing.entries[-1]
	leader.laps = 2
	tower._refresh()
	check(tower._caption=="LAP  003","Leader lap on pylon")
	for face in tower._faces:
		check(face.numbers[0].text==str(leader.car.get_meta("roster_entry").number),"Live leader on pylon")
	track._process(6.1)
	check(starter.flag=="" and not starter.cloth.visible,"Green flag put away")
	var control = main.session.race_control
	check(control.call_caution("Starter test") and starter.flag=="yellow","Caution flag")
	control.phase = control.Phase.GREEN
	control.green_flag.emit()
	check(starter.flag=="green","Restart flag")
	track._process(6.1)
	leader.laps = 9
	track._process(.1)
	check(starter.flag=="white","Final lap flag")
	main.session.show_checkered(main.lap_timing.clock)
	check(starter.flag=="checkered","Chequered flag")
	main.queue_free()
	await process_frame
	# Allow the just-triggered race audio to release its playback objects even
	# when headless frames run much faster than the audio thread.
	await create_timer(.1).timeout
