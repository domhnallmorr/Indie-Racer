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
	for failure in failures:
		push_error(failure)
	print("TV CAMERA CHECK PASSED: activation, physical order, cycling/wrap and trackside handoff." if failures.is_empty() else "TV CAMERA CHECK FAILED")
	quit(0 if failures.is_empty() else 1)
