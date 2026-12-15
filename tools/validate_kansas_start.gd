extends SceneTree
## Runs the historical Kansas AI field from grid spawn through the pole sitter's first scored lap.
const TICKS_PER_SECOND := 120
const METRES_OF_ALLOWED_STAGGER := 5.0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	Engine.physics_ticks_per_second = TICKS_PER_SECOND
	root.set_meta("roster_selection", {"track_id": "kansas", "file": "res://content/rosters/irl_2001_kansas/manifest.json",
		"seed": 42, "session_mode": "race", "spectator": true, "incident_mode": "off",
		"ai_telemetry": false, "player_telemetry": false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.batch_static_visuals = false
	root.add_child(main)
	var start = main.rolling_start
	if start == null:
		push_error("Kansas needs a rolling start and a launch zone before the scoring line")
		main.free()
		quit(1)
		return
	var track: Node3D = main.get_node("MileOval")
	var pole: Node3D = main.formation_leader
	var circuit: Curve3D = start.circuit
	var spawn_gap := gap_on_circuit(circuit, track, main.pace_car, pole)
	check(spawn_gap >= 20.0 and spawn_gap <= 30.0, "Pace car spawns about 25 m ahead of pole")
	check(start.cars.size() == 22 and start.cars[0] == pole, "Historical field starts with pole leading 22 cars")
	var finish: Dictionary = main.lap_timing.gates[0]
	var finish_point := Vector3(finish.point[0], finish.point[1], finish.point[2])
	var finish_normal := Vector3(finish.normal[0], finish.normal[1], finish.normal[2])
	var pole_entry: Dictionary = main.lap_timing.entries.filter(func(entry): return entry.car == pole)[0]
	var green_distance := INF
	var max_stagger := 0.0
	for tick in range(TICKS_PER_SECOND * 180):
		await physics_frame
		if main.session.status == main.session.Status.FORMATION and not start.launched and tick % 30 == 0:
			for i in range(0, start.cars.size() - 1, 2):
				max_stagger = maxf(max_stagger, absf(gap_on_circuit(circuit, track, start.cars[i], start.cars[i + 1])))
		if not is_finite(green_distance) and main.session.status == main.session.Status.RUNNING:
			green_distance = (track.to_local(pole.global_position) - finish_point).dot(finish_normal)
			check(main.pace_car.clear_of_track, "Pace car clears the track before green")
		if pole_entry.laps > 0:
			break
	var crossings: Dictionary = pole_entry.line_crossings
	check(max_stagger <= METRES_OF_ALLOWED_STAGGER, "Both columns stay aligned through the pace lap")
	check(green_distance < -50.0, "Green comes before pole crosses the finish line")
	# At green the pole sitter is less than 200 m away. Even at pace speed the
	# lap-zero crossing must be captured well before it could travel another lap.
	check(crossings.has(0) and crossings[0] < 12.0, "Pole's first trip across the line starts the race lap")
	check(pole_entry.laps == 1 and crossings.has(1), "Pole's next crossing scores lap one")
	check(start.complete, "The entire field is released to race")
	print("KANSAS START spawn_gap_m=", spawn_gap, " max_stagger_m=", max_stagger,
		" green_distance_m=", green_distance, " pole_crossings=", crossings)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("KANSAS START VALIDATION: PASS")
	main.free()
	quit(0 if failures.is_empty() else 1)

func gap_on_circuit(circuit: Curve3D, track: Node3D, ahead: Node3D, behind: Node3D) -> float:
	var length := circuit.get_baked_length()
	var a := circuit.get_closest_offset(track.to_local(ahead.global_position))
	var b := circuit.get_closest_offset(track.to_local(behind.global_position))
	return wrapf(a - b, -length * 0.5, length * 0.5)

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
