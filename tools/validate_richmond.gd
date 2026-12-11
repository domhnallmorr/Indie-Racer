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
	root.set_meta("roster_selection", {"track_id":"richmond","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._on_setup_continue_pressed()
	check(menu.selected_track_name.contains("Richmond"), "Richmond is selectable")
	for name in ["Practice", "Qualifying", "Race"]:
		check(not menu.weekend_screen.get_node("Panel/Margin/Layout/"+name).disabled, name+" available with Richmond AI")
	check(not menu.weekend_screen.get_node("Panel/Margin/Layout/PrivateTesting").disabled, "Solo testing available")
	menu.free()
	root.set_meta("roster_selection", {"track_id":"richmond","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	var original_environment: Environment = main.get_node("WorldEnvironment").environment
	var sun: DirectionalLight3D = main.get_node("Sun")
	var original_sun_energy := sun.light_energy
	var original_sun_color := sun.light_color
	var original_sun_rotation := sun.rotation_degrees
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Private testing stays solo")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	for i in range(3): check(not panel.session_choice.is_item_disabled(i), "Restart AI mode available")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	# The full roster must fit the curved frontstretch grid.
	for grid_index in range(main.track_data.pit_boxes.size()):
		var pose:Transform3D=main.track_data.grid_transform(grid_index)
		for x in [-.95,.95]:
			for z in [-2.2,2.2]:
				var p:Vector3=track.to_global(pose.origin+pose.basis*Vector3(x,0,z))
				var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP*8,1))
				check(not hit.is_empty(),"Grid has road support: "+str(grid_index))
				if not hit.is_empty():
					check(hit.collider.get_parent().name=="RacingSurface","Grid stays on racing surface: "+str(grid_index))
					check(hit.position.y<=p.y+.001,"Grid body clears uphill road: "+str(grid_index))
	check(track.has_node("Scenery/Commonwealth/Seats"), "Grandstand scenery built")
	check(track.has_node("Scenery/HenricoBackstretch/Seats"), "Period backstretch stands built")
	check(track.has_node("Scenery/HenricoTower/Seats"), "Period Henrico upper tier built")
	check(track.has_node("Scenery/OldDominionTurnThree/Seats"), "Period turn-three stands built")
	check(track.has_node("Scenery/CatchFencing/Wire"), "Catch fence built")
	check(track.has_node("Scenery/Infield/Grass"), "Graded infield built")
	check(track.has_node("Scenery/StarterStand/Starter"), "Starter stand built")
	check(track.has_node("Scenery/PerimeterServiceRoads/ServicePaving"), "Perimeter road built")
	check(main.get_node("WorldEnvironment").environment != original_environment, "Track uses its own environment")
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/banking.json"))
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
	var crowd_path := "Scenery/Commonwealth/RaceCrowd"
	var sky: ShaderMaterial = main.get_node("WorldEnvironment").environment.sky.sky_material
	check(not track.has_node(crowd_path) and sky.get_shader_parameter("twilight") == 0.0, "Solo uses daylight and empty stands")
	var race = preload("res://game/race/session.gd").new()
	race.start_race(10)
	timing.clock = 0.0
	track.configure_session_lighting(race,timing)
	check(track.has_node(crowd_path) and sky.get_shader_parameter("twilight") == 1.0, "Race formation has crowd and twilight")
	var road = track.get_node("RacingSurface").get_active_material(0)
	check(road.get_shader_parameter("floodlight_intensity") > 0.0, "Oval floodlights are on before green")
	race.show_green()
	timing.clock = 100.0
	track._process(0.0)
	var night_progress: float = sky.get_shader_parameter("night")
	check(night_progress > 0.0 and night_progress < 1.0, "Race time advances the night lighting")
	race.finish_race()
	check(sky.get_shader_parameter("night") == 1.0, "Race finish reaches full night")
	race.free()
	main.remove_child(track)
	check(main.get_node("WorldEnvironment").environment == original_environment, "Track removal restores shared environment")
	check(is_equal_approx(sun.light_energy,original_sun_energy) and sun.light_color == original_sun_color
		and sun.rotation_degrees.is_equal_approx(original_sun_rotation), "Track removal restores sunlight")
	track.free()
	main.free()
	for failure in failures: push_error(failure)
	print("RICHMOND VALIDATION: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
