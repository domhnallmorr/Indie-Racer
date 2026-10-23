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
	root.set_meta("roster_selection", {"track_id":"homestead","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._on_setup_continue_pressed()
	check(menu.selected_track_name.contains("Homestead"), "Homestead is selectable")
	for name in ["Practice", "Qualifying", "Race"]:
		check(menu.weekend_screen.get_node("Panel/Margin/Layout/"+name).disabled, name+" disabled until AI exists")
	check(not menu.weekend_screen.get_node("Panel/Margin/Layout/PrivateTesting").disabled, "Solo testing available")
	menu.free()
	# A stale/externally requested race must also safely become a solo session.
	root.set_meta("roster_selection", {"track_id":"homestead","session_mode":"race","file":"res://missing_roster.json","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Unsupported session falls back to solo")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	for i in range(3): check(panel.session_choice.is_item_disabled(i), "Restart AI mode disabled")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	# Catch partial _ready failures that otherwise leave the road test passing.
	for branch in ["MainGrandstand","OuterCatchFence","HomesteadInfield","BackstretchPalms","FrontstretchPitWall"]:
		check(track.has_node(branch), "Scenery missing: "+branch)
		if track.has_node(branch):
			check(track.get_node(branch).get_child_count() > 0,"Scenery not built: "+branch)
	if track.has_node("BackstretchPalms"):
		check(int(track.get_node("BackstretchPalms").get_meta("tree_count",0)) >= 50,"Backstretch palm row populated")
	if track.has_node("OuterCatchFence"):
		var fence = track.get_node("OuterCatchFence")
		check(fence._point(0,0).distance_to(fence._point(fence._length,0)) < .01,"Fence closes on wall")
	var corner_weights := Array(track._corner_weights)
	if track.has_node("FrontstretchPitWall"):
		var wall = track.get_node("FrontstretchPitWall")
		for i in range(0,wall.track_faces.size(),15):
			var face: Vector3 = wall.track_faces[i]
			var outer: Vector3 = wall.outer_points[i]
			check(absf(Vector2(face.x-outer.x,face.z-outer.z).length()-30) < .01,"Pit wall 30 m inward from outer wall")
			var inward := Vector3(face.x-outer.x,0,face.z-outer.z).normalized()
			var center := face+inward*.225+Vector3.RIGHT*.2
			var query := PhysicsRayQueryParameters3D.create(center+Vector3(0,3,0),center-Vector3(0,1,0),1)
			var hit := root.world_3d.direct_space_state.intersect_ray(query)
			check(not hit.is_empty() and hit.position.y > 1.3,"Pit wall has collision")
			for point in reference.pit_path:
				var p := vec(point)
				check(Vector2(p.x-face.x,p.z-face.z).length() > 6,"Pit route clears separator wall")
	check(corner_weights.max() > .9 and corner_weights.min() < .1,"Rubber distinguishes turns from straights")
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/banking.json"))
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
	print("HOMESTEAD VALIDATION: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
