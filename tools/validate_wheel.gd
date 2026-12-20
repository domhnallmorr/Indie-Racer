extends SceneTree
const Wheel = preload("res://game/input/wheel_input.gd")
class TestWheel extends Wheel:
	func _ready() -> void:
		panel = PanelContainer.new()
		enabled = CheckButton.new()
		add_child(panel)
		add_child(enabled)
		panel.hide()
	func _device(binding: Dictionary) -> int:
		return 0 if binding.get("connected",false) else -1
	func axis_value(control: String) -> float:
		return .4 if control == "steer" and _device(bindings.get(control,{})) >= 0 else 0.0
func _initialize() -> void:
	assert(is_equal_approx(Wheel.normalize_axis(-1, [-1.0, 0.0, 1.0], "steer"), 1))
	assert(is_equal_approx(Wheel.normalize_axis(1, [-1.0, 0.0, 1.0], "steer"), -1))
	assert(is_zero_approx(Wheel.normalize_axis(0.2, [0.9, 0.2, -0.8], "steer")))
	assert(is_equal_approx(Wheel.normalize_axis(0.9, [0.9, 0.2, -0.8], "steer"), 1))
	assert(is_zero_approx(Wheel.normalize_axis(1, [1.0, -1.0], "throttle")))
	assert(is_equal_approx(Wheel.normalize_axis(-1, [1.0, -1.0], "throttle"), 1))
	assert(is_equal_approx(Wheel.normalize_axis(1, [0.0, 1.0], "throttle"), 1))
	assert(Wheel.normalize_axis(0.04, [0.0, 1.0], "throttle") > 0.0)
	assert(is_zero_approx(Wheel.normalize_axis(0.05, [0.0, 1.0], "brake")))
	assert(is_zero_approx(Wheel.normalize_axis(0.928, [1.0, -0.75], "brake")))
	assert(Wheel.normalize_axis(0.051, [0.0, 1.0], "brake") > 0.0)
	assert(is_equal_approx(Wheel.normalize_axis(0.98, [0.0, 1.0], "brake"), 1))
	call_deferred("check_scene")
func check_scene() -> void:
	for action in ["drive_accelerate","drive_brake","drive_left","drive_right"]:
		if not InputMap.has_action(action): InputMap.add_action(action)
	var fake := TestWheel.new()
	root.add_child(fake)
	fake.enabled.button_pressed = true
	fake.controls()
	assert(not fake.steering_from_wheel,"Enabled checkbox alone does not select direct steering")
	fake.bindings["steer"] = {"positions":[-1.0,0.0,1.0],"connected":true}
	assert(is_equal_approx(fake.controls().z,.4) and fake.steering_from_wheel,"Connected calibrated axis selects direct steering")
	Input.action_press("drive_left")
	assert(fake.controls().z == 1 and not fake.steering_from_wheel,"Keyboard override retains digital steering")
	Input.action_release("drive_left")
	fake.bindings.steer.connected = false
	assert(fake.controls().z == 0 and not fake.steering_from_wheel,"Disconnect releases the wheel and direct steering")
	fake.bindings.steer.connected = true
	fake.enabled.button_pressed = false
	fake.controls()
	assert(not fake.steering_from_wheel,"Disabled calibrated controls use digital steering")
	fake.enabled.button_pressed = true
	fake.panel.show()
	assert(fake.controls() == Vector3(0,1,0) and not fake.steering_from_wheel,"Setup safely clears the input source")
	fake.panel.hide()
	# The simulated wheel has no force-feedback telemetry backend.
	root.set_meta("roster_selection", {"player_telemetry":false, "ai_telemetry":false})
	var scene = load("res://game/main/main.tscn").instantiate()
	scene.ai_enabled = false
	root.add_child(scene)
	await process_frame
	var original_wheel = scene.player.wheel_input
	fake.player = scene.player
	fake.bindings.screen_next = {"connected":true,"button":5}
	var black_box = scene.get_node("HUD/BlackBox")
	var screen_event := InputEventJoypadButton.new()
	screen_event.device = 0
	screen_event.button_index = 5
	screen_event.pressed = true
	fake._input(screen_event)
	assert(black_box.active_page == 1,"Assigned wheel button selects next screen even in the pit stall")
	screen_event.pressed = false
	fake._input(screen_event)
	assert(black_box.active_page == 1,"Button release does not cycle screens")
	black_box.select_page(5)
	screen_event.pressed = true
	fake._input(screen_event)
	assert(black_box.active_page == 0,"Next screen wraps to Lap Timing")
	fake.apply_button("screen_previous")
	assert(black_box.active_page == 5,"Previous screen wraps to Tyre Loads")
	fake.apply_button("screen_up")
	assert(black_box.active_page == 5 and black_box.standings_first == -1,"Scroll does nothing on a non-scrollable page")
	fake.enabled.button_pressed = false
	fake._input(screen_event)
	assert(black_box.active_page == 5,"Disabled wheel cannot navigate screens")
	fake.enabled.button_pressed = true
	fake.bindings.screen_next.connected = false
	fake._input(screen_event)
	assert(black_box.active_page == 5,"Disconnected binding cannot navigate screens")
	fake.bindings.screen_next.connected = true
	var navigation_ui = scene.get_node("HUD/RaceUI")
	navigation_ui.open_page("controls")
	fake.apply_button("screen_next")
	assert(black_box.active_page == 5,"Menu blocks hidden black box navigation")
	navigation_ui.close_shell()
	var was_driving: bool = scene.player.driving_enabled
	scene.player.driving_enabled = true
	assert(scene.player.can_adjust_live_bars(),"Wheel test requires a car with live anti-roll bars")
	var rates = scene.player.sim.suspension.rate_model
	assert(rates.set_icr2_setup([1,1],rates.shock_settings,rates.camber_deg))
	var button := InputEventJoypadButton.new()
	button.device = 0
	button.button_index = 6
	var bar_actions := {
		"front_bar_softer": Vector2(.95,1), "front_bar_stiffer": Vector2(1,1),
		"rear_bar_stiffer": Vector2(1,1.05), "rear_bar_softer": Vector2(1,1),
	}
	for control: String in bar_actions:
		fake.bindings[control] = {"connected":true,"button":button.button_index}
		button.pressed = true
		fake._input(button)
		button.pressed = false
		fake._input(button)
		assert(Vector2(rates.bar_scales[0],rates.bar_scales[1]).is_equal_approx(bar_actions[control]),"A wheel press adjusts only its assigned bar and release does nothing")
		button.button_index += 1
	scene.player.wheel_input = fake
	scene.player._physics_process(1.0/60)
	assert(scene.player.sim.direct_steering,"Player physics routes calibrated wheel input to direct steering")
	fake.enabled.button_pressed = false
	scene.player._physics_process(1.0/60)
	assert(not scene.player.sim.direct_steering,"Player physics clears direct steering on keyboard fallback")
	scene.player.wheel_input = original_wheel
	scene.player.driving_enabled = was_driving
	fake.enabled.button_pressed = true
	fake.bindings.fuel_leaner = {"connected":true,"button":10}
	fake.bindings.fuel_richer = {"connected":true,"button":11}
	button.button_index = 10
	button.pressed = true
	var state = scene.player.player_state
	state.is_in_pit_lane = false
	state.is_in_pit_speed_zone = false
	state.set_engine_running(true)
	for start in [scene.session.start_practice, scene.session.start_private_testing, scene.session.start_qualifying]:
		start.call()
		black_box.select_page(0)
		button.button_index = 10
		fake._input(button)
		black_box.refresh()
		assert(black_box.active_page == 3 and black_box.mix_controls.visible and "Lean" in black_box.mix_label.text)
		assert(state.active_fuel_mix() == state.FuelMix.LEAN and is_equal_approx(state.fuel_power_scale(),.98))
		var before: float = state.fuel_gal
		state.consume_distance(state.fuel_reference_lap_m)
		assert(is_equal_approx(before-state.fuel_gal,state.fuel_per_lap_gal*.97))
		button.button_index = 11
		fake._input(button)
		assert(state.fuel_mix == state.FuelMix.NORMAL)
	button.button_index = 10
	scene.session.start_race()
	fake._input(button)
	button.pressed = false
	fake._input(button)
	assert(state.fuel_mix == state.FuelMix.LEAN and black_box.active_page == 3,"One press steps leaner and opens Fuel")
	navigation_ui.open_page("timing")
	button.pressed = true
	fake._input(button)
	assert(state.fuel_mix == state.FuelMix.LEAN,"Menus block mix changes")
	navigation_ui.close_shell()
	black_box.hide()
	button.button_index = 11
	fake._input(button)
	assert(state.fuel_mix == state.FuelMix.NORMAL and not black_box.visible,"Richer works with the HUD hidden")
	fake.free()
	var wheel = scene.get_node("DisplayCar").wheel_input
	# The calibration panel is embedded in the Controls page; showing the child
	# alone leaves it hidden under the closed UI shell.
	var race_ui = scene.get_node("HUD/RaceUI")
	race_ui.open_page("controls")
	assert(wheel.controls() == Vector3(0, 1, 0))
	for control: String in bar_actions:
		var found := false
		for button_control: Button in wheel.panel.find_children("*", "Button", true, false):
			if button_control.text == control.capitalize():
				button_control.pressed.emit()
				found = wheel.capture == control
				break
		assert(found,"Each bar control can start wheel button capture from the menu")
	check_mix_controls(wheel)
	var menu_wheel := Wheel.new()
	menu_wheel.menu_mode = true
	root.add_child(menu_wheel)
	check_mix_controls(menu_wheel)
	menu_wheel.free()
	var controls = race_ui.get_node("Shell/Layout/Content/Pages/ControlsPanel")
	var speed_help = controls.find_child("steering_assistance",true,false)
	assert(speed_help != null)
	speed_help.value = 0
	assert(is_equal_approx(scene.player.sim.steering_lock_at_speed(100),28.0),"Controls can select fixed steering mapping")
	speed_help.value = 100
	assert(is_equal_approx(scene.player.sim.steering_lock_at_speed(100),4.5),"Controls can restore speed-only mapping")
	race_ui.close_shell()
	assert(wheel.axis_value("missing") == 0)
	print("WHEEL VALIDATION PASSED: directions, inverted pedals, centre, setup braking, missing binding, screen navigation, fuel mix and live bars")
	quit()

func check_mix_controls(wheel: Wheel) -> void:
	for control in Wheel.MIX_CONTROLS:
		wheel.capture = ""
		for button: Button in wheel.panel.find_children("*", "Button", true, false):
			if button.text == Wheel.MIX_CONTROLS[control]:
				button.pressed.emit()
				break
		assert(wheel.capture == control and control in Wheel.BUTTON_CONTROLS,"Fuel mix buttons start assignment")
	wheel.capture = ""
