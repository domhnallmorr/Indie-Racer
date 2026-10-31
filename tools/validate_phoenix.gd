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
		check(not menu.weekend_screen.get_node("Panel/Margin/Layout/"+name).disabled, name+" available with Phoenix AI")
	check(not menu.weekend_screen.get_node("Panel/Margin/Layout/PrivateTesting").disabled, "Solo testing available")
	menu.free()
	# Solo testing still works independently of all opponent data.
	root.set_meta("roster_selection", {"track_id":"phoenix","session_mode":"private_testing","file":"res://missing_roster.json","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Private testing remains solo")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	check(main.player.sim.suspension.profile_id == "indy_icr2_setup_suspension_v9", "Current suspension profile loaded")
	check(main.player._suspension_owns_support() and main.player.can_adjust_live_bars(), "Phoenix enables wheel travel and live bars by default")
	check(main.player.sim.suspension.has_support() and main.player.sim.suspension.road_present.count(1) == 4, "Four-wheel suspension support at Phoenix pit stall")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	for i in range(3): check(not panel.session_choice.is_item_disabled(i), "Restart AI mode available")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/geometry.json"))
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/session.json"))
	var equipment = track.get_node("PitStations")
	check(session.pit_boxes.size() == 28 and equipment.stations.size() == 28,"28 assigned stalls and canopy workstations")
	check(equipment.get_node("TyreStacks").multimesh.instance_count == 168,"Two stacks of three tyres per stall")
	var box_ids: Dictionary = {}
	for i in range(session.pit_boxes.size()):
		var box: Dictionary = session.pit_boxes[i]
		check(not box_ids.has(box.id),"Unique pit stall identifier")
		box_ids[box.id] = true
		var p := vec(box.position)
		check(main.track_data.contains_pit_lane(p),"Stall "+str(i+1)+" is in pit area")
		check(Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),PackedVector2Array(session.pit_speed_zone.polygon_xz.map(func(v): return Vector2(v[0],v[1])))),"Stall is inside pit speed zone")
		if i > 0:
			check(absf(float(session.pit_boxes[i-1].station_m)-float(box.station_m)-10.5)<.001,"Stalls maintain 10.5 m station spacing")
			var separation := Vector2(p.x,p.z).distance_to(Vector2(session.pit_boxes[i-1].position[0],session.pit_boxes[i-1].position[2]))
			check(separation>10.4 and separation<10.52,"Stalls retain clearance through slight exit bend")
		var basis := Basis(Vector3.UP,deg_to_rad(float(box.heading_deg)))
		for x in [-.9,.9]:
			for z in [-1.6,1.6]:
				var wheel := track.to_global(p+basis*Vector3(x,0,z))
				var wheel_ray := PhysicsRayQueryParameters3D.create(wheel+Vector3.UP,wheel-Vector3.UP,1)
				wheel_ray.exclude = [main.player.get_rid()]
				var hit := root.world_3d.direct_space_state.intersect_ray(wheel_ray)
				check(not hit.is_empty() and absf(hit.position.y-wheel.y)<.1,"Four-wheel pavement support at stall "+str(i+1))
	# The rear boundary must be collinear throughout the occupied straight.
	var boundary: Array = geometry.pit_inner_boundary
	var straight: Array[Vector3] = []
	for p in boundary:
		if p[0] > -70 and p[0] < 170 and p[2] > 100: straight.append(vec(p))
	check(straight.size()>50,"Rear wall straight samples exist")
	if straight.size()>2:
		var a := Vector2(straight[0].x,straight[0].z)
		var direction := (Vector2(straight[-1].x,straight[-1].z)-a).normalized()
		for p in straight: check(absf((Vector2(p.x,p.z)-a).cross(direction))<.01,"No halfway kink in pit rear wall")
	for strip in geometry.strips:
		if strip.name not in ["Apron", "PitRoad", "PitOutGrass", "PitOutPaved", "PitOutInfieldGrass"]: continue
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
	var scenery: Node3D = track.get_node("InfieldAndFence")
	check(scenery.has_node("PitWall"), "Frontstraight pit wall exists")
	check(absf(float(geometry.pit_out_2001.separator_start_m)-scenery.PIT_WALL_END)<0.001,"Grass starts at the extended pit wall end")
	var paved_rows: Array = []
	var grass_rows: Array = []
	for strip in geometry.strips:
		if strip.name == "PitOutPaved": paved_rows = strip.rows
		if strip.name == "PitOutGrass": grass_rows = strip.rows
	check(not paved_rows.is_empty() and not grass_rows.is_empty() and paved_rows[-1] == grass_rows[0],"Pit-straight paving joins the grass without a gap")
	var entry_paving: MeshInstance3D = scenery.get_node("Turn4PitEntryPaving")
	var faces := entry_paving.mesh.get_faces()
	for i in range(0,faces.size(),15):
		if (faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).length_squared()<0.001: continue
		var p := entry_paving.to_global((faces[i]+faces[i+1]+faces[i+2])/3.0)
		var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP,1))
		check(not hit.is_empty() and absf(hit.position.y-p.y)<0.08,"Reprofiled Turn 4 paving has continuous support")
	for station in [1451.0,1500.0,0.0,80.0,159.0,189.0]:
		var p: Vector3 = track.to_global(scenery._pit_wall_point(apron_rows,station))
		var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP,1))
		check(not hit.is_empty() and hit.collider.get_parent().name == "PitWall", "Pit wall top collision at "+str(station))
		if not hit.is_empty(): check(absf(hit.position.y-p.y-1.05)<0.03,"Pit wall follows pavement elevation")
		var tangent: Vector3 = track.to_global(scenery._pit_wall_point(apron_rows,station+1.0))-p
		var across := Vector3(-tangent.z,0,tangent.x).normalized()*2.0
		for side in [-1.0,1.0]:
			var side_hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*0.5+across*side,p+Vector3.UP*0.5-across*side,1))
			check(not side_hit.is_empty() and side_hit.collider.get_parent().name == "PitWall","Pit wall collides from both sides")
	for station in [1447.0,193.0]:
		var p: Vector3 = track.to_global(scenery._pit_wall_point(apron_rows,station))
		var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP,1))
		check(hit.is_empty() or hit.collider.get_parent().name != "PitWall","Pit wall ends leave access open")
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
