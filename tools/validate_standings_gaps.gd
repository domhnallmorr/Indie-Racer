extends SceneTree
class TimingCar extends Node3D:
	var player_state: Node

var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _initialize() -> void:
	call_deferred("run")

func cross(timing: Node, entry: Dictionary, gate_index: int, at: float) -> void:
	var gate: Dictionary = timing.gates[gate_index]
	var center := Vector3(gate.point[0],.1,gate.point[2])
	var normal := Vector3(gate.normal[0],0,gate.normal[2])
	entry.previous = center-normal*2
	timing.sample(entry,center+normal*2,at-1,at+1)

func lap(timing: Node, entry: Dictionary, at: float) -> void:
	for gate in [1,2,3,0]: cross(timing,entry,gate,at if gate == 0 else at-4+gate)

func run() -> void:
	root.size = Vector2i(1280,720)
	root.set_meta("roster_selection",{"track_id":"michigan","session_mode":"private_testing","seed":123,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.player.set_physics_process(false)
	var timing = main.lap_timing
	timing.set_physics_process(false)
	main.session.session_type = main.session.SessionType.RACE
	var player: Dictionary = timing.entries[0]
	var rival: Dictionary = player.duplicate(true)
	cross(timing,player,0,10)
	cross(timing,rival,0,12)
	lap(timing,player,40)
	lap(timing,rival,43.25)
	var other := Node3D.new()
	main.add_child(other)
	rival.car = other
	check(timing.gap_to_player(rival,player) == "+3.250","Measured trailing gap")
	check(timing.gap_to_player(player,rival) == "-3.250","Measured leading gap")
	check(timing.gap_to_player(player,player) == "PLAYER","Player reference marked")
	timing.clock = 60
	rival.previous += Vector3(10,0,0)
	check(timing.gap_to_player(rival,player) == "+3.250","Gap remains fixed between line crossings")
	lap(timing,player,70)
	check(timing.gap_to_player(rival,player) == "+3.250","Wait for matching scored lap")
	rival.car = main.player
	lap(timing,rival,74.5)
	rival.car = other
	check(timing.gap_to_player(rival,player) == "+4.500","Gap updates at next matching line crossing")
	var empty := rival.duplicate(true)
	empty.line_crossings = {}
	check(timing.gap_to_player(empty,player) == "—","No invented gap without measured crossing")
	rival.retired = true
	check(timing.gap_to_player(rival,player) == "OUT","Retirement shown")
	rival.retired = false
	# Exercise the visible five-row window with a full synthetic timing field.
	main.race_control.set_physics_process(false)
	timing.entries.clear()
	for i in range(12):
		var entry := player if i == 6 else player.duplicate(true)
		entry.order = i
		entry.name = "Driver %d" % i
		if i != 6:
			var car := TimingCar.new()
			main.add_child(car)
			entry.car = car
		timing.entries.append(entry)
	var box = main.get_node("HUD/BlackBox")
	box.select_page(1)
	check(box.displayed_first == 4,"Standings initially follows player")
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_UP
	box._unhandled_input(event)
	check(box.displayed_first == 3,"Up key scrolls standings")
	box.scroll_standings(-100)
	check(box.displayed_first == 0 and box.scroll_up.disabled,"Top bound")
	box.scroll_standings(100)
	check(box.displayed_first == 7 and box.standing_rows[4][0].text == "12" and box.scroll_down.disabled,"Full field accessible with lower bound")
	box.refresh()
	check(box.displayed_first == 7,"Refresh preserves manual scroll")
	box._follow_player()
	check(box.displayed_first == 4 and box.follow_player.disabled,"Resume player tracking")
	box._update_hover(Vector2(20, 50))
	box.set_process(false)
	check(main.player.driving_enabled,"Scrolling retains driving")
	for i in range(3): await process_frame
	var pit_cell: Label = box.standing_rows[4][4]
	check(pit_cell.is_visible_in_tree() and pit_cell.get_global_rect().end.y <= box.get_global_rect().end.y,"Pit column fits the expanded view")
	check(pit_cell.get_global_rect().end.x <= box.get_global_rect().end.x,"Pit column fits within the panel")
	check(box.standing_rows[2][4].text == "-","Pit shows a dash before service")
	main.player_state.start_refuelling(11.5, 10.0, false)
	box.refresh()
	check(box.standing_rows[2][4].text == "0","Fuel-only service starts the pit count")
	check(box.standing_rows[1][4].text == "-","Pit history belongs to the serviced car")
	main.player_state._physics_process(main.player_state.service_duration_seconds)
	lap(timing,player,100)
	box.refresh()
	check(box.standing_rows[0][4].text == "1","Pit count advances on the car's next scored lap")
	main.player_state.start_refuelling(11.5)
	box.refresh()
	check(box.standing_rows[0][4].text == "0","A later stop resets the pit count")
	timing.reset_for_race()
	check(timing.entries[0].line_crossings.is_empty(),"Race restart clears old gaps")
	check(not player.has("last_pit_lap"),"Race restart clears pit history")
	main.free()
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("STANDINGS PASSED: measured gaps, pit history, scroll bounds, follow mode and layout.")
	quit(0 if failures.is_empty() else 1)
