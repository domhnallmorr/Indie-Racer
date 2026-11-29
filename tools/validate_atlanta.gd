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
	root.set_meta("roster_selection", {"track_id":"atlanta","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._on_setup_continue_pressed()
	check(menu.selected_track_name.contains("Atlanta"), "Atlanta is selectable")
	for name in ["Practice", "Qualifying", "Race"]:
		check(not menu.weekend_screen.get_node("Panel/Margin/Layout/"+name).disabled, name+" available with AI")
	check(not menu.weekend_screen.get_node("Panel/Margin/Layout/PrivateTesting").disabled, "Solo testing available")
	menu.free()
	# Private testing remains solo after AI is enabled.
	root.set_meta("roster_selection", {"track_id":"atlanta","session_mode":"private_testing","file":"res://content/rosters/icr2_test/manifest.json","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Private testing stays solo")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	var configured_grip: float = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/session.json")).get("grip_multiplier",1.0)
	check(is_equal_approx(main.track_data.grip_multiplier,configured_grip), "Atlanta track grip loads")
	check(is_equal_approx(main.player._surface_grip(),configured_grip), "Atlanta multiplier reaches player tyre-force input")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	for i in range(3): check(not panel.session_choice.is_item_disabled(i), "Restart AI modes available")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	for branch in ["InfieldSurfaces","InfieldBuildings","TimingTowers"]:
		check(track.has_node(branch), "Infield scenery exists: "+branch)
		if track.has_node(branch): check(track.get_node(branch).get_child_count()>0, "Infield scenery builds: "+branch)
	check(track.get_node("TimingTowers").tower_positions.size() == 2, "Timing towers mark pit entry and exit")
	check(main.track_data.pit_boxes.size() == 28, "Atlanta has 28 pit stalls")
	var stations = track.get_node("PitStations").stations
	check(stations.size() == 28, "Each pit stall has a team canopy")
	for box in main.track_data.pit_boxes:
		check(main.track_data.contains_pit_lane(vec(box.position)), "Every stall is inside pit area")
	for station in stations:
		check(station.has_node("FabricRoof"), "Pit station builds shared canopy")
	check(track.has_node("InnerWall"), "Backstraight inner wall exists")
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/geometry.json"))
	for strip in geometry.strips:
		if strip.name not in ["InnerWall","InnerPitWall"]: continue
		for i in [strip.rows.size()/4,strip.rows.size()/2,strip.rows.size()*3/4]:
			var base := vec(strip.rows[i][0])
			var toward_road := (base-vec(strip.rows[i][1])).normalized()
			var p := track.to_global(base+Vector3.UP*.6+toward_road*2)
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p,p-toward_road*4,1))
			check(not hit.is_empty(), "Backstraight inner wall blocks lateral travel")
			if not hit.is_empty(): check(hit.collider.get_parent().name == strip.name, "Inner wall collision is separate from apron")
	check(track.has_node("PitGrassVerge"), "Grass separates pits from apron")
	var pit_path: Array = reference.pit_path
	var straight_z := float(pit_path[pit_path.size()/2][2])
	for i in range(65, pit_path.size()-65):
		check(absf(float(pit_path[i][2])-straight_z)<.001, "Central pit road is straight")
	# Probe the middle of the verge, well clear of pavement on either side.
	var verge_point := track.to_global(Vector3(0,0,straight_z+25))
	var verge_hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(verge_point+Vector3.UP*8,verge_point-Vector3.UP,1))
	check(not verge_hit.is_empty(), "Grass verge has collision")
	if not verge_hit.is_empty():
		check(verge_hit.collider.get_parent().name == "PitGrassVerge", "Verge is grass rather than overlapping pit asphalt")
	for branch in ["MainGrandstand","OuterCatchFence","TurnThreeGrandstand","BackstretchGrandstand"]:
		check(track.has_node(branch),"Missing scenery: "+branch)
		if track.has_node(branch): check(track.get_node(branch).get_child_count()>0,"Scenery failed to build: "+branch)
	# Both exposed bank ends must have a sloping surface above the flat ground.
	for x in [-260.0,260.0]:
		var point := track.to_global(Vector3(x,0,-313))
		var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*40,point-Vector3.UP,1))
		check(not hit.is_empty(),"Backstretch grass bank end has collision")
		if not hit.is_empty():
			check(hit.position.y>6 and hit.position.y<18 and hit.normal.y>.5,"Backstretch bank tapers above ground at both ends")
	var suites = track.get_node_or_null("MainGrandstand/TurnFourSuites")
	var lights = track.get_node_or_null("Floodlights")
	check(lights != null, "Circuit floodlights exist")
	if lights != null:
		var bank_lights := 0
		var roof_lights := 0
		var backstraight_lights := 0
		for mount in lights.mounts:
			check(mount.head.y > mount.base.y, "Floodlight head is above mount")
			if mount.kind == "roof": roof_lights += 1
			if mount.kind == "bank":
				bank_lights += 1
				var p: Vector3 = track.to_global(mount.base)
				var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP,1))
				check(not hit.is_empty(), "Bank floodlight base rests on turf")
				if not hit.is_empty(): check(absf(hit.position.y-p.y)<.05, "Bank floodlight follows crest height")
			if mount.kind == "ground" and mount.base.z < -240 and absf(mount.base.x)<230:
				backstraight_lights += 1
				check(mount.base.z > -277, "Backstraight poles are in front of grandstand")
		check(bank_lights == 6, "Six floodlights follow new grass bank")
		check(roof_lights >= 25, "Roof fixtures cover the other grandstands")
		check(backstraight_lights >= 12, "Backstraight floodlights cover the stand frontage")
	var front_bank = track.get_node_or_null("MainGrandstand/FrontstretchGrassBank")
	check(front_bank != null, "Main grandstand continues into a grass bank")
	if front_bank != null:
		var crest: Array = front_bank.crest_points
		check(crest.size() == 91, "Grass bank spans 180 m in 2 m samples")
		for i in range(1,crest.size()):
			check(crest[i].y < crest[i-1].y, "Grass bank tapers continuously")
			var offset: Vector3 = (crest[i]-front_bank.wall_points[i])*Vector3(1,0,1)
			var previous_offset: Vector3 = (crest[i-1]-front_bank.wall_points[i-1])*Vector3(1,0,1)
			check(offset.length()<previous_offset.length(), "Grass bank moves closer to track as it tapers")
		check(absf(crest[-1].y+.16)<.001, "Grass bank ends at ground level")
		for i in [0,30,60]:
			var p: Vector3 = track.to_global(crest[i])
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP*2,1))
			check(not hit.is_empty(), "Frontstretch bank has collision")
			if not hit.is_empty(): check(absf(hit.position.y-p.y)<.1, "Frontstretch bank collision matches crest")
	check(suites != null,"Turn 4 suites exist")
	if suites != null:
		check(suites.find_children("*","MeshInstance3D",false,false).size() >= 8,"Turn 4 suite and bleacher meshes build")
	var weights := Array(track._corner_weights)
	# The asphalt shader reaches full corner rubber at a curvature weight of .8.
	check(weights.min()<.1 and weights.max()>.8,"Road wear distinguishes straight and corners")
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/banking.json"))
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
	print("ATLANTA VALIDATION: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
