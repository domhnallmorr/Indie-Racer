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
	var environment: Environment = main.get_node("WorldEnvironment").environment
	check(environment.sky.sky_material is ShaderMaterial, "Atlanta cloud sky is active")
	check(environment.fog_enabled and environment.fog_mode == Environment.FOG_MODE_DEPTH and environment.fog_depth_begin >= 150.0,
		"Distance haze leaves nearby traffic clear")
	for patch in ["WoodedRidges","DistantCanopy"]:
		var scenery := track.get_node_or_null("TurnTreeLine/"+patch) as GeometryInstance3D
		check(scenery != null and scenery.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"Woodland exists outside the shadow pass: "+patch)
	var campers := 0
	# Headless rendering retains instance counts but not MultiMesh transforms.
	var parking: Array = track.get_node("InfieldBuildings").camper_placements()
	var total := 0
	for variant in range(3):
		var batch := track.get_node("InfieldBuildings/TurnEndMotorhomes%d" % variant) as MultiMeshInstance3D
		total += batch.multimesh.instance_count
		for pose: Transform3D in parking[variant]:
			var pos := pose.origin
			check(absf(absf(pos.x)-145.0) <= 54.5 and pos.z >= -128.0 and pos.z <= -51.0,
				"Infield motorhome within parking area")
			campers += 1
	check(campers > 0 and campers < 66,"Infield camping leaves open bays")
	check(total == 40 + campers,"All turn-end and infield motorhomes are instanced")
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
	for wall_name in ["OuterWall","InnerWall","InnerPitWall"]:
		var wall: MeshInstance3D = track.get_node(wall_name)
		var mask: PackedVector2Array = wall.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		var valid := not mask.is_empty()
		# Each row has four quads of six vertices. Only the second faces the track.
		for i in range(mask.size()):
			var facing: bool = wall_name == "OuterWall" and i%24 >= 6 and i%24 < 12
			if (mask[i].y >= 1.0) != facing:
				valid = false
				break
		check(valid,wall_name+" has rubber only on the outer barrier's racing face")
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/geometry.json"))
	var transition: Array = []
	for strip in geometry.strips:
		if strip.name == "Turn4Apron":
			transition = strip.rows
			break
	check(transition.size() > 80, "Turn 4 has an extended bank-to-apron transition")
	for section in transition:
		for i in range(1,section.size()):
			check(section[i][1] <= section[i-1][1]+.00001, "Turn 4 apron never slopes back toward the racing surface")
	if not transition.is_empty():
		var row: Array = transition[transition.size()/2]
		var edge := vec(row[0])
		var across := (vec(row[-1])-edge)*Vector3(1,0,1)
		var normals: Array[Vector3] = []
		for offset in [-.20,.10,.55,1.3,2.1,4.0,8.5]:
			var point := track.to_global(edge+across.normalized()*offset)
			var probe := PhysicsRayQueryParameters3D.create(point+Vector3.UP*2,point-Vector3.UP,1)
			var hit := root.world_3d.direct_space_state.intersect_ray(probe)
			var expected := "RacingSurface" if offset < 0 else "Turn4Apron"
			check(not hit.is_empty() and hit.collider.get_parent().name == expected, "Turn 4 peel-off stays on pavement")
			if not hit.is_empty():
				normals.append(hit.normal)
		if normals.size() == 7:
			check(rad_to_deg(normals[0].angle_to(normals[1])) < 4.0, "Turn 4 apron carries the bank angle across the seam")
			for i in range(3,normals.size()):
				check(normals[i].y > .9999, "Turn 4 driving lane is level beyond the seam")
			var previous := normals[0]
			for sample in range(120):
				var point := track.to_global(edge+across.normalized()*(.03+.07*sample))
				var probe := PhysicsRayQueryParameters3D.create(point+Vector3.UP*2,point-Vector3.UP,1)
				var hit := root.world_3d.direct_space_state.intersect_ray(probe)
				check(not hit.is_empty() and hit.collider.get_parent().name == "Turn4Apron", "Rounded apron has continuous paved support")
				if not hit.is_empty():
					check(rad_to_deg(previous.angle_to(hit.normal)) < 2.5, "Rounded apron has small crossfall steps")
					previous = hit.normal
	for strip in geometry.strips:
		if strip.name not in ["InnerWall","InnerPitWall"]: continue
		var height := 0.6 if strip.name == "InnerPitWall" else 1.2
		for i in [strip.rows.size()/4,strip.rows.size()/2,strip.rows.size()*3/4]:
			var base := vec(strip.rows[i][0])
			var toward_road := (base-vec(strip.rows[i][1])).normalized()
			var top := vec(strip.rows[i][3])
			check(absf(top.y - base.y - height) < 0.001, strip.name + " has the expected height")
			var p := track.to_global(base + Vector3.UP * (height / 2.0) + toward_road * 2.0)
			var ray := PhysicsRayQueryParameters3D.create(p, p - toward_road * 4.0, 1)
			var hit := root.world_3d.direct_space_state.intersect_ray(ray)
			check(not hit.is_empty() and hit.collider.get_parent().name == strip.name, strip.name + " blocks lateral travel below the top")
			var above := Vector3.UP * (height / 2.0 + 0.1)
			ray.from += above
			ray.to += above
			hit = root.world_3d.direct_space_state.intersect_ray(ray)
			check(hit.is_empty() or hit.collider.get_parent().name != strip.name, strip.name + " has clearance above the top")
	check(track.has_node("PitGrassVerge"), "Grass separates pits from apron")
	var pit_path: Array = reference.pit_path
	var straight_z := float(pit_path[pit_path.size()/2][2])
	for i in range(65, pit_path.size()-65):
		check(absf(float(pit_path[i][2])-straight_z)<.001, "Central pit road is straight")
	var ai_path := main.track_data.ai_pit_path as PackedVector3Array
	var center_path := main.track_data.pit_path as PackedVector3Array
	check(ai_path.size() == center_path.size(), "AI lane uses the existing pit-road stations")
	check(ai_path[0].is_equal_approx(center_path[0]) and ai_path[-1].is_equal_approx(center_path[-1]),
		"AI lane retains the approach and merge endpoints")
	var guide_start: float = main.track_data.pit_boxes[0].position[0]
	var guide_end: float = main.track_data.pit_boxes[-1].position[0]
	for point in ai_path:
		if point.x >= guide_start and point.x <= guide_end:
			check(absf(point.z - straight_z - 3.5) < .001, "AI lane is centered to the right of the stall markings")
	var pit_approach := main.track_data.ai_pit_entry_approach as PackedVector3Array
	check(pit_approach.size() > 400, "AI has a full Turns 3 and 4 pit approach")
	if pit_approach.size() > 2:
		check(pit_approach[-1].is_equal_approx(ai_path[main.track_data.ai_pit_entry_join_index]),
			"Turn 4 pit approach joins the travel lane")
		check(pit_approach[0].z < -240 and pit_approach[0].x > -110, "AI reaches the backstretch apron before Turn 3")
		var through_turn_four := false
		for local_point in pit_approach:
			var point := track.to_global(local_point)
			var probe := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point - Vector3.UP, 1)
			var hit := root.world_3d.direct_space_state.intersect_ray(probe)
			var surface := "" if hit.is_empty() else str(hit.collider.get_parent().name)
			check(surface in ["Apron","Turn4Apron","FrontstretchApron","PitRoad"], "Pit approach stays on paved apron and pit road")
			if surface == "Turn4Apron":
				through_turn_four = true
				check(absf(hit.position.y-point.y+.008) < .005, "AI follows Turn 4 apron height")
		check(through_turn_four, "AI follows the apron around Turn 4")
	var exit_apron := main.track_data.ai_pit_exit_apron as PackedVector3Array
	check(exit_apron.size() > 2, "AI pit exit has an apron route")
	if exit_apron.size() > 2:
		check(exit_apron[0].distance_to(ai_path[-1]) < 3.0, "AI pit exit joins the apron smoothly")
		check(exit_apron[-1].x < 140.0 and exit_apron[-1].x > 0.0 and exit_apron[-1].z < -230.0,
			"AI uses the apron until the backstretch")
		for local_point in exit_apron:
			if local_point.distance_to(ai_path[-1]) < 3.0:
				continue
			var point := track.to_global(local_point)
			var probe := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point - Vector3.UP, 1)
			var hit := root.world_3d.direct_space_state.intersect_ray(probe)
			check(not hit.is_empty() and hit.collider.get_parent().name == "Apron", "AI exit route stays on paved apron")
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
	var groove := Array(track._groove_fractions)
	check(groove.size() == weights.size(),"Every road row has a rubber groove sample")
	check(groove.min() > 0.0 and groove.max() < 1.0 and groove.max()-groove.min() > .1,
		"Rubber follows a varying line within the racing surface")
	check(is_equal_approx(groove.front(),groove.back()),"Rubber joins across the finish stripe")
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
