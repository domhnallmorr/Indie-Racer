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
	root.set_meta("roster_selection", {"track_id":"phoenix","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._on_setup_continue_pressed()
	check(menu.selected_track_name.contains("Phoenix"), "Phoenix is selectable")
	for name in ["Practice", "Qualifying", "Race"]:
		check(menu.weekend_screen.get_node("Panel/Margin/Layout/"+name).disabled, name+" disabled until AI exists")
	check(not menu.weekend_screen.get_node("Panel/Margin/Layout/PrivateTesting").disabled, "Solo testing available")
	menu.free()
	# A stale/externally requested race must also safely become a solo session.
	root.set_meta("roster_selection", {"track_id":"phoenix","session_mode":"race","file":"res://missing_roster.json","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Unsupported session falls back to solo")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	check(main.player.sim.suspension.profile_id == "indy_icr2_setup_suspension_v9", "Current suspension profile loaded")
	check(main.player._suspension_owns_support() and main.player.can_adjust_live_bars(), "Phoenix enables wheel travel and live bars by default")
	check(main.player.sim.suspension.has_support() and main.player.sim.suspension.road_present.count(1) == 4, "Four-wheel suspension support at Phoenix pit stall")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	for i in range(3): check(panel.session_choice.is_item_disabled(i), "Restart AI mode disabled")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/geometry.json"))
	for strip in geometry.strips:
		if strip.name not in ["Apron", "PitRoad", "PitOutGrass", "PitOutInfieldGrass"]: continue
		for i in range(2, strip.rows.size() - 2, 19):
			var row: Array = strip.rows[i]
			var j := int((row.size() - 1) / 2)
			var p := track.to_global(vec(row[j]).lerp(vec(row[j + 1]), 0.5))
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 5, p - Vector3.UP, 1))
			check(not hit.is_empty(), str(strip.name) + ": missing surface support")
			if not hit.is_empty():
				check(absf(hit.position.y - p.y) < 0.08, str(strip.name) + ": raised seam or overlapping surface")
	for visual in ["InteriorWalls", "OutsideCatchFence", "FencePostsAndRails", "InfieldTarmac"]:
		check(track.has_node("InfieldAndFence/" + visual), "Phoenix scenery missing: " + visual)
	var infield_hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		track.to_global(Vector3(0, 10, 0)), track.to_global(Vector3(0, -1, 0)), 1))
	check(not infield_hit.is_empty(), "Infield has drivable collision")
	if not infield_hit.is_empty():
		check(infield_hit.collider.get_parent().name == "InfieldTarmac", "Infield is paved above the desert ground")
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/banking.json"))
	var apron_rows: Array = []
	for strip in geometry.strips:
		if strip.name == "Apron": apron_rows = strip.rows
	for i in range(0, banking.samples.size(), 35):
		var distance := float(banking.samples[i].distance_m)
		if distance < 750.0 or distance > 1300.0: continue
		var edge := vec(apron_rows[i][-1])
		var inward := edge - vec(apron_rows[i][0])
		inward.y = 0.0
		var p := track.to_global(edge + inward.normalized() * 6.5)
		var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 5, p - Vector3.UP, 1))
		check(not hit.is_empty(), "Backstretch grass has collision support")
		if not hit.is_empty():
			check(hit.collider.get_parent().name == "BackstretchGrassVerge", "Backstretch verge replaces the infield paving")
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
	main.free()
	for failure in failures: push_error(failure)
	print("PHOENIX VALIDATION: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
