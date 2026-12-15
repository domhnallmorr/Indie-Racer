extends SceneTree
## Drive a one-lap practice stint, then measure the return to the stall.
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
	driver.stint_laps = 1
	main.ai_cars[1].get_node("Driver").release_delay = 180.0
	var apron: PackedVector3Array = main.track_data.ai_pit_entry_approach
	var at := 0
	var worst_error := 0.0
	var minimum := INF
	var maximum := 0.0
	var limited := false
	var compliant := true
	var supported := true
	var before_line := INF
	for tick in range(150*120):
		await physics_frame
		if driver.completed_stints > 0:
			break
		if driver.mode != driver.Mode.PIT_ENTRY:
			continue
		var point: Vector3 = car.track.to_local(car.global_position)
		var kph: float = car.speed_mps*3.6
		supported = supported and car.has_road_support() and car.wall_impact_this_step.is_empty()
		while at+1 < apron.size() and point.distance_squared_to(apron[at+1]) < point.distance_squared_to(apron[at]):
			at += 1
		# From the backstretch through Turn 4, before the pit-road bend.
		if at > 5 and at < 330:
			var nearest := Geometry3D.get_closest_point_to_segment(point,apron[at-1],apron[at+1])
			worst_error = maxf(worst_error,point.distance_to(nearest))
			if at > 95 and at < 270:
				minimum = minf(minimum,kph)
				maximum = maxf(maximum,kph)
		if car.player_state.is_in_pit_speed_zone:
			limited = true
			compliant = compliant and kph <= main.track_data.speed_limit_kph+.1
		elif not limited:
			before_line = kph
		if tick%120 == 0 and "--trace" in OS.get_cmdline_user_args():
			print("ENTRY ",point," kph=",kph," remaining=",driver.pit_entry_lane_distance-driver.route_distances[driver.index])
	print("KANSAS ENTRY apron_kph=",minimum,"–",maximum," max_error_m=",worst_error,
		" before_line_kph=",before_line," limiter=",limited and compliant,
		" supported=",supported," stints=",driver.completed_stints)
	var ok: bool = driver.completed_stints == 1 and supported and limited and compliant and before_line < 76.0 and at == apron.size()-1 and worst_error < 2.0 and minimum > 200 and maximum < 265
	main.free()
	quit(0 if ok else 1)
