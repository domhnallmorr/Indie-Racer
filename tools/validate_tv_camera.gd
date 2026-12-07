extends SceneTree
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)

func key_event(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	root.set_meta("roster_selection",{"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"race"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var camera = main.get_node("InspectionCamera")
	var entries: Array[Dictionary] = main.lap_timing.entries
	for entry in entries:
		entry.laps = 0
		entry.expected = 1
		entry.armed = true
	entries[0].previous = Vector3(100,0,100)
	entries[1].previous = Vector3(280,0,15)
	entries[2].previous = Vector3(100,0,100)
	entries[2].laps = 1
	var position_order: Array = main.lap_timing.track_order()
	check(position_order[0] == entries[2],"Completed laps take priority in physical track order")
	check(position_order[1] == entries[1],"Distance along the current track sector resolves position")
	camera._unhandled_input(key_event(KEY_LEFT))
	check(camera.current and camera.tv_mode,"Left arrow activates the TV trackside camera")
	check(camera.followed_subject() == main.player,"TV mode initially follows the player")
	var ordered: Array = camera._tv_ordered_cars()
	var player_index: int = ordered.find(main.player)
	var hud_position: int = camera.followed_position()
	check(ordered.size() == entries.size(),"Camera cycle includes every car, including cars parked in pits")
	for i in range(1,ordered.size()):
		check(main.race_control.position_of(ordered[i]) >= main.race_control.position_of(ordered[i-1]),"Camera order increases along the circuit")
	entries[0].laps = 100
	check(camera._tv_ordered_cars() == ordered,"Completed laps do not change camera cycling")
	entries[0].laps = 0
	camera._unhandled_input(key_event(KEY_KP_ADD))
	var expected: Node3D = ordered[posmod(player_index+1,ordered.size())]
	check(camera.followed_subject() == expected,"Numpad + selects the next car in track order")
	camera._unhandled_input(key_event(KEY_KP_SUBTRACT))
	check(camera.followed_subject() == main.player,"Numpad - selects the previous car in track order")
	var last_car: Node3D = ordered[-1]
	camera.followed_ai = main.ai_cars.find(last_car)
	camera._unhandled_input(key_event(KEY_KP_ADD))
	check(camera.followed_subject() == ordered[0],"Ordered camera cycling wraps after the final car")
	camera._unhandled_input(key_event(KEY_KP_SUBTRACT))
	check(camera.followed_subject() == last_car,"Reverse cycling wraps to the final car")
	camera.followed_ai = -1
	var first_camera: int = camera.tv_camera_index
	main.player.global_position = main.get_node("MileOval").to_global(Vector3(-330,0,0))
	camera._update_tv_camera(true)
	check(camera.tv_camera_index != first_camera,"TV camera hands off around the circuit")
	check(camera.followed_position() == hud_position,"HUD position retains timing order")
	var ai = main.ai_cars[0]
	var smoothing = ai.get_node("AIMotionSmoothing")
	smoothing.begin_step()
	ai.global_position.x += 1.0
	smoothing.end_step(1.0/60.0)
	ai.get_node("Driver").update_clock.pending = 1.0/120.0
	var expected_pose: Transform3D = smoothing.render_pose()
	camera.followed_ai = 0
	camera.tv_mode = false
	camera.focus_player()
	check(camera.target.is_equal_approx(expected_pose*Vector3(0,.45,0)),"Follow camera must track the displayed AI position")
	camera._update_tv_camera(true)
	var lead: Vector3 = -expected_pose.basis.z*clampf(absf(ai.speed_mps)*.12,0,12)
	check(camera.target.is_equal_approx(expected_pose.origin+lead+Vector3.UP*.7),"TV camera must track the displayed AI position")
	main.free()
	validate_broadcast("atlanta", [[5150000,16400000,28000000,37000000,45500000],[4720000,17000000,29000000,41000000]])
	validate_broadcast("homestead", [[4700000,13400000,23000000,33150000,38358848,41946848],[6700000,12150000,19750000,29340000,35645684,41294976]])
	for track_id in ["chicagoland","gateway","indianapolis","kansas","kentucky","michigan","nashville","pikes_peak","richmond","texas"]:
		validate_broadcast(track_id)
	for failure in failures:
		push_error(failure)
	print("TV CAMERA CHECK PASSED: activation, car cycling, trackside handoff and all configured broadcast sets." if failures.is_empty() else "TV CAMERA CHECK FAILED")
	quit(0 if failures.is_empty() else 1)

func validate_broadcast(track_id: String, source_cuts: Array = []) -> void:
	root.set_meta("roster_selection",{"track_id":track_id,"session_mode":"private_testing","player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var camera = main.get_node("InspectionCamera")
	var track = main.get_node("MileOval")
	var broadcast = track.tv_cameras
	var dir := "res://content/tracks/"+track_id
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir+"/geometry.json"))
	var samples := broadcast_samples(dir,geometry,broadcast.lap_length_m)
	var wall: Array
	for strip in geometry.strips:
		if strip.name == "OuterWall":
			wall = strip.rows
			break
	var expected_wall_count := 9
	if source_cuts.is_empty():
		var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir+"/tv_cameras.json"))
		source_cuts = []
		for view in config.sets:
			var cuts: Array = []
			for shot in view:
				cuts.append(float(shot[0])/broadcast.TRACK_UNIT_M)
			source_cuts.append(cuts)
		expected_wall_count = config.wall_stations_m.size()
	var wall_cuts: Array = []
	for shot in broadcast.sets[2]:
		wall_cuts.append(shot[0])
	source_cuts.append(wall_cuts)
	check(broadcast.sets.size() == 3 and broadcast.wall_set_index == 2
		and wall_cuts.size() == expected_wall_count,"%s has two broadcast sets and its configured wall shots" % track_id)
	for set_index in range(source_cuts.size()):
		camera.tv_set_index = set_index
		for i in range(source_cuts[set_index].size()):
			var cut: float = source_cuts[set_index][i]*broadcast.TRACK_UNIT_M
			place_at(main, track, samples, cut-4.0)
			camera._update_tv_camera(true)
			check(camera.tv_camera_index == posmod(i-1,source_cuts[set_index].size()),"%s TV%d holds its previous shot up to cut %d" % [track_id,set_index+1,i+1])
			place_at(main, track, samples, cut+4.0)
			camera._update_tv_camera()
			var eye: Vector3 = broadcast.sets[set_index][i][1]
			check(camera.tv_camera_index == i and camera.global_position.is_equal_approx(track.to_global(eye)),"%s TV%d uses its authored shot after cut %d" % [track_id,set_index+1,i+1])
			if set_index == 2:
				var pass_station: float = wall_cuts[(i+1)%wall_cuts.size()]*broadcast.TRACK_UNIT_M-18.0
				check_wall_pass(main, track, camera, samples, wall, i, pass_station, eye, track_id)
	camera._tv_random.seed = 42
	var draw_counts := [0,0,0]
	for draw in range(4096):
		draw_counts[camera._pick_tv_set(broadcast)] += 1
	check(draw_counts[2] >= 328 and draw_counts[2] <= 492,"%s TV3 is selected about one draw in ten" % track_id)
	check(absi(draw_counts[0]-draw_counts[1]) <= 164,"%s TV1 and TV2 have equal selection odds" % track_id)
	camera._tv_random.seed = 42
	place_at(main, track, samples, 0.0)
	camera._unhandled_input(key_event(KEY_LEFT))
	check(camera.tv_mode and camera.current,"%s enters TV mode with one Left Arrow press" % track_id)
	var visited := {camera.tv_set_index: true}
	var changes := 0
	var last_change := 0.0
	var lap_length: float = broadcast.lap_length_m
	for step in range(1, roundi(20.0*lap_length/55.0)):
		var travelled := step*55.0
		var old_set: int = camera.tv_set_index
		var before: float = camera._tv_previous_distance
		place_at(main, track, samples, fposmod(travelled,lap_length))
		camera._process(0.0)
		if camera.tv_set_index != old_set:
			var cut_set: int = old_set if old_set == 2 else camera.tv_set_index
			var after: float = camera._tv_previous_distance
			var cut: float = source_cuts[cut_set][broadcast.shot_index(cut_set,after)]*broadcast.TRACK_UNIT_M
			check(fposmod(after-cut,lap_length) < fposmod(after-before,lap_length),"%s rotates only at a scheduled cut" % track_id)
			check(travelled-last_change >= lap_length*.39-55.0,"%s holds the selected set for roughly half a lap" % track_id)
			if changes == 0:
				check(travelled < lap_length,"%s rotates from its first set without another keypress or a full lap" % track_id)
			last_change = travelled
			changes += 1
			visited[camera.tv_set_index] = true
			if changes >= 6 and visited.size() == 3:
				break
	check(changes >= 6 and visited.size() == 3,"%s rotates through all three sets without further input" % track_id)
	main.free()

func broadcast_samples(dir: String, geometry: Dictionary, lap_length: float) -> Array:
	if FileAccess.file_exists(dir+"/banking.json"):
		return JSON.parse_string(FileAccess.get_file_as_string(dir+"/banking.json")).samples
	for strip in geometry.strips:
		if strip.name == "RacingSurface":
			var samples: Array = []
			for i in range(strip.rows.size()):
				var row: Array = strip.rows[i]
				samples.append({"distance_m":lap_length*i/(strip.rows.size()-1), "outer":row[0], "inner":row[-1]})
			return samples
	return []

func check_wall_pass(main: Node3D, track: Node3D, camera: Camera3D, samples: Array, wall: Array, shot: int, station: float, eye: Vector3, track_id: String) -> void:
	for i in range(samples.size()):
		if samples[i].distance_m >= station:
			var lip: Array = wall[i][2]
			var edge := Vector3(lip[0],lip[1],lip[2])
			check(Vector2(eye.x,eye.z).distance_to(Vector2(edge.x,edge.z)) < 2.2
				and absf(eye.y-edge.y-.35) < .15,"%s TV3 shot %d sits just above the outer wall" % [track_id,shot+1])
			break
	for offset in [-35.0, 0.0, 10.0]:
		place_at(main, track, samples, station+offset)
		camera._update_tv_camera()
		check(camera.tv_camera_index == shot and camera.global_position.is_equal_approx(track.to_global(eye))
			and is_equal_approx(camera.fov,56.0),"%s TV3 shot %d holds its mount and zoom through the pass" % [track_id,shot+1])

func place_at(main: Node3D, track: Node3D, samples: Array, distance: float) -> void:
	for sample in samples:
		if sample.distance_m >= distance:
			var inner := Vector3(sample.inner[0],sample.inner[1],sample.inner[2])
			var outer := Vector3(sample.outer[0],sample.outer[1],sample.outer[2])
			main.player.global_position = track.to_global((inner+outer)*.5)
			return
