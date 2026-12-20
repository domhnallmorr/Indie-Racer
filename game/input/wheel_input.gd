extends CanvasLayer
## Per-control device bindings allow separate USB pedals. Calibration also handles inverted axes.
const SAVE_PATH := "user://wheel_controls.cfg"
const BroadcastCard = preload("res://game/ui/broadcast_settings_card.tscn")
const BUTTON_CONTROLS := [
	"shift_up", "shift_down", "screen_next", "screen_previous", "screen_up", "screen_down",
	"fuel_richer", "fuel_leaner",
	"front_bar_softer", "front_bar_stiffer", "rear_bar_softer", "rear_bar_stiffer",
]
const SCREEN_CONTROLS := {
	"screen_next": "Next screen (F1–F6)",
	"screen_previous": "Previous screen (F1–F6)",
	"screen_up": "Standings up (F2)",
	"screen_down": "Standings down (F2)",
}
const MIX_CONTROLS := {
	"fuel_richer": "Down (richer)",
	"fuel_leaner": "Up (leaner)",
}
const BAR_CONTROLS := {
	"front_bar_softer": Vector2i(0, -1),
	"front_bar_stiffer": Vector2i(0, 1),
	"rear_bar_softer": Vector2i(1, -1),
	"rear_bar_stiffer": Vector2i(1, 1),
}
var bindings: Dictionary = {}
var panel: PanelContainer
var status: Label
var enabled: CheckButton
var capture := ""
var candidate: Dictionary = {}
var origins: Dictionary = {}
var samples: Array[float] = []
var player: Node
var menu_mode := false
var steering_from_wheel := false
var close_callback: Callable
var force_feedback: Node
var device_status: Label
var input_readouts: Array[Label] = []

func _ready() -> void:
	layer = 20
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		bindings = config.get_value("wheel", "bindings", {})
	force_feedback = preload("res://game/input/force_feedback.gd").new()
	force_feedback.wheel = self
	add_child(force_feedback)
	panel = PanelContainer.new()
	panel.position = Vector2(25, 25)
	panel.custom_minimum_size = Vector2(610, 0)
	add_child(panel)
	if menu_mode:
		_build_broadcast_setup(config)
	else:
		_build_driving_setup(config)
	panel.hide()

func _build_driving_setup(config: ConfigFile) -> void:
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Wheel setup — F10 to close"
	box.add_child(title)
	var notice := Label.new()
	notice.text = "CAR HELD ON BRAKES WHILE SETUP IS OPEN\nValues below preview inputs. Enable controls, then close to drive."
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(notice)
	_add_enable_switch(box, config, "Enable calibrated wheel and pedals")
	for control in ["steer", "throttle", "brake", "shift_up", "shift_down"]:
		_add_button(box, "Calibrate " + control.replace("_", " "), _begin.bind(control))
	var screen_buttons := GridContainer.new()
	screen_buttons.columns = 2
	box.add_child(screen_buttons)
	for control in SCREEN_CONTROLS:
		_add_button(screen_buttons, "Assign " + SCREEN_CONTROLS[control], _begin.bind(control))
	_add_mix_controls(box)
	_add_bar_controls(box)
	_add_button(box, "Capture position / finish calibration", _confirm)
	_add_button(box, "Clear bindings", _clear_bindings)
	force_feedback.build_controls(box)
	_add_button(box, "Close setup and return to driving (F10)", _close_setup)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)

func _build_broadcast_setup(config: ConfigFile) -> void:
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	panel.add_child(layout)
	var calibration: PanelContainer = BroadcastCard.instantiate()
	calibration.custom_minimum_size.x = 340
	layout.add_child(calibration)
	calibration.get_node("Layout/Heading").text = "WHEEL & PEDALS"
	var controls: VBoxContainer = calibration.get_node("Layout/Scroll/Content")
	device_status = Label.new()
	device_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	device_status.mouse_filter = Control.MOUSE_FILTER_PASS
	device_status.add_theme_font_size_override("font_size", 14)
	controls.add_child(device_status)
	var readouts := HBoxContainer.new()
	readouts.add_theme_constant_override("separation", 6)
	controls.add_child(readouts)
	for axis in ["STEERING", "THROTTLE", "BRAKE"]:
		var plate := PanelContainer.new()
		plate.theme_type_variation = &"BroadcastSettingsReadout"
		plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		readouts.add_child(plate)
		var readout := VBoxContainer.new()
		plate.add_child(readout)
		var caption := _add_section(readout, axis)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var value := Label.new()
		value.theme_type_variation = &"BroadcastSettingsValue"
		value.add_theme_font_size_override("font_size", 22)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		readout.add_child(value)
		input_readouts.append(value)
	_add_enable_switch(controls, config, "Enable wheel and pedals")
	_add_section(controls, "CALIBRATION")
	var axes := HBoxContainer.new()
	controls.add_child(axes)
	_add_button(axes, "Steering", _begin.bind("steer"))
	_add_button(axes, "Throttle", _begin.bind("throttle"))
	_add_button(axes, "Brake", _begin.bind("brake"))
	var shifting := HBoxContainer.new()
	controls.add_child(shifting)
	_add_button(shifting, "Shift up", _begin.bind("shift_up"))
	_add_button(shifting, "Shift down", _begin.bind("shift_down"))
	_add_section(controls, "COCKPIT SCREENS")
	var screens := GridContainer.new()
	screens.columns = 2
	controls.add_child(screens)
	for control in SCREEN_CONTROLS:
		_add_button(screens, SCREEN_CONTROLS[control], _begin.bind(control))
	_add_mix_controls(controls)
	_add_bar_controls(controls)
	var status_plate := PanelContainer.new()
	status_plate.theme_type_variation = &"BroadcastSettingsReadout"
	controls.add_child(status_plate)
	status = Label.new()
	status.custom_minimum_size.y = 57
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 14)
	status_plate.add_child(status)
	var actions := HBoxContainer.new()
	controls.add_child(actions)
	var capture_button := _add_button(actions, "Capture position", _confirm)
	capture_button.theme_type_variation = &"BroadcastSettingsPrimary"
	_add_button(actions, "Clear bindings", _clear_bindings)
	var feedback: PanelContainer = BroadcastCard.instantiate()
	feedback.custom_minimum_size.x = 340
	layout.add_child(feedback)
	feedback.get_node("Layout/Heading").text = "FORCE FEEDBACK"
	force_feedback.build_controls(feedback.get_node("Layout/Scroll/Content"), true)

func _add_mix_controls(parent: Control) -> void:
	_add_section(parent, "FUEL MIX")
	var buttons := HBoxContainer.new()
	parent.add_child(buttons)
	for control: String in MIX_CONTROLS:
		_add_button(buttons, MIX_CONTROLS[control], _begin.bind(control))

func _add_bar_controls(parent: Control) -> void:
	_add_section(parent, "ANTI-ROLL BARS")
	var buttons := GridContainer.new()
	buttons.columns = 2
	parent.add_child(buttons)
	for control: String in BAR_CONTROLS:
		_add_button(buttons, control.capitalize(), _begin.bind(control))

func _add_enable_switch(parent: Control, config: ConfigFile, caption: String) -> void:
	enabled = CheckButton.new()
	enabled.text = caption
	enabled.button_pressed = config.get_value("wheel", "enabled", false)
	enabled.toggled.connect(func(_value: bool): _save())
	parent.add_child(enabled)

func _add_section(parent: Control, caption: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"BroadcastSettingsSection"
	label.text = caption
	parent.add_child(label)
	return label

func _add_button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _clear_bindings() -> void:
	bindings.clear()
	capture = ""
	_save()

func _close_setup() -> void:
	capture = ""
	if close_callback.is_valid():
		close_callback.call()
		return
	var race_ui = player.get_parent().get_node_or_null("HUD/RaceUI") if is_instance_valid(player) else null
	if race_ui != null:
		race_ui.close_shell()
	else:
		panel.hide()

func _save() -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value("wheel", "bindings", bindings)
	config.set_value("wheel", "enabled", enabled.button_pressed)
	if config.save(SAVE_PATH) != OK:
		push_warning("Could not save wheel calibration")
	if is_instance_valid(force_feedback):
		force_feedback.stop()

func update_force_feedback(delta: float, grounded: bool) -> void:
	if is_instance_valid(force_feedback):
		force_feedback.update_from_physics(delta,grounded)

func stop_force_feedback() -> void:
	if is_instance_valid(force_feedback):
		force_feedback.stop()

func _device(binding: Dictionary) -> int:
	for device in Input.get_connected_joypads():
		if Input.get_joy_guid(device) == binding.get("guid", "") and Input.get_joy_name(device) == binding.get("name", ""):
			return device
	return -1

func _begin(control: String) -> void:
	capture = control
	candidate = {}
	samples.clear()
	origins.clear()
	for device in Input.get_connected_joypads():
		for axis in range(JOY_AXIS_MAX):
			origins[Vector2i(device, axis)] = Input.get_joy_axis(device, axis)

func _input(event: InputEvent) -> void:
	if not menu_mode and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		capture = ""
		var race_ui = player.get_parent().get_node_or_null("HUD/RaceUI") if is_instance_valid(player) else null
		if race_ui != null:
			race_ui.toggle_page("controls")
		else:
			panel.visible = not panel.visible
		get_viewport().set_input_as_handled()
	if panel.is_visible_in_tree():
		# Let the session handle pause and back while the wheel controls are open.
		if event is InputEventKey and event.keycode in [KEY_ESCAPE, KEY_P, KEY_PAUSE]:
			return
		if not capture.is_empty() and capture not in BUTTON_CONTROLS and event is InputEventJoypadMotion and samples.is_empty():
			var key := Vector2i(event.device, event.axis)
			if absf(event.axis_value - float(origins.get(key, 0))) > 0.25:
				candidate = {"guid": Input.get_joy_guid(event.device), "name": Input.get_joy_name(event.device), "axis": event.axis}
		if capture in BUTTON_CONTROLS and event is InputEventJoypadButton and event.pressed:
			# One physical button performs one action, including when reassigned.
			for control in BUTTON_CONTROLS:
				var old: Dictionary = bindings.get(control, {})
				if _device(old) == event.device and old.get("button", -1) == event.button_index:
					bindings.erase(control)
			bindings[capture] = {"guid": Input.get_joy_guid(event.device), "name": Input.get_joy_name(event.device), "button": event.button_index}
			capture = ""
			_save()
			get_viewport().set_input_as_handled()
			return
		if (not menu_mode or not capture.is_empty()) and (event is InputEventJoypadButton or event is InputEventJoypadMotion) or (not menu_mode and event is InputEventKey):
			get_viewport().set_input_as_handled()
	elif enabled.button_pressed and event is InputEventJoypadButton and event.pressed and is_instance_valid(player):
		for control in BUTTON_CONTROLS:
			var binding: Dictionary = bindings.get(control, {})
			if is_instance_valid(force_feedback) and force_feedback.uses_native_input(binding):
				continue
			if event.device == _device(binding) and event.button_index == binding.get("button", -1):
				apply_button(control)
				get_viewport().set_input_as_handled()
				break

func apply_button(control: String) -> void:
	if not enabled.button_pressed or panel.is_visible_in_tree() or not is_instance_valid(player):
		return
	if control in MIX_CONTROLS:
		player.adjust_live_mix(1 if control == "fuel_leaner" else -1)
	elif control in SCREEN_CONTROLS:
		var black_box = player.get_parent().get_node_or_null("HUD/BlackBox")
		if black_box != null and black_box.is_visible_in_tree():
			black_box.navigate(control)
	elif control in BAR_CONTROLS:
		var adjustment: Vector2i = BAR_CONTROLS[control]
		player.adjust_live_bar(adjustment.x, adjustment.y)
	elif control in ["shift_up", "shift_down"]:
		apply_shift(control)

func apply_shift(control: String) -> void:
	if not is_instance_valid(player) or not player.driving_enabled or player.player_state.pit_stall_state in [player.player_state.StallState.STOPPED,player.player_state.StallState.SERVICING]:
		return
	player.sim.automatic = false
	player.sim.select_gear(clampi(player.sim.gear+(1 if control == "shift_up" else -1),-1,6))

func _confirm() -> void:
	if capture.is_empty() or capture in BUTTON_CONTROLS or candidate.is_empty():
		return
	var device := _device(candidate)
	if device < 0:
		return
	samples.append(Input.get_joy_axis(device, candidate.axis))
	var count := 3 if capture == "steer" else 2
	if samples.size() < count:
		return
	var valid := absf(samples[0] - samples[1]) > 0.1
	if capture == "steer":
		valid = valid and (samples[0] - samples[1]) * (samples[2] - samples[1]) < 0 and absf(samples[2] - samples[1]) > 0.1
	if valid:
		candidate["positions"] = samples.duplicate()
		bindings[capture] = candidate.duplicate(true)
		capture = ""
		_save()
	else:
		samples.clear()

static func normalize_axis(value: float, positions: Array, control: String) -> float:
	if control == "steer":
		var offset: float = value - positions[1]
		var left: float = positions[0] - positions[1]
		var right: float = positions[2] - positions[1]
		var amount := offset / left if offset * left >= 0 else -offset / right
		return signf(amount) * clampf((absf(amount) - 0.015) / 0.985, 0, 1)
	var deadzone := 0.05 if control == "brake" else 0.02
	var travel: float = (value - positions[0]) / (positions[1] - positions[0])
	# Keep full pedal output at 98% of calibrated travel.
	return clampf((travel - deadzone) / (0.98 - deadzone), 0, 1)

func axis_value(control: String) -> float:
	var binding: Dictionary = bindings.get(control, {})
	var device := _device(binding)
	if device < 0 or not binding.has("positions"):
		return 0
	if is_instance_valid(force_feedback) and force_feedback.uses_native_input(binding):
		var axes: PackedFloat32Array = force_feedback.native_input.axes
		if binding.axis < 0 or binding.axis >= axes.size():
			return 0
		return normalize_axis(axes[binding.axis], binding.positions, control)
	return normalize_axis(Input.get_joy_axis(device, binding.axis), binding.positions, control)

func controls() -> Vector3:
	steering_from_wheel = false
	if panel.is_visible_in_tree():
		return Vector3(0, 1, 0)
	if is_instance_valid(force_feedback) and not force_feedback.poll_inputs():
		return Vector3(0,1,0)
	var keyboard := Vector3(Input.get_action_strength("drive_accelerate"), Input.get_action_strength("drive_brake"), Input.get_axis("drive_right", "drive_left"))
	if not enabled.button_pressed:
		return keyboard
	var steer_binding: Dictionary = bindings.get("steer",{})
	steering_from_wheel = is_zero_approx(keyboard.z) and steer_binding.has("positions") and _device(steer_binding) >= 0
	# Missing devices release their inputs; keyboard remains usable.
	return Vector3(maxf(keyboard.x, axis_value("throttle")), maxf(keyboard.y, axis_value("brake")), keyboard.z if absf(keyboard.z) > 0 else axis_value("steer"))

func _process(_delta: float) -> void:
	if not panel.is_visible_in_tree():
		return
	var names: Array[String] = []
	for device in Input.get_connected_joypads():
		names.append(Input.get_joy_name(device))
	if menu_mode:
		device_status.text = "Devices: " + (", ".join(names) if not names.is_empty() else "none detected")
		device_status.tooltip_text = device_status.text
		input_readouts[0].text = "%+.2f" % axis_value("steer")
		input_readouts[1].text = "%.2f" % axis_value("throttle")
		input_readouts[2].text = "%.2f" % axis_value("brake")
		if capture.is_empty():
			var bound := ", ".join(bindings.keys()).replace("_", " ")
			status.text = ("Bound: " + bound if not bound.is_empty() else "No bindings saved") + "\nCalibrate each axis, then enable. Changes save automatically."
		else:
			status.text = _capture_prompt()
		return
	status.text = "Devices: " + (", ".join(names) if not names.is_empty() else "none detected — connect wheel/pedals")
	status.text += "\nSteer %+.2f    Throttle %.2f    Brake %.2f" % [axis_value("steer"), axis_value("throttle"), axis_value("brake")]
	status.text += "\nBound: " + ", ".join(bindings.keys())
	if not capture.is_empty():
		status.text += "\n" + _capture_prompt()
	else:
		status.text += "\nCalibrate each axis, then enable. Practice continues while setup is open.\nPlayer throttle is cut and brakes applied during setup."

func _capture_prompt() -> String:
	if capture in BUTTON_CONTROLS:
		return "Press the desired paddle/button."
	var steps := ["Turn fully LEFT", "Return to CENTRE", "Turn fully RIGHT"] if capture == "steer" else ["Move pedal to identify it, then RELEASE fully", "PRESS pedal fully"]
	return steps[samples.size()] + ", then click Capture.\nSelected: " + str(candidate.get("name", "move the desired axis"))
