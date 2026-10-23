extends SceneTree
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	if not value: failures.append(message)

func run() -> void:
	root.set_meta("roster_selection", {"session_mode": "qualifying", "track_id": "indianapolis", "seed": 42, "player_telemetry": false, "ai_telemetry": false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	root.add_child(main)
	main.set_physics_process(false)
	main.player.set_physics_process(false)
	main.qualifying_control.set_physics_process(false)
	main.lap_timing.set_physics_process(false)
	var timing = main.lap_timing
	var entry: Dictionary = timing.entries[0]
	# Recorded player pit-exit crossing: inside the 20 m finish gate width,
	# before the exit route bypasses the official Turn 1 and Turn 2 gates.
	entry.previous = Vector3(204.290588, 0.159566, 335.998932)
	check(main.track_data.contains_pit_lane(entry.previous), "Recorded crossing lies on the pit exit")
	timing.sample(entry, Vector3(204.473007, 0.159566, 335.999237), 58.841667, 58.850000)
	check(not entry.armed, "Pit-exit finish crossing must not begin warm-up")
	# The actual pit exit rejoins after Turn 2. Finishing that out-lap is legal.
	for gate in [3, 4, 5, 0]:
		cross_gate(timing, entry, gate, 100.0+gate)
	check(entry.armed and entry.laps == 0, "First racing-surface finish crossing starts warm-up")
	check(not main.qualifying_control.ending, "Out-lap does not end the attempt")
	for lap in range(3):
		for gate in range(1, timing.gates.size()):
			cross_gate(timing, entry, gate, 100.0+lap*40.0+gate*5.0)
		cross_gate(timing, entry, 0, 140.0+lap*40.0)
		if lap == 0:
			check(entry.qualifying_laps.is_empty(), "Warm-up excluded")
			check(not main.qualifying_control.ending, "Warm-up does not end the attempt")
		elif lap == 1:
			check(entry.qualifying_laps.size() == 1, "First flying lap recorded")
			check(not main.qualifying_control.ending, "Second flying lap remains available")
	check(is_equal_approx(entry.qualifying_total, 80.0), "Both flying laps decide the result")
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("QUALIFYING PIT EXIT CHECK PASSED: Indy player pit exit, out-lap, warm-up and two flying laps.")
	main.free()
	quit(0 if failures.is_empty() else 1)

func cross_gate(timing: Node, entry: Dictionary, index: int, at: float) -> void:
	var gate: Dictionary = timing.gates[index]
	var center := Vector3(gate.point[0], gate.point[1], gate.point[2])
	var normal := Vector3(gate.normal[0], gate.normal[1], gate.normal[2])
	entry.previous = center-normal
	timing.sample(entry, center+normal, at-0.1, at+0.1)
