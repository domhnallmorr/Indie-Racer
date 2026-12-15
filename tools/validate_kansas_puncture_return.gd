extends SceneTree
## Force repairable failures before and after the pit approach turns inward.
const STEP := 1.0 / 60.0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.set_meta("roster_selection", {"track_id": "kansas", "file": "res://content/rosters/icr2_test/manifest.json",
		"session_mode": "race", "seed": 42, "incident_mode": "off", "ai_telemetry": false, "player_telemetry": false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.batch_static_visuals = false
	root.add_child(main)
	for body in main.find_children("*", "CollisionObject3D", true, false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await physics_frame
	main.session.show_green()
	var fixture = load("res://tools/validate_racecraft.gd").new()
	measure(main.ai_cars[0], fixture, 1280.0, "Backstretch")
	measure(main.ai_cars[0], fixture, 1660.0, "Turn 3")
	measure(main.ai_cars[1], fixture, 2110.0, "Late Turn 4")
	fixture.free()
	main.queue_free()
	await process_frame
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("KANSAS PUNCTURE RETURN VALIDATION: PASS")
	quit(0 if failures.is_empty() else 1)

func measure(car, fixture, station: float, label: String) -> void:
	var driver = car.get_node("Driver")
	var plan = driver.race_plan
	fixture.place(car, station, 0.0, 65.0)
	plan.fail(driver, plan.FailureType.PUNCTURE)
	check(plan.returning and car.player_state.punctured, label + ": puncture begins a pit return")
	var left_track := false
	var came_back := false
	var left_pavement := false
	var limiter_observed := false
	var limiter_kph := 0.0
	var first_clear_m := INF
	var excluded: Array[RID] = [car.get_rid()]
	for rival in driver.rivals:
		excluded.append(rival.get_rid())
	for tick in range(60 * 150):
		driver._physics_process(STEP)
		if not plan.returning:
			break
		if car.player_state.is_in_pit_speed_zone:
			limiter_observed = true
			limiter_kph = maxf(limiter_kph, car.speed_mps * 3.6)
		if tick % 6 != 0:
			continue
		var racing_surface := false
		var paved := true
		for wheel in [Vector3(-0.9, 0, -1.6), Vector3(0.9, 0, -1.6), Vector3(-0.9, 0, 1.6), Vector3(0.9, 0, 1.6)]:
			var position: Vector3 = car.to_global(wheel)
			var query := PhysicsRayQueryParameters3D.create(position + Vector3.UP * 5.0, position - Vector3.UP * 5.0, 1, excluded)
			var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty() or not hit.collider.get_meta("drivable_surface", false):
				paved = false
			elif hit.collider.get_parent().name == "RacingSurface":
				racing_surface = true
		if not racing_surface and not left_track:
			first_clear_m = plan.return_distance
			left_track = true
		came_back = came_back or (left_track and racing_surface)
		left_pavement = left_pavement or (left_track and not paved)
	check(left_track and first_clear_m < 145.0 and not came_back, label + ": stays below the white line once clear")
	check(not left_pavement, label + ": returns on the paved apron and pit lane")
	if label == "Late Turn 4":
		check(plan.return_distance > driver.race_length_m, label + ": passes the missed entry and uses the next lap")
	else:
		check(plan.return_distance < driver.race_length_m, label + ": takes the available entry on this lap")
	check(limiter_observed and limiter_kph <= car.track_data.speed_limit_kph + 0.1, label + ": respects the pit limiter")
	check(not plan.returning and not plan.retired and driver.service_started >= 0.0, label + ": arrives at its stall for repair")
	for tick in range(60 * 20):
		if driver.service_started < 0.0:
			break
		driver._physics_process(STEP)
	check(not car.player_state.punctured and driver.service_started < 0.0, label + ": tyre service repairs the puncture")
	print("KANSAS PUNCTURE ", label, " clear_m=", first_clear_m, " reentered=", came_back, " left_pavement=", left_pavement,
		" limiter_kph=", limiter_kph, " return_m=", plan.return_distance)

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
