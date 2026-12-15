extends SceneTree
## Run with --fixed-fps 120. Measure an actual departure and follow a pit car
## on either side of the painted limiter line.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	Engine.physics_ticks_per_second = 120
	root.set_meta("roster_selection", {
		"track_id":"kansas", "session_mode":"practice", "seed":42,
		"file":"res://content/rosters/icr2_test/manifest.json",
		"incident_mode":"off", "player_telemetry":false, "ai_telemetry":false,
	})
	var main = load("res://game/main/main.tscn").instantiate()
	main.batch_static_visuals = false
	root.add_child(main)
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	driver.release_delay = 0.0
	main.ai_cars[1].get_node("Driver").release_delay = 120.0
	var limited := false
	var compliant := true
	var apron_kph := 0.0
	var join_kph := 0.0
	for tick in range(60*120):
		await physics_frame
		if driver.mode == driver.Mode.RACING:
			join_kph = car.speed_mps*3.6
			break
		if driver.mode != driver.Mode.PIT_EXIT:
			continue
		if car.player_state.is_in_pit_speed_zone:
			limited = true
			compliant = compliant and car.speed_mps*3.6 <= main.track_data.speed_limit_kph+.1
		var remaining: float = driver.route_distances[-1]-driver.route_distances[driver.index]
		if remaining <= 490 and apron_kph == 0:
			apron_kph = car.speed_mps*3.6

	var player = main.player
	var control = main.session.race_control
	var data = main.track_data
	var line: int = data.nearest_pit_index(data.limiter_pose.origin)
	driver.mode = driver.Mode.PIT_EXIT
	car.speed_mps = 15.0
	player.speed_mps = 20.0
	var spacing_ok := true
	for offset in [-30,30]:
		var point: Vector3 = data.pit_path[line+offset]
		var heading: Vector3 = (data.pit_path[line+offset+1]-point).normalized()
		player.global_position = player.track.to_global(point)
		player.look_at(player.track.to_global(point+heading))
		player.update_zone_state()
		car.global_position = player.global_position-player.global_basis.z*12.0
		car.global_basis = player.global_basis
		car.update_zone_state()
		var target: float = control.pit_follow_speed(player,INF)
		spacing_ok = spacing_ok and player.player_state.is_in_pit_lane and player.player_state.is_in_pit_speed_zone == (offset < 0)
		spacing_ok = spacing_ok and (target < player.speed_mps if offset < 0 else target == INF)
	print("KANSAS EXIT limiter=",limited and compliant," apron_kph=",apron_kph,
		" join_kph=",join_kph," player_spacing=",spacing_ok)
	main.free()
	quit(0 if limited and compliant and apron_kph > 220 and join_kph > 270 and spacing_ok else 1)
