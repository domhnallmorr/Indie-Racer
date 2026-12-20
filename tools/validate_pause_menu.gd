extends SceneTree
## Route input through the viewport so the live UI, pit monitor and pause menu
## have the same opportunity to consume shortcuts as they do during play.
const SESSION := "res://game/main/main.tscn"
const Wake = preload("res://game/vehicle/dirty_air_wake.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func key(code: Key, echo := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		event.echo = echo and pressed
		root.push_input(event)

func click(button: Button, double := false) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		event.double_click = double and pressed
		root.push_input(event, true)

func start(mode: String, watch := false) -> void:
	root.set_meta("roster_selection", {
		"file": "res://content/rosters/icr2_test/manifest.json", "seed": 42,
		"session_mode": mode, "spectator": watch, "track_id": "mile_oval",
		"ai_telemetry": false, "player_telemetry": false, "race_laps": 12,
		"qualifying_grid": ["West", "player"], "incident_mode": "off",
	})
	change_scene_to_file(SESSION)
	await scene_changed
	await process_frame

func run() -> void:
	await start("practice")
	var main = current_scene
	var menu = main.get_node("PauseMenu")
	var ui = main.get_node("HUD/RaceUI")
	var pit = main.get_node("PitMonitor")
	pit.open()
	key(KEY_P)
	check(paused and menu.visible and menu.get_node("%Resume").has_focus(), "Pause over pit monitor")
	key(KEY_P, true)
	check(paused, "Key repeat cannot resume")
	key(KEY_ESCAPE)
	check(not paused and pit.focused and pit.setup_button.has_focus(), "Resume restores monitor focus")
	key(KEY_ESCAPE)
	check(not pit.focused and not paused, "Escape backs out of the pit monitor first")
	for shortcut in [KEY_9, KEY_F10, KEY_F12]:
		key(shortcut)
		key(KEY_PAUSE)
		check(paused and ui.visible and not main.player.driving_enabled, "Pause over live panel")
		key(KEY_PAUSE)
		key(KEY_ESCAPE)
		check(not paused and not ui.visible and main.player.driving_enabled, "Escape closes live panel")
	var counter = main.get_node("HUD/FPSCounter")
	counter.last_frame_usec = 1234
	key(KEY_ESCAPE)
	var remaining: float = main.session.remaining_seconds
	var clock: float = main.lap_timing.clock
	key(KEY_F4)
	key(KEY_F10)
	await process_frame
	await process_frame
	check(paused and main.session.remaining_seconds == remaining and main.lap_timing.clock == clock, "Practice and lap clocks freeze")
	check(not ui.visible and main.get_node("HUD/BlackBox").active_page == 0, "Session shortcuts blocked")
	check(counter.last_frame_usec == 0, "Pause excluded from frame diagnostics")
	check(root.get_visible_rect().encloses(menu.get_node("Center/Panel").get_global_rect()), "Pause menu fits")
	key(KEY_DOWN)
	if menu.get_node("%Replay").has_focus():
		key(KEY_DOWN)
	key(KEY_ENTER)
	check(menu.get_node("%Cancel").has_focus() and paused, "Restart defaults to Cancel")
	key(KEY_ESCAPE)
	check(paused and menu.get_node("%Restart").has_focus(), "Escape cancels restart")
	await process_frame
	click(menu.get_node("%Weekend"))
	await process_frame
	click(menu.get_node("%Confirm"), true)
	check(paused and menu.get_node("%Confirmation").visible, "Double click cannot leave the session")
	click(menu.get_node("%Cancel"))
	check(paused and menu.get_node("%Actions").visible, "Clicking Cancel returns to the paused session")
	key(KEY_P)
	await process_frame
	await process_frame
	check(not paused and main.lap_timing.clock > clock and main.session.remaining_seconds < remaining, "Both clocks resume")

	await start("race")
	main = current_scene
	menu = main.get_node("PauseMenu")
	var grid: Array = main.grid_ids.duplicate()
	var ai = main.ai_cars[0]
	for frame in range(600):
		await physics_frame
	var radio = main.get_node("SpotterAudio").voice
	var clip := AudioStreamWAV.new()
	clip.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(32000)
	clip.data = data
	radio.stream = clip
	radio.play()
	var pose: Transform3D = ai.global_transform
	var fuel: float = main.player_state.fuel_gal
	var samples := Wake.sample_count(ai)
	key(KEY_ESCAPE)
	for frame in range(90):
		await physics_frame
	check(paused and pose == ai.global_transform and main.player_state.fuel_gal == fuel, "Formation and fuel freeze")
	check(radio.stream_paused, "Spotter audio pauses")
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://builds/ui")
		root.get_texture().get_image().save_png("res://builds/ui/paused.png")
		menu.get_node("%Weekend").pressed.emit()
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://builds/ui/paused-confirm.png")
		key(KEY_ESCAPE)
		menu.get_node("%Resume").grab_focus()
	key(KEY_ENTER)
	check(not paused and not radio.stream_paused, "Enter resumes driving and audio")
	for frame in range(4):
		await physics_frame
	check(pose != ai.global_transform, "AI moves again")
	check(samples > 1 and Wake.sample_count(ai) >= samples, "A long pause preserves the recent car path")
	main.session.show_green()
	key(KEY_P)
	key(KEY_F8)
	check(paused and not main.race_control.active(), "Manual caution blocked during pause")
	menu.get_node("%Restart").pressed.emit()
	menu.get_node("%Confirm").pressed.emit()
	await scene_changed
	main = current_scene
	check(not paused and main.session.status == main.session.Status.FORMATION and main.grid_ids == grid and main.active_seed == 42, "Restart retains seed and grid")
	main.session.show_green()
	main.session.show_checkered(1.0)
	key(KEY_ESCAPE)
	check(not paused and main.session.status == main.session.Status.FINISHED, "Escape still opens cooldown results")
	await scene_changed

	var normal_scale := Engine.time_scale
	var normal_hz := Engine.physics_ticks_per_second
	await start("qualifying", true)
	main = current_scene
	menu = main.get_node("PauseMenu")
	key(KEY_F7)
	key(KEY_P)
	var seconds: float = main.qualifying_control.attempt_seconds
	key(KEY_F7)
	await process_frame
	await process_frame
	check(paused and main.qualifying_control.attempt_seconds == seconds and main.qualifying_control.fast_forward, "Spectator qualifying holds at 8x")
	key(KEY_ESCAPE)
	check(not paused and Engine.time_scale == normal_scale * 8 and Engine.physics_ticks_per_second == normal_hz * 8, "Fast forward preserved")
	key(KEY_ESCAPE)
	menu.get_node("%Weekend").pressed.emit()
	check(paused and menu.get_node("%Cancel").has_focus(), "Leaving defaults to Cancel")
	menu.get_node("%Confirm").pressed.emit()
	await scene_changed
	check(not paused and current_scene.current_screen == current_scene.Screen.WEEKEND, "Return to a running weekend menu")
	check(Engine.time_scale == normal_scale and Engine.physics_ticks_per_second == normal_hz, "Qualifying restores normal rates on exit")
	if failures.is_empty():
		print("PAUSE MENU PASSED")
	quit(0 if failures.is_empty() else 1)
