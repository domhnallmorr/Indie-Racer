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
	root.set_meta("roster_selection", {"track_id":"gateway","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._populate_tracks("gateway")
	menu._show_screen(menu.Screen.WEEKEND)
	check(menu.selected_track_name.contains("Gateway"), "Gateway is selectable")
	for name in ["Practice", "Qualifying", "Race", "PrivateTesting"]:
		check(not menu.session_board.get_node(name).disabled, name + " available for Gateway")
	menu.free()
	root.set_meta("roster_selection", {"track_id":"gateway","session_mode":"private_testing","file":"res://missing_roster.json","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	var original_environment: Environment = main.get_node("WorldEnvironment").environment
	var original_sun_energy: float = main.get_node("Sun").light_energy
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Private Testing loads without a roster")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	check(panel.session_choice.selected == 3, "Private Testing selected in restart menu")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/gateway/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	check(track.has_node("Scenery/StartFinish/FlagStand"), "Flag stand in Private Testing")
	check(track.get_node("PitStations").shelter_count == 1, "Player's assigned shelter in Private Testing")
	check(track.find_children("RaceCrowd*", "MultiMeshInstance3D", true, false).is_empty(), "Grandstands empty in Private Testing")
	for path in ["MainFrontstretch/Seats","TurnOneGrandstand/Seats","TurnTwoGrandstand/Seats","MainPressBox/Glass","TurnOneTwoSuites/Glass","Paddock/GarageRoof","CatchFencing/Wire","Infield/Grass","PerimeterVerge/Grass","AdjacentDragStrip/Seats","IndustrialSurroundings/Cream","InfieldCamping/White","DistantTrees"]:
		check(track.has_node("Scenery/"+path),"Scenery built: "+path)
	if not failures.is_empty():
		for failure in failures: push_error(failure)
		main.free()
		quit(1)
		return
	check(track.get_node("Scenery/TurnTwoGrandstand").get_meta("period") == "early_2000s","Original turn-two seating present")
	for profile in track.get_node("Scenery/PerimeterVerge").get_meta("validation_profiles",[]):
		check(is_equal_approx(profile[-1].y,-0.18),"Verge returns to flat floodplain")
		for point in profile:
			var p: Vector3 = track.to_global(point)
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*10,p-Vector3.UP*2,1))
			check(not hit.is_empty(),"Verge collision present")
			if not hit.is_empty(): check(absf(hit.position.y-p.y)<0.15,"Verge collision matches mesh")
	check(main.get_node("WorldEnvironment").environment != original_environment,"Track environment isolated")
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/gateway/banking.json"))
	for i in range(0, banking.samples.size()-1, 7):
		var sample: Dictionary = banking.samples[i]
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
	check_race_scenery()
	for failure in failures: push_error(failure)
	print("GATEWAY VALIDATION: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)

func check_race_scenery() -> void:
	root.set_meta("roster_selection", {"track_id":"gateway", "session_mode":"race", "race_laps":10,
		"file":"res://content/rosters/irl_2001_gateway/manifest.json", "seed":42,
		"incident_mode":"off", "player_telemetry":false, "ai_telemetry":false})
	var race = load("res://game/main/main.tscn").instantiate()
	race.get_node("SpotterAudio").enabled = false
	var environment: WorldEnvironment = race.get_node("WorldEnvironment")
	var sun: DirectionalLight3D = race.get_node("Sun")
	var original_sun_colour := sun.light_color
	root.add_child(race)
	var track: Node3D = race.get_node("MileOval")
	check(race.ai_cars.size() == 23, "2001 race field spawns")
	var stations := track.get_node("PitStations")
	check(stations.find_children("*", "Label3D", true, false).is_empty(), "Shelters have no stall numbers")
	check(stations.shelter_count == race.ai_cars.size() + 1, "A shelter for each occupied pit stall")
	check(not track.find_children("RaceCrowd*", "MultiMeshInstance3D", true, false).is_empty(), "Race crowds appear")
	var sky := environment.environment.sky.sky_material as ShaderMaterial
	check(sky.get_shader_parameter("night") == 0.0, "Race starts in daylight")
	race.session.show_green()
	race.lap_timing.clock = 190.0
	track._process(0.0)
	var dusk: float = sky.get_shader_parameter("night")
	check(dusk > 0.0 and dusk < 1.0, "Race transitions through dusk")
	race.lap_timing.clock = 290.0
	track._process(0.0)
	var lighting := track.get_node("Scenery/TrackLighting/FloodlightBanks")
	check(sky.get_shader_parameter("night") == 1.0 and sun.light_energy == 0.0, "Race reaches night")
	check(lighting.get_child(0).visible and lighting.lamp_faces.emission_energy_multiplier > 0.0, "Floodlights operate at night")
	race.remove_child(track)
	check(sun.light_color == original_sun_colour, "Sun colour restored when leaving a night race")
	track.free()
	race.free()
