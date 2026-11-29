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
	root.set_meta("roster_selection", {"track_id":"pikes_peak","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._on_setup_continue_pressed()
	check(menu.selected_track_name.contains("Pikes Peak"), "Pikes Peak is selectable")
	for name in ["Practice", "Qualifying", "Race"]:
		check(not menu.weekend_screen.get_node("Panel/Margin/Layout/"+name).disabled, name+" enabled with AI")
	check(not menu.weekend_screen.get_node("Panel/Margin/Layout/PrivateTesting").disabled, "Solo testing available")
	menu.free()
	# Solo testing remains available with all AI session modes enabled.
	root.set_meta("roster_selection", {"track_id":"pikes_peak","session_mode":"private_testing","file":"res://missing_roster.json","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	var original_environment: Environment = main.get_node("WorldEnvironment").environment
	var original_sun_energy: float = main.get_node("Sun").light_energy
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Solo testing stays player-only")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	check(main.track_data.pit_boxes.size() == 22, "Twenty-two configured pit stalls")
	var stations: Node3D = main.get_node("MileOval/PitStations")
	check(stations.stations.size() == 22, "Twenty-two canopy stations")
	for i in range(main.track_data.pit_boxes.size()):
		var position: Vector3 = main.track_data.pit_box_transform(i).origin
		check(main.track_data.contains_pit_lane(position), "Stall inside pit area: "+str(i+1))
		check(stations.stations[i].has_node("FabricRoof"), "Canopy roof: "+str(i+1))
		check(absf(position.z-127.0) < .001, "Stall moved 3 m infield")
		check(absf(stations.stations[i].position.z-(position.z-6.2)) < .001, "Canopy follows relocated stall")
		check(stations.stations[i].position.z+1.8 < 123.15, "Canopy stays behind pit wall")
		if i > 0:
			check(absf(position.x-main.track_data.pit_box_transform(i-1).origin.x-8.0) < .01, "Stalls spaced 8 m apart")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	for i in range(3): check(not panel.session_choice.is_item_disabled(i), "Restart AI mode enabled")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/pikes_peak/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	check(track.has_node("Scenery/MainGrandstand/Seats"), "Grandstand scenery built")
	check(track.has_node("Scenery/CatchFencing/Wire"), "Catch fence built")
	check(track.has_node("Scenery/Infield/Prairie"), "Graded infield built")
	check(not track.has_node("Scenery/TrackLighting"), "Floodlights removed")
	check(track.has_node("Scenery/FrontstretchSpeakers/Horn"), "Paired horn speakers built")
	check(track.has_node("Scenery/FinishWallLettering"), "Finish wall lettering built")
	for surface in ["RacingSurface", "Apron", "PitRoad", "InnerWall", "OuterWall", "PitVergeFront"]:
		check(track.get_node(surface).mesh.surface_get_material(0) is ShaderMaterial, surface+" uses textured material")
	for name in ["PitVergeEntryTriangle", "PitVergeEntry", "PitVergeExit"]:
		check(track.has_node(name), name+" built")
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/pikes_peak/geometry.json"))
	for strip in geometry.strips:
		if strip.name not in ["PitRoad", "InnerWall"]: continue
		# Check both pavement boundaries and both wall faces, including merges.
		for side in [0,1]:
			for i in range(1,strip.rows.size()-1):
				var a := vec(strip.rows[i-1][side])
				var b := vec(strip.rows[i][side])
				var c := vec(strip.rows[i+1][side])
				var u := Vector2(b.x-a.x,b.z-a.z)
				var v := Vector2(c.x-b.x,c.z-b.z)
				check(absf(u.angle_to(v)) < deg_to_rad(3.0), str(strip.name)+": smooth boundary at "+str(i))
		if strip.name != "PitRoad": continue
		check(vec(strip.rows[0][0]).distance_to(vec(strip.rows[0][1])) < .001, "Entry tapers to apron")
		check(vec(strip.rows[-1][0]).distance_to(vec(strip.rows[-1][1])) < .001, "Exit tapers to apron")
		for i in range(4,strip.rows.size()-4,4):
			var outer := vec(strip.rows[i][0])
			var inner := vec(strip.rows[i][1])
			var width := outer.distance_to(inner)
			if absf(outer.x) < 85.0 and outer.z > 130.0:
				check(absf(width-13.0) < .001, "Straight pit pavement is 13 m wide")
				check(absf(inner.z-124.0) < .001, "Inner pavement moved 3 m infield")
			if width < 4.0: continue
			# Exercise actual collision on the added infield pavement, away from
			# the old driving line and from the adjacent grass/inner wall.
			var p := track.to_global(inner.move_toward(outer,.7))
			var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP*3,p-Vector3.UP,1)
			query.exclude = [main.player.get_rid()]
			var hit := root.world_3d.direct_space_state.intersect_ray(query)
			check(not hit.is_empty() and hit.collider.get_parent().name == "PitRoad", "Widened pavement collision at "+str(i))
	check(track.has_node("InnerWall"), "Inner collision wall built")
	for strip in geometry.strips:
		if strip.name != "InnerWall": continue
		check(strip.rows[0] == strip.rows[-1], "Inner wall closes around the infield")
		var low := INF
		var high := 0.0
		for row in strip.rows:
			var height: float = float(row[3][1])-float(row[0][1])-.1
			low = minf(low,height)
			high = maxf(high,height)
		check(absf(low-.6) < .001 and absf(high-1.2) < .001, "Pit wall is half the circuit wall height")
		for i in range(0,strip.rows.size()-1,40):
			var row: Array = strip.rows[i]
			var next_row: Array = strip.rows[i+1]
			var p := (vec(row[0])+vec(next_row[0]))*.5+Vector3.UP*.4
			var across := (vec(row[1])-vec(row[0])).normalized()
			var query := PhysicsRayQueryParameters3D.create(track.to_global(p-across*1.5),track.to_global(p+across*1.5),1)
			query.exclude = [main.player.get_rid()]
			var hit := root.world_3d.direct_space_state.intersect_ray(query)
			check(not hit.is_empty() and hit.collider.get_parent().name == "InnerWall", "Inner wall collision at "+str(i))
	for strip in geometry.strips:
		if strip.name in ["PitVergeEntryTriangle", "PitVergeEntry", "PitVergeExit"]:
			var middle: Array = strip.rows[strip.rows.size()/2]
			var a := vec(middle[0])
			var b := vec(middle[1])
			check(a.distance_to(b) > (1.0 if strip.name == "PitVergeEntryTriangle" else 5.0), str(strip.name)+" separates the road from the apron")
			var p := track.to_global((a+b)*.5)
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*4,p-Vector3.UP*2,1))
			check(not hit.is_empty() and hit.collider.get_parent().name == strip.name, str(strip.name)+" has ground collision")
	check(main.get_node("WorldEnvironment").environment != original_environment, "Track uses its own environment")
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/pikes_peak/banking.json"))
	for i in range(0, banking.samples.size()-1, 7):
		var sample: Dictionary = banking.samples[i]
		var outer := vec(sample.outer)
		var inner := vec(sample.inner)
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
			check(absf(angle-float(sample.banking_deg)) < .08, "Collision bank differs from DAT at "+str(sample.distance_m))
	# Verify actual collision triangles across the whole circuit and pit route.
	for key in ["reference_path", "pit_path"]:
		for i in range(0, reference[key].size(), 4):
			var p: Vector3 = track.to_global(vec(reference[key][i]))
			var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP*8, p-Vector3.UP*2, 1)
			query.exclude = [main.player.get_rid()]
			var hit := root.world_3d.direct_space_state.intersect_ray(query)
			check(not hit.is_empty(), key+": missing collision "+str(i))
			if not hit.is_empty():
				check(absf(hit.position.y-p.y) < .08, key+": road height mismatch "+str(i)+" hit="+str(hit.collider)+" height="+str(hit.position.y)+" expected="+str(p.y))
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
	check(main.get_node("WorldEnvironment").environment == original_environment, "Track removal restores shared environment")
	check(is_equal_approx(main.get_node("Sun").light_energy,original_sun_energy), "Track removal restores sunlight")
	track.free()
	main.free()
	for failure in failures: push_error(failure)
	print("PIKES PEAK VALIDATION: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
