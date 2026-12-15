extends SceneTree
## Exercises the initial and caution pull-offs at a fixed formation pace.
const STEP := 1.0 / 60.0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.set_meta("roster_selection", {"track_id": "kansas", "file": "res://content/rosters/icr2_test/manifest.json",
		"seed": 42, "session_mode": "race", "incident_mode": "off", "ai_telemetry": false, "player_telemetry": false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.batch_static_visuals = false
	root.add_child(main)
	for body in main.find_children("*", "CollisionObject3D", true, false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await physics_frame
	measure(main, false)
	measure(main, true)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("KANSAS PACE PULL-OFF VALIDATION: PASS")
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func measure(main, restart: bool) -> void:
	var pace = main.pace_car
	var circuit: Curve3D = main.race_control.circuit
	var track: Node3D = main.get_node("MileOval")
	var length := circuit.get_baked_length()
	var formation_speed: float = main.track_data.pace_speed_kph / 3.6
	pace.speed_mps = formation_speed
	pace.clear_of_track = false
	if restart:
		# Ask race control for its actual withdrawal station on the caution lap.
		pace.phase = pace.Phase.CAUTION
		pace.caution_at = 0.0
		pace.caution_distance = 0.0
		pace.caution_at = fposmod(main.race_control._next_pull_away(), length)
		pace._place_on(circuit, pace.caution_at, true)
		pace.return_from_caution()
	else:
		pace.progress = pace.pull_away_distance
		pace.phase = pace.Phase.LEADING
		pace._place()
	var lead_at: float = circuit.get_closest_offset(track.to_local(pace.global_position)) - pace.FORMATION_GAP_M
	var clear_gap := NAN
	var clear_speed := NAN
	var clear_tyres := 0
	var limited := false
	var max_limiter_speed := 0.0
	for tick in range(60 * 100):
		pace._advance_step(STEP)
		lead_at += formation_speed * STEP
		if pace.clear_of_track and is_nan(clear_gap):
			var pace_at := circuit.get_closest_offset(track.to_local(pace.global_position))
			clear_gap = wrapf(pace_at - lead_at, -length * 0.5, length * 0.5)
			clear_speed = pace.speed_mps * 3.6
			for contact in pace.model.TYRE_CONTACTS:
				var tyre := track.to_local(pace.to_global(contact))
				if not is_finite(main.track_data._grid_surface_height(tyre)):
					clear_tyres += 1
		if main.track_data.contains_speed_limit_zone(track.to_local(pace.global_position)):
			limited = true
			max_limiter_speed = maxf(max_limiter_speed, pace.speed_mps * 3.6)
		if pace.phase == pace.Phase.PARKED:
			break
	var name := "restart" if restart else "start"
	print("KANSAS PACE ", name, " gap_m=", clear_gap, " clear_kph=", clear_speed,
		" clear_tyres=", clear_tyres, " limiter_kph=", max_limiter_speed)
	check(clear_tyres == 4, name + ": all tyres off the racing surface before declaring clear")
	check(clear_gap > pace.FORMATION_GAP_M and clear_speed > main.track_data.pace_speed_kph + 10.0,
		name + ": pace car accelerates away before clearing the field")
	check(limited and max_limiter_speed <= main.track_data.speed_limit_kph + 0.1, name + ": brakes for the actual limiter")
	check(pace.phase == pace.Phase.PARKED, name + ": returns to its stall")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
