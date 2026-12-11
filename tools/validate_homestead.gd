extends SceneTree
## Exercise the real menu/session, collision skin, pit route and ordered timing.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func vec(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func cross_timing_gate(timing, entry: Dictionary, index: int, at: float, inside_m := 0.0, forward := true) -> void:
	var gate: Dictionary = timing.gates[index]
	var normal := vec(gate.normal)
	var crossing := vec(gate.point) - normal.cross(Vector3.UP) * inside_m
	var direction := normal if forward else -normal
	entry.previous = crossing - direction
	timing.sample(entry, crossing + direction, at - .1, at + .1)

func check_pit_scoring(main, timing, entry: Dictionary) -> void:
	# The reported pit-in crossed the line 20.4 m inside the track centre,
	# on pavement between the main gate and the pit-path corridor.
	var gate: Dictionary = timing.gates[0]
	var crossing := vec(gate.point) - vec(gate.normal).cross(Vector3.UP) * 20.4
	check(not main.track_data.contains_pit_lane(crossing), "Regression crossing is outside the pit-path corridor")
	timing.reset_for_race()
	cross_timing_gate(timing, entry, 0, 1.0, 20.4)
	check(not entry.armed, "Private testing ignores the pit-side finish crossing")
	main.session.start_race()
	# Both recorded player stops crossed the backstraight gate on the
	# apron side. The second just clipped the grass next to the apron.
	for backstraight_offset in [14.179, 16.727]:
		timing.reset_for_race()
		cross_timing_gate(timing, entry, 0, 1.0)
		cross_timing_gate(timing, entry, 1, 10.0)
		cross_timing_gate(timing, entry, 2, 20.0, backstraight_offset)
		cross_timing_gate(timing, entry, 3, 30.0, 33.6)
		cross_timing_gate(timing, entry, 0, 45.0, 20.4)
		check(entry.laps == 1 and entry.line_crossings.has(1),
			"Pit-in lap counts after a %.3f m inside backstraight crossing" % backstraight_offset)
		cross_timing_gate(timing, entry, 1, 65.0, 33.6)
		cross_timing_gate(timing, entry, 2, 75.0)
		cross_timing_gate(timing, entry, 3, 85.0)
		cross_timing_gate(timing, entry, 0, 95.0)
		check(entry.laps == 2, "Pit-out lap also counts")
	timing.reset_for_race()
	cross_timing_gate(timing, entry, 0, 1.0)
	cross_timing_gate(timing, entry, 1, 10.0)
	cross_timing_gate(timing, entry, 2, 20.0, 36.0)
	check(entry.expected == 2, "Backstraight timing excludes crossings beyond the inner wall")
	cross_timing_gate(timing, entry, 2, 21.0, 34.7)
	cross_timing_gate(timing, entry, 3, 30.0)
	cross_timing_gate(timing, entry, 0, 45.0)
	check(entry.laps == 1, "A forward crossing next to the inner wall counts after returning to the track")

func check_gate_recovery(timing, entry: Dictionary) -> void:
	# Offsets just before the inner wall on each of the four timing planes.
	var inside_wall := [36.7, 53.7, 34.7, 53.7]
	for recovered_gate in range(timing.gates.size()):
		timing.reset_for_race()
		cross_timing_gate(timing, entry, 0, .5, inside_wall[0] + 1.0)
		check(not entry.armed, "Crossings beyond the frontstraight inner wall are ignored")
		cross_timing_gate(timing, entry, 0, 1.0, inside_wall[0])
		if recovered_gate == 0:
			cross_timing_gate(timing, entry, 0, 2.0, inside_wall[0], false)
			cross_timing_gate(timing, entry, 0, 3.0, inside_wall[0])
			check(entry.laps == 0 and is_equal_approx(entry.started, 1.0),
				"Recrossing start/finish preserves the start time and gives no extra lap")
		for i in range(1, timing.gates.size()):
			cross_timing_gate(timing, entry, i, 10.0 * i - .5, inside_wall[i] + 1.0)
			check(entry.expected == i, "Crossings beyond the inner wall are ignored at " + timing.gates[i].name)
			cross_timing_gate(timing, entry, i, 10.0 * i, inside_wall[i])
			if i == recovered_gate:
				cross_timing_gate(timing, entry, i, 10.0 * i + 1.0, inside_wall[i], false)
				check(entry.armed and entry.expected == i, "Reverse crossing requires the gate again")
				cross_timing_gate(timing, entry, i, 10.0 * i + 2.0, inside_wall[i])
		cross_timing_gate(timing, entry, 0, 45.0, inside_wall[0])
		check(entry.laps == 1, "Recovery preserves lap scoring at " + timing.gates[recovered_gate].name)

	timing.reset_for_race()
	cross_timing_gate(timing, entry, 0, 1.0)
	cross_timing_gate(timing, entry, 1, 10.0)
	cross_timing_gate(timing, entry, 2, 20.0)
	cross_timing_gate(timing, entry, 3, 30.0)
	cross_timing_gate(timing, entry, 3, 31.0, 0.0, false)
	cross_timing_gate(timing, entry, 0, 45.0)
	check(entry.laps == 0, "Finishing after reversal still requires the missing forward checkpoint")

	timing.reset_for_race()
	cross_timing_gate(timing, entry, 0, 1.0, -13.0)
	for i in range(1, timing.gates.size()):
		cross_timing_gate(timing, entry, i, 10.0 * i, -13.0)
	cross_timing_gate(timing, entry, 0, 45.0, -13.0)
	cross_timing_gate(timing, entry, 0, 46.0, -13.0, false)
	cross_timing_gate(timing, entry, 0, 47.0, -13.0)
	check(entry.laps == 1 and is_equal_approx(entry.started, 45.0),
		"All outer-wall crossings count, with no duplicate lap after a finish-line recovery")

func run() -> void:
	root.set_meta("roster_selection", {"track_id":"homestead","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._on_setup_continue_pressed()
	check(menu.selected_track_name.contains("Homestead"), "Homestead is selectable")
	for name in ["Practice", "Qualifying", "Race"]:
		check(not menu.weekend_screen.get_node("Panel/Margin/Layout/"+name).disabled, name+" available with AI")
	check(not menu.weekend_screen.get_node("Panel/Margin/Layout/PrivateTesting").disabled, "Solo testing available")
	menu.free()
	# Solo testing stays available after AI sessions are enabled.
	root.set_meta("roster_selection", {"track_id":"homestead","session_mode":"private_testing","file":"res://content/rosters/icr2_test/manifest.json","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for i in range(5): await physics_frame
	check(main.session_mode == "private_testing" and not main.ai_enabled, "Private Testing remains solo")
	check(main.ai_cars.is_empty() and main.pace_car == null, "No opponents or pace car")
	check(main.player.physics_ready and main.player.driving_enabled, "Player physics ready")
	check(main.player_state.pit_stall_state == main.player_state.StallState.STOPPED, "Player starts in stall")
	check(main.track_data.contains_pit_lane(main.track_data.pit_box_transform().origin), "Stall is in pit area")
	var panel = main.get_node("HUD/RaceUI/Shell/Layout/Content/Pages/RosterPanel")
	for i in range(3): check(not panel.session_choice.is_item_disabled(i), "Restart AI mode available")
	check(not panel.start.disabled, "Solo restart works without a roster")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/ai/reference_paths.json"))
	var track: Node3D = main.get_node("MileOval")
	# Sample inside the former triangular gap downstream of the last stall,
	# including the area between the exit road and the inner apron.
	for xi in range(164,186):
		for zi in range(179,183):
			var p := track.to_global(Vector3(xi,.25,zi))
			var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP,1)
			query.exclude = [main.player.get_rid()]
			var hit := root.world_3d.direct_space_state.intersect_ray(query)
			check(not hit.is_empty() and absf(hit.position.y-p.y) < .02,"Continuous pit paving beyond last stall: "+str(p))
	check(main.track_data.pit_boxes.size() == 27,"27 configured pit stalls")
	check(track.has_node("PitStations") and track.get_node("PitStations").stations.size() == 27,"27 canopy stations built")
	if track.has_node("PitStations"):
		var stations = track.get_node("PitStations").stations
		for i in range(main.track_data.pit_boxes.size()):
			var box: Dictionary = main.track_data.pit_boxes[i]
			var p := vec(box.position)
			check(main.track_data.contains_pit_lane(p),"Stall belongs to pit area: "+str(i+1))
			var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP,1)
			query.exclude = [main.player.get_rid()]
			var hit := root.world_3d.direct_space_state.intersect_ray(query)
			check(not hit.is_empty() and absf(hit.position.y-.25) < .02,"Stall has flat paving: "+str(i+1))
			check(stations[i].has_node("FabricRoof"),"Stall has canopy: "+str(i+1))
			check(stations[i].get_meta("pit_box_id") == box.id,"Canopy matches assigned stall")
			check(stations[i].position.distance_to(p) > 9,"Canopy equipment stays behind inner wall")
			if i > 0: check(p.distance_to(vec(main.track_data.pit_boxes[i-1].position)) > 12,"Stalls have space between boxes")
	# Catch partial _ready failures that otherwise leave the road test passing.
	for branch in ["MainGrandstand","OuterCatchFence","HomesteadInfield","VictoryLane","BackstretchPalms","BackstretchFlags","FrontstretchPitWall"]:
		check(track.has_node(branch), "Scenery missing: "+branch)
		if track.has_node(branch):
			check(track.get_node(branch).get_child_count() > 0,"Scenery not built: "+branch)
	if track.has_node("VictoryLane"):
		var victory = track.get_node("VictoryLane")
		check(victory.has_node("VictoryLaneSign") and victory.has_node("BuildingSign"),"Victory Lane and adjoining building both built")
		var max_z := -INF
		for child in victory.get_children():
			if not child is MeshInstance3D: continue
			var bounds: AABB = child.get_aabb()
			for corner in range(8):
				max_z = maxf(max_z,child.to_global(bounds.get_endpoint(corner)).z)
		check(max_z < 166,"Victory Lane forecourt stays behind pit canopies")
	if track.has_node("BackstretchPalms"):
		var palms = track.get_node("BackstretchPalms")
		var distances: Array = palms.get_meta("tree_distances",[])
		check(distances.size() >= 30 and distances.size() <= 40,"Only the near backstraight palm row remains")
		check(not distances.is_empty() and absf(float(distances[0])-990.3111) < .001,"Palm row starts 30 m after T2")
		for distance in distances:
			check(float(distance) >= 990.311 and float(distance) <= 1461.054,"Palms stay clear of both turns")
		var positions: Array = palms.get_meta("tree_positions",[])
		var baseline: Vector3 = positions[-1]-positions[0]
		baseline.y = 0
		for p in positions:
			var offset: Vector3 = p-positions[0]
			offset.y = 0
			check(offset.cross(baseline.normalized()).length() < .02,"Palms form one straight row")
	if track.has_node("BackstretchFlags"):
		var flags = track.get_node("BackstretchFlags")
		check(flags.get_child_count() == 2,"Two separate flagpoles")
		for pole_name in ["AmericanFlagpole","FloridaFlagpole"]:
			var pole = flags.get_node_or_null(pole_name)
			check(pole != null,"Flagpole exists: "+pole_name)
			if pole == null: continue
			check(absf(float(pole.get_meta("lap_distance_m"))-1225.6821768) <= 12.001,"Flags centered halfway down backstraight")
			check(pole.get_node("Mast").mesh.height >= 26,"Flags use large poles")
			check(pole.get_node("Flag").material_override.get_shader_parameter("flag_texture") != null,"Flag artwork loaded")
	if track.has_node("OuterCatchFence"):
		var fence = track.get_node("OuterCatchFence")
		check(fence._point(0,0).distance_to(fence._point(fence._length,0)) < .01,"Fence closes on wall")
	var corner_weights := Array(track._corner_weights)
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/geometry.json"))
	var zone: PackedVector2Array = main.track_data.speed_zone
	var half: int = zone.size()/2
	for line_name in ["PitSpeedStartLine","PitSpeedEndLine"]:
		check(track.has_node(line_name),"White speed-zone line exists: "+line_name)
		for strip in geometry.strips:
			if strip.name != line_name: continue
			var a := (vec(strip.rows[0][0])+vec(strip.rows[1][0]))*.5
			var b := (vec(strip.rows[0][1])+vec(strip.rows[1][1]))*.5
			var first: Vector2 = zone[0] if line_name == "PitSpeedStartLine" else zone[half-1]
			var second: Vector2 = zone[-1] if line_name == "PitSpeedStartLine" else zone[half]
			check(Vector2(a.x,a.z).distance_to(first) < .001 and Vector2(b.x,b.z).distance_to(second) < .001,"White line matches enforced zone boundary")
	check(absf(float(geometry.pit_exit.turn_end_m)-float(geometry.pit_exit.verge_end_m)-90) < .001,"Grass ends 90 m before T2 exit")
	var original_position: Vector3 = main.player.global_position
	for strip in geometry.strips:
		if strip.name not in ["PitExitRoad","GroundPitExitVerge","PitExitMerge","GroundInnerWallVerge","PitEntryRoad","PitEntryApproach","PitEntryConnector","GroundPitEntryVerge","PitLaneInnerApron"]: continue
		for i in range(0,strip.rows.size()-1,7):
			var a := vec(strip.rows[i][0])
			var b := vec(strip.rows[i][-1])
			var width := Vector2(b.x-a.x,b.z-a.z).length()
			if strip.name == "PitEntryRoad": check(absf(width-7) < .001,"Pit entry road is 7 m wide")
			if strip.name == "PitExitRoad":
				var from_join := a.distance_to(vec(strip.rows[0][0]))
				if from_join < 20:
					check(width >= 6.999 and width <= 9.501,"Pit exit joins full-width paving before narrowing")
				else:
					check(absf(width-7) < .001,"Pit exit road is 7 m wide beyond join taper")
			if strip.name in ["GroundPitExitVerge","GroundPitEntryVerge"]: check(absf(width-12) < .001,"Pit access verge is 12 m wide")
			if strip.name == "GroundInnerWallVerge":
				check(width > 0 and width <= 20.001,"Inner wall grass gap stays within 20 m")
				if a.z < -190 and a.x > -240 and a.x < 200:
					check(absf(width-20) < .001,"Backstraight has 20 m of grass beyond apron")
			var next_a := vec(strip.rows[i+1][0])
			var next_b := vec(strip.rows[i+1][-1])
			var p: Vector3 = track.to_global((a+b+next_a+next_b)*.25)
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*3,p-Vector3.UP,1))
			check(not hit.is_empty() and absf(hit.position.y-p.y) < .02,"Pit exit collision follows paving/verge: "+str(strip.name)+" row="+str(i)+" point="+str(p)+" hit="+str(hit.get("position")))
			main.player.global_position = p+Vector3.UP*.1
			main.player._surface_grip()
			check((main.player.surface_name == "grass") == strip.name.begins_with("Ground"),"Pit exit surface grip matches material")
	main.player.global_position = original_position
	check(absf(float(geometry.pit_entry.start_m)-1491.0532536) < .001,"Pit entry begins at Turn 3 entry")
	check(main.track_data.contains_pit_lane(vec(reference.pit_path[0])),"Turn 3 approach belongs to pit route")
	for i in range(1,reference.pit_path.size()):
		check(vec(reference.pit_path[i]).distance_to(vec(reference.pit_path[i-1])) < 6,"Pit route is continuous through entry/lane/exit")
	check(track.has_node("InnerWall"),"Continuous T1/T2/backstraight inner wall exists")
	for strip in geometry.strips:
		if strip.name != "InnerWall": continue
		check(strip.rows[0] == strip.rows[-1],"Inner wall closes through pit lane without a gap")
		var straight_a := Vector2.ZERO
		var straight_b := Vector2(float(strip.rows[-1][0][0]),float(strip.rows[-1][0][2]))
		var straight_started := false
		for i in range(strip.rows.size()):
			if float(strip.sample_distances_m[i]) < float(geometry.inner_wall.straight_start_m): continue
			check(absf(float(strip.rows[i][1][1])-float(strip.rows[i][0][1])-.55) < .001,"Pit lane inner wall is half-height")
			var p := Vector2(float(strip.rows[i][0][0]),float(strip.rows[i][0][2]))
			if not straight_started:
				straight_a = p
				straight_started = true
			check(p.distance_to(Geometry2D.get_closest_point_to_segment(p,straight_a,straight_b)) < .002,"Pit lane inner wall is straight")
		check(straight_started,"Pit lane inner wall reaches the approach")
		for i in range(0,strip.rows.size()-1,13):
			var face := track.to_global((vec(strip.rows[i][0])+vec(strip.rows[i+1][0]))*.5)
			var back := track.to_global((vec(strip.rows[i][3])+vec(strip.rows[i+1][3]))*.5)
			var inward := (back-face).normalized()
			for side in [-1.0,1.0]:
				var height := (float(strip.rows[i][1][1])-float(strip.rows[i][0][1])+float(strip.rows[i+1][1][1])-float(strip.rows[i+1][0][1]))*.5
				var center := (face+back)*.5+Vector3.UP*height*.5
				var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(center+inward*side*2,center-inward*side*2,1))
				check(not hit.is_empty() and hit.collider.get_parent().name in ["InnerWall","InnerWallCaps"],"Inner wall blocks both sides: row="+str(i))
			for point in reference.pit_path:
				var p := vec(point)
				check(Vector2(p.x-face.x,p.z-face.z).length() > 5,"Pit-out route clears inner wall")
			for box in main.track_data.pit_boxes:
				var p := vec(box.position)
				check(Vector2(p.x-face.x,p.z-face.z).length() > 4,"Inner wall clears pit stall")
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
			check(not hit.is_empty() and hit.collider.get_parent().name == "ConcretePitWall"
				and absf(hit.position.y-face.y-.55) < .02,"Pit wall has collision at 0.55 m")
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
	check_pit_scoring(main, timing, entry)
	check_gate_recovery(timing, entry)
	main.free()
	for failure in failures: push_error(failure)
	print("HOMESTEAD VALIDATION: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
