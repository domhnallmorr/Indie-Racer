extends SceneTree
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)

func cross_gate(timing: Node, entry: Dictionary, gate_index: int, at: float, reverse := false) -> void:
	var gate: Dictionary = timing.gates[gate_index]
	var center := Vector3(gate.point[0],.1,gate.point[2])
	var normal := Vector3(gate.normal[0],0,gate.normal[2])
	if reverse:
		normal = -normal
	entry.previous = center-normal*2
	timing.sample(entry,center+normal*2,at-1,at+1)

func validate() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 8
	root.set_meta("roster_selection",{"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var timing = main.lap_timing
	var entry: Dictionary = timing.entries[0]
	var monitor = main.get_node("PitMonitor")
	monitor.open()
	monitor.timing_button.pressed.emit()
	check(monitor.timing_page.visible and not monitor.tabs.visible,"Timing opens from monitor home")
	check(monitor.timing_panel.rows[2].text == timing.format_lap(0.0),"Monitor shows a placeholder before the first timed lap")
	entry.previous = Vector3(60,.1,101)
	timing.sample(entry,Vector3(64,.1,101),0,1)
	check(not entry.armed,"Pit lane does not cross race timing gate")
	cross_gate(timing,entry,0,1)
	check(entry.laps == 0 and entry.armed,"Out-lap arms timer without increment")
	for gate in [1,2,3,0]:
		cross_gate(timing,entry,gate,21 if gate == 0 else 1+gate*5)
	check(entry.laps == 1 and is_equal_approx(entry.last,20),"Full lap measured with interpolated crossing")
	cross_gate(timing,entry,0,23,true)
	cross_gate(timing,entry,0,25)
	check(entry.laps == 1,"Reverse and recross gives no lap")
	cross_gate(timing,entry,0,30)
	check(entry.laps == 1,"Skipping checkpoints gives no lap")
	for gate in [1,2,3,0]:
		cross_gate(timing,entry,gate,40 if gate == 0 else 30+gate*2)
	check(entry.laps == 2 and is_equal_approx(entry.best,10),"Faster lap updates personal best")
	timing.invalidate(main.player)
	check(not entry.armed and entry.laps == 2 and entry.best == 10,"Reset preserves results and invalidates current lap")
	check(timing.standings()[0].name == "Player","Practice ranks timed driver first")
	check(timing.format_lap(119.9999) == "2:00.000","Millisecond rollover formatting")
	monitor.timing_panel._process(.2)
	check(monitor.timing_panel.rows[2].text == timing.format_lap(10.0),"Monitor refreshes after a scored lap")
	var leader: Dictionary = timing.entries[1]
	var leader_crossings := [50.0, 53.0, 56.0, 58.0, 59.0]
	for i in range(leader_crossings.size()):
		cross_gate(timing, leader, i % timing.gates.size(), leader_crossings[i])
	check(timing.standings()[0] == leader, "Practice comparison uses the session leader's best lap")
	cross_gate(timing,entry,0,60.0)
	cross_gate(timing,entry,1,62.5)
	timing.clock = 63.0
	var race_ui = main.get_node("HUD/RaceUI")
	var graphics = main.get_node("HUD/TVTiming")
	race_ui._update_driving_panels()
	graphics._refresh()
	var lap: Dictionary = graphics.live_lap
	check(graphics.show_live_lap and graphics.lap_phase == "LAP 3", "Practice shows the current lap in the driving HUD")
	check(lap.split == 1 and lap.elapsed == 3.0, "Lap clock keeps running past the latest checkpoint")
	check(is_equal_approx(lap.best_delta, 0.5) and is_equal_approx(lap.leader_delta, -0.5), "Checkpoint compares the same split against own best and leader")
	timing.invalidate(main.player)
	graphics._refresh()
	check(not is_finite(graphics.live_lap.elapsed) and not is_finite(graphics.live_lap.best_delta), "Invalidation clears live timing")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	monitor._input(escape)
	check(monitor.home.visible and monitor.timing_button.has_focus(),"Escape returns from timing to its home button")
	monitor.close()
	# Test lap timing independently of the randomized seven-minute departure window.
	for i in range(main.ai_cars.size()):
		main.ai_cars[i].get_node("Driver").release_delay = float(i)*6.0
	# Restore player results before live simulation and render.
	timing.reset_for_race()
	var panel = race_ui.get_node("Shell/Layout/Content/Pages/TimingPanel")
	race_ui.toggle_page("timing")
	check(race_ui.visible and panel.visible,"9 opens timing screen")
	race_ui.toggle_page("timing")
	check(not race_ui.visible,"9 hides timing screen")
	for i in range(3000):
		await physics_frame
	for i in [1,2]:
		var result: Dictionary = timing.entries[i]
		check(result.laps >= 1 and result.best > 20 and result.best < 45,"AI completes a plausible timed lap: "+result.name)
		print("%s laps=%s best=%s last=%s" % [result.name,result.laps,timing.format_lap(result.best),timing.format_lap(result.last)])
	race_ui.open_page("timing")
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://builds/timing_panel.png")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TIMING CHECK PASSED: laps, best times, checkpoints, reverse/reset, ranking, toggle, live AI.")
	quit(0 if failures.is_empty() else 1)
