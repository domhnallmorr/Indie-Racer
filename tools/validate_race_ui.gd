extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func check_fuel_warning(main, black_box) -> void:
	var dash = main.player.get_node("Cockpit").dashboard
	var state = main.player_state
	var burn: float = state.fuel_per_lap_gal
	var saved_fuel: float = state.fuel_gal
	state.fuel_gal = 2.9 * burn
	dash.refresh()
	check(dash.fuel_inverted(), "LCD warns below three green laps")
	state.adjust_fuel_mix(2)
	black_box.refresh()
	dash.refresh()
	check(not dash.readouts.low_fuel and black_box.fuel_values["Remaining"].modulate == Color.WHITE, "Extra Lean clears both warnings at the same fuel load")
	state.adjust_fuel_mix(-2)
	state.fuel_gal = burn
	dash.refresh()
	dash._process(0.5)
	check(dash.fuel_inverted() and not dash.readouts.critical_fuel, "One lap keeps a steady warning")
	state.fuel_gal = 0.99 * burn
	dash.refresh()
	check(dash.readouts.critical_fuel and dash.fuel_inverted(), "Below one lap starts inverted")
	dash._process(0.5)
	check(not dash.fuel_inverted() and dash.readouts.low_fuel and dash.readouts.fuel == state.fuel_gal, "Critical warning keeps the quantity visible")
	dash._process(0.5)
	check(dash.fuel_inverted(), "Critical warning repeats once per second")
	state.fuel_gal = 3.0 * burn
	dash.refresh()
	check(not dash.readouts.low_fuel and not dash.fuel_inverted(), "Refuelling to three laps restores the normal readout")
	state.fuel_gal = saved_fuel
	black_box.refresh()
	dash.refresh()

func validate() -> void:
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	root.add_child(main)
	await process_frame
	var ui = main.get_node("HUD/RaceUI")
	var compact = main.get_node("HUD/Panel")
	var black_box = main.get_node("HUD/BlackBox")
	var spotter_hud = main.get_node("HUD/Spotter")
	var radio = main.get_node("SpotterAudio")
	var track = main.get_node("MileOval")
	var pit_pose: Transform3D = track.global_transform * main.track_data.pit_box_transform()
	var track_pose: Transform3D = track.global_transform * main.track_data.grid_transform(0)
	check(not spotter_hud.visible, "Spotter starts quiet with no traffic")
	var clip := AudioStreamWAV.new()
	var samples := PackedByteArray()
	samples.resize(8000)
	clip.mix_rate = 8000
	clip.data = samples
	radio.banks[radio.GREEN_FLAG] = [clip]
	radio.banks[radio.OUTSIDE] = [clip]
	main.player.global_transform = pit_pose
	main._update_pit_state()
	check(main.player_state.is_in_pit_lane and not radio.play_event(radio.GREEN_FLAG, true), "Pit lane blocks priority radio calls")
	main._update_hud()
	check(compact.display.has("limiter") and compact.display.flag == main.session.clock_text() + " LEFT", "Practice shows the countdown and pit limiter")
	main.player.global_transform = track_pose
	main._update_pit_state()
	main._update_hud()
	check(not compact.display.has("limiter") and compact.display.place == 1, "On track the limiter clears and the HUD retains position")
	var nearby := Node3D.new()
	main.add_child(nearby)
	nearby.global_position = main.player.global_position + main.player.global_basis.x * 8.0
	main.ai_cars.append(nearby)
	spotter_hud._physics_process(0.1)
	check(spotter_hud.visible and spotter_hud.label.text.contains("CAR RIGHT"), "Spotter displays traffic across multiple lanes")
	check(radio.current_event == radio.OUTSIDE and radio.voice.playing, "Radio calls traffic across multiple lanes")
	check(radio.play_event(radio.GREEN_FLAG, true) and radio.voice.playing, "Radio plays after pit exit")
	main.player.global_transform = pit_pose
	main._update_pit_state()
	nearby.global_position = main.player.global_position + main.player.global_basis.x * 3.0
	spotter_hud._physics_process(0.1)
	check(not spotter_hud.visible and spotter_hud.spotter.occupied_sides == 0, "Pit entry hides and resets the traffic warning")
	check(not radio.voice.playing and not radio.clear_armed, "Pit entry stops playback and disarms the clear call")
	main.player.global_transform = track_pose
	main._update_pit_state()
	main.ai_cars.erase(nearby)
	spotter_hud._physics_process(0.1)
	check(not spotter_hud.visible, "Pit exit without traffic does not show a stale clear warning")
	nearby.global_position = main.player.global_position + main.player.global_basis.x * 3.0
	main.ai_cars.append(nearby)
	spotter_hud._physics_process(0.1)
	check(spotter_hud.visible and spotter_hud.label.text.contains("CAR RIGHT"), "Pit exit restores traffic warnings")
	var left := Node3D.new()
	main.add_child(left)
	left.global_position = main.player.global_position - main.player.global_basis.x * 3.0
	main.ai_cars.append(left)
	spotter_hud._physics_process(0.1)
	check(spotter_hud.label.text == "THREE WIDE" and spotter_hud.clear_seconds == 0.0, "Both sides immediately warn three wide")
	main.ai_cars.erase(nearby)
	spotter_hud._physics_process(0.5)
	check(spotter_hud.label.text == "CAR LEFT" and spotter_hud.clear_seconds > 0.0, "Right clears while the left warning stays active")
	spotter_hud._physics_process(2.1)
	check(spotter_hud.visible and spotter_hud.clear_seconds == 0.0 and spotter_hud.modulate.a == 1.0, "Partial clearance expires without fading the remaining warning")
	main.ai_cars.append(nearby)
	spotter_hud._physics_process(0.1)
	main.ai_cars.erase(left)
	main.ai_cars.erase(nearby)
	spotter_hud._physics_process(0.5)
	check(spotter_hud.visible and spotter_hud.label.text == "ALL CLEAR", "Both sides clearing together shows all clear")
	spotter_hud._physics_process(1.85)
	check(spotter_hud.modulate.a > 0.0 and spotter_hud.modulate.a < 1.0, "Clear fades at the end of the two-second notice")
	main.ai_cars.append(nearby)
	spotter_hud._physics_process(0.1)
	check(spotter_hud.label.text == "CAR RIGHT" and spotter_hud.modulate.a == 1.0, "New overlap interrupts the fade at full opacity")
	main.ai_cars.erase(nearby)
	spotter_hud._physics_process(0.5)
	check(spotter_hud.label.text == "CLEAR RIGHT", "Single-side clearance names the side")
	spotter_hud._physics_process(2.0)
	check(not spotter_hud.visible, "Clear disappears after two seconds")
	left.queue_free()
	main.ai_cars.append(nearby)
	spotter_hud._physics_process(0.1)
	ui.open_page("timing")
	spotter_hud._physics_process(0.1)
	check(not spotter_hud.visible and spotter_hud.spotter.occupied_sides == 0, "Menu suppresses and resets spotter")
	ui.close_shell()
	main.ai_cars.erase(nearby)
	nearby.queue_free()
	check(black_box.visible and black_box.active_page == 0,"Black box starts on Lap Timing")
	for index in range(6):
		var event := InputEventKey.new()
		event.keycode = KEY_F1 + index
		event.pressed = true
		black_box._unhandled_input(event)
		check(black_box.active_page == index and main.player.driving_enabled,"Black box shortcuts preserve driving input")
		check(black_box.size.x == 320 and black_box.size.y <= 240, "Compact page fits beside the dash")
	black_box._update_hover(Vector2(50, 20))
	check(black_box.navigation.visible, "Hover exposes clickable tabs")
	black_box._update_hover(Vector2(50, -14))
	check(black_box.navigation.visible, "Tabs stay visible as the pointer moves onto them")
	black_box.tabs[0].pressed.emit()
	black_box._update_hover(Vector2(-20, 20))
	check(not black_box.navigation.visible, "Tabs clear when the pointer leaves")
	check(black_box.active_page == 0,"Clickable tabs change the black box page")
	var entry: Dictionary = main.lap_timing.entries[0]
	entry.armed = true
	entry.laps = 2
	entry.started = 10.0
	entry.last = 21.25
	entry.best = 20.5
	main.lap_timing.clock = 15.0
	black_box.refresh()
	check(black_box.lap_values["Current"].text == "0:05.000","Black box shows live current lap")
	check(black_box.lap_values["Last"].text == "0:21.250" and black_box.lap_values["Best"].text == "0:20.500","Black box shows completed lap times")
	main.player_state.fuel_gal = main.player_state.fuel_per_lap_gal * 2.0
	black_box.select_page(3)
	check(black_box.fuel_values["Est. laps left"].text == "2.0","Fuel range uses actual remaining fuel")
	check(black_box.fuel_values["Remaining"].modulate.g < 0.5,"Low fuel is highlighted")
	check_fuel_warning(main, black_box)
	main.session.start_race(10)
	black_box.refresh()
	main._update_hud()
	check(compact.display.flag == "FORMATION" and compact.display.lap == "—", "Formation waits for the green before counting laps")
	check(black_box.lap_values["Lap"].text == "—","Formation does not claim a timed lap")
	main.session.show_green()
	entry.laps = 2
	black_box.refresh()
	check(black_box.lap_values["To go"].text == "8","Race displays remaining laps")
	for index in range(7):
		var opponent := Node3D.new()
		main.add_child(opponent)
		var result := entry.duplicate()
		result.car = opponent
		result.name = "Opponent %d" % index
		result.laps = 3
		result.order = index + 1
		main.lap_timing.entries.append(result)
	black_box.select_page(1)
	check(black_box.standing_rows[4][1].text == "Player","Full field keeps the player visible near the back")
	check(black_box.standing_numbers[4].text == "01" and black_box.standing_rows[4][2].text == "0.000", "Player plate and relative reference")
	black_box._update_hover(Vector2(50, 20))
	check(black_box.standings_navigation.visible and black_box.standing_rows[4][4].visible, "F2 hover exposes scroll controls and pit history")
	black_box._update_hover(Vector2(-20, 20))
	check(not black_box.standing_rows[4][4].visible and black_box.standing_numbers[4].visible, "F2 returns to compact number plates")
	check(black_box.lap_values["Position"].text == "8 / 8","Race position uses the complete field")
	main.player.get_node("Cockpit").activate()
	main._update_hud()
	check(compact.display.flag == "GREEN FLAG" and compact.display.lap == "3" and compact.display.total == 10, "Green reports the current race lap")
	check(compact.display.place == 8 and compact.display.count == 8 and not compact.notes.visible, "Clean cockpit agrees with standings without extra rows")
	check(compact.size == Vector2(248, 68), "Green layout keeps the mirror clear")
	black_box.navigate("screen_up")
	check(black_box.displayed_first == 2,"Wheel screen up scrolls standings by one row")
	black_box.navigate("screen_down")
	check(black_box.displayed_first == 3,"Wheel screen down scrolls standings by one row")
	black_box.navigate("screen_down")
	check(black_box.displayed_first == 3,"Wheel scrolling stops at the last standings row")
	for unused in range(10):
		black_box.navigate("screen_up")
	check(black_box.displayed_first == 0,"Wheel scrolling stops at the first standings row")
	main.session.finish_race()
	black_box.refresh()
	check(black_box.lap_values["To go"].text == "0","Finished race has zero laps to go")
	main.lap_timing.entries.resize(1)
	main.session.start_practice()
	black_box.select_page(3)
	check(not ui.visible and compact.visible,"Driving starts with the compact HUD")
	for page_name in ["session","timing","controls","diagnostics"]:
		ui.open_page(page_name)
		check(ui.visible and ui.active_page == page_name,"Navigation opens "+page_name)
		check(not compact.visible and not main.player.driving_enabled,"Open screens suppress driving and the compact HUD")
		check(not black_box.visible,"Full menu hides the black box")
		var visible_pages := 0
		for page in ui.pages.values():
			visible_pages += int(page.visible)
		check(visible_pages == 1,"Exactly one content screen is visible")
	ui.close_shell()
	check(not ui.visible and compact.visible and main.player.driving_enabled,"Drive restores the compact HUD and player input")
	check(black_box.visible and black_box.active_page == 3,"Drive restores the selected black box page")
	ui.open_page("timing")
	ui.toggle_page("timing")
	check(not ui.visible,"Selecting the active screen toggles back to driving")
	var wheel_panel = main.player.wheel_input.panel
	check(wheel_panel.is_ancestor_of(ui) == false,"Wheel setup remains owned by the input controller")
	check(wheel_panel.get_parent() == ui.pages["controls"].wheel_host,"Wheel setup is embedded in the controls screen")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("RACE UI PASSED: compact HUD, page navigation, driving suppression and embedded controls.")
	quit(0 if failures.is_empty() else 1)
