extends SceneTree
## Controlled physical positions on the offset start line of the mile oval.
var failures: Array[String] = []
var main: Node
var finish: float

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func place(entry: Dictionary, metres: float, laps: int) -> void:
	var control = main.race_control
	var point: Vector3 = control.circuit.sample_baked(fposmod(finish + metres, control.length))
	entry.car.global_position = main.get_node("MileOval").to_global(point)
	entry.car.speed_mps = 50.0
	entry.car.player_state.is_in_pit_lane = false
	entry.previous = point
	entry.armed = true
	entry.laps = laps
	entry.expected = 1 if metres >= 0 else 0

func run() -> void:
	root.set_meta("roster_selection", {"file":"res://content/rosters/icr2_test/manifest.json",
		"session_mode":"race", "race_laps":100, "seed":42, "ai_telemetry":false, "player_telemetry":false})
	main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.status = main.session.Status.RUNNING
	var timing = main.lap_timing
	var p: Array = timing.gates[0].point
	finish = main.race_control.circuit.get_closest_offset(Vector3(p[0], p[1], p[2]))
	var player: Dictionary = timing.entries[0]
	var slower: Dictionary = timing.entries[1]
	var faster: Dictionary = timing.entries[2]
	var panel = main.get_node("HUD/BlackBox")
	main.player.get_node("Cockpit").active = true
	timing.clock = 10.0
	place(player, -15.0, 10)
	place(slower, -5.0, 9)
	place(faster, -20.0, 11)
	panel.select_page(2)
	main._update_hud()
	var hud = main.get_node("HUD/Panel")
	check(hud.display.get("leaders", []).size() == 3, "Cockpit displays top three")
	check(panel.leaders[0].gap == "~0.10 BACK" and panel.leaders[0].laps == "0L", "Leader about to lap player")
	check(panel.leaders[1].gap == "YOU" and panel.leaders[2].laps == "0L", "Player has yet to lap P3")
	var rows: Array = panel.relative_rows
	check(rows.size() == 3, "All three cars on track")
	if rows.size() == 3:
		check(rows[0].entry.car == slower.car and rows[0].position == 3 and rows[0].laps == -1, "Lapped P3 physically ahead of P2")
		check(rows[1].entry.car == main.player and rows[1].gap == "0.00", "Player separates traffic")
		check(rows[2].entry.car == faster.car and rows[2].position == 1 and rows[2].laps == 1, "Leader physically behind")
		check(rows[0].gap == "~-0.20" and rows[2].gap == "~+0.10", "Signed initial estimates")
	for i in range(1, 5):
		timing.clock = 10.0 + i * 0.1
		place(player, -15 + 5 * i, 11 if i >= 3 else 10)
		place(slower, -5 + 5 * i, 10)
		place(faster, -20 + 5 * i, 12 if i == 4 else 11)
		panel.refresh()
		rows = panel.relative_rows
		check(rows[0].laps == -1 and rows[2].laps == 1, "Lap colours stable through start/finish %d" % i)
	check(rows[0].gap == "-0.20" and rows[2].gap == "+0.10", "Measured passage gaps across stripe")
	check(panel.leaders[0].gap == "0.10 BACK" and panel.leaders[0].laps == "0L", "Measured leader gap across stripe")
	timing.clock += 0.1
	place(player, 10, 11)
	place(slower, 17.5, 10)
	slower.car.speed_mps = 25.0
	panel.refresh()
	check(panel.relative_rows[0].gap == "-0.20", "Uses actual passage time during braking")
	timing.clock += 0.1
	place(player, 20, 11)
	place(slower, 19, 10)
	panel.refresh()
	check(panel.relative_rows[0].entry.car == main.player and panel.relative_rows[1].entry.car == slower.car, "Overtake reorders traffic before next timing gate")
	check(panel.leaders[2].laps == "+1L", "Player has lapped P3")
	place(player, 2, 11)
	place(slower, -2, 10)
	faster.car.player_state.is_in_pit_lane = true
	panel.refresh()
	check(panel.relative_rows.size() == 2 and panel.relative_rows[1].laps == 0, "Pit traffic excluded and same lap across the stripe")
	place(player, -1, 0)
	player.armed = false
	place(slower, 3, 0)
	panel.refresh()
	check(panel.relative_rows[0].laps == 0, "First green crossing does not create a spurious lap lead")
	place(player, 1, 8)
	place(slower, 12, 6)
	panel.refresh()
	check(panel.relative_rows[0].laps == -2, "Multiple laps down remain distinguishable")
	slower.retired = true
	panel.refresh()
	check(panel.relative_rows.size() == 1, "Retired cars excluded")
	slower.retired = false
	panel.select_page(0)
	place(player, -5, 10)
	place(faster, 5, 12)
	panel.refresh()
	check(panel.leaders[0].laps == "-1L" and panel.leaders[0].gap.ends_with(" AHEAD"), "Leader just lapped player across stripe")
	place(player, 10, 11)
	panel.refresh()
	check(panel.leaders[0].laps == "0L" and panel.leaders[0].gap.ends_with(" BACK"), "Player regained lap with F3 closed")
	main.session.session_type = main.session.SessionType.PRACTICE
	place(slower, 20, 1)
	panel.refresh()
	check(panel.relative_rows[0].laps == 0, "Practice lap counts are not scored deficits")
	main.free()
	print("TRACK RELATIVE: %d failure(s)" % failures.size())
	quit(0 if failures.is_empty() else 1)
