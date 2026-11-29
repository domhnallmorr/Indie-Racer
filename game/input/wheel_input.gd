extends CanvasLayer
## Per-control device bindings allow separate USB pedals. Calibration also handles inverted axes.
const SAVE_PATH := "user://wheel_controls.cfg"
const BUTTON_CONTROLS := ["shift_up", "shift_down", "screen_next", "screen_previous", "screen_up", "screen_down"]
const SCREEN_CONTROLS := {
	"screen_next": "Next screen (F1–F5)",
	"screen_previous": "Previous screen (F1–F5)",
	"screen_up": "Screen up (standings)",
	"screen_down": "Screen down (standings)",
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
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Wheel setup — F10 to close"
	if menu_mode:
		title.text = "Wheel & pedal setup"
	box.add_child(title)
	var notice := Label.new()
	notice.text = "CAR HELD ON BRAKES WHILE SETUP IS OPEN\nValues below preview inputs. Enable controls, then close to drive."
	if menu_mode:
		notice.text = "Calibrate your controls below. Settings are saved automatically and used in game."
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(notice)
	enabled = CheckButton.new()
	enabled.text = "Enable calibrated wheel and pedals"
	enabled.button_pressed = config.get_value("wheel", "enabled", false)
	enabled.toggled.connect(func(_value): _save())
	box.add_child(enabled)
	for control in ["steer", "throttle", "brake", "shift_up", "shift_down"]:
		var button := Button.new()
		button.text = "Calibrate " + control.replace("_", " ")
		button.pressed.connect(_begin.bind(control))
		box.add_child(button)
	var screen_buttons := GridContainer.new()
	screen_buttons.columns = 2
	box.add_child(screen_buttons)
	for control in SCREEN_CONTROLS:
		var button := Button.new()
		button.text = "Assign " + SCREEN_CONTROLS[control]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_begin.bind(control))
		screen_buttons.add_child(button)
	var next := Button.new()
	next.text = "Capture position / finish calibration"
	next.pressed.connect(_confirm)
	box.add_child(next)
	var clear := Button.new()
	clear.text = "Clear bindings"
	clear.pressed.connect(func(): bindings.clear(); capture = ""; _save())
	box.add_child(clear)
	force_feedback.build_controls(box)
	var close := Button.new()
	close.text = "Close setup and return to driving (F10)"
	if menu_mode:
		close.text = "Back to main menu"
	close.pressed.connect(_close_setup)
	box.add_child(close)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	panel.hide()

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
	if control in SCREEN_CONTROLS:
		var black_box = player.get_parent().get_node_or_null("HUD/BlackBox")
		if black_box != null and black_box.is_visible_in_tree():
			black_box.navigate(control)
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

static func normalize_axis(value: float, positions: Array, steering: bool) -> float:
	if steering:
		var offset: float = value - positions[1]
		var left: float = positions[0] - positions[1]
		var right: float = positions[2] - positions[1]
		var amount := offset / left if offset * left >= 0 else -offset / right
		return signf(amount) * clampf((absf(amount) - 0.015) / 0.985, 0, 1)
	return clampf(((value - positions[0]) / (positions[1] - positions[0]) - 0.02) / 0.96, 0, 1)

func axis_value(control: String) -> float:
	var binding: Dictionary = bindings.get(control, {})
	var device := _device(binding)
	if device < 0 or not binding.has("positions"):
		return 0
	if is_instance_valid(force_feedback) and force_feedback.uses_native_input(binding):
		var axes: PackedFloat32Array = force_feedback.native_input.axes
		if binding.axis < 0 or binding.axis >= axes.size():
			return 0
		return normalize_axis(axes[binding.axis],binding.positions,control == "steer")
	return normalize_axis(Input.get_joy_axis(device, binding.axis), binding.positions, control == "steer")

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
	status.text = "Devices: " + (", ".join(names) if not names.is_empty() else "none detected — connect wheel/pedals")
	status.text += "\nSteer %+.2f    Throttle %.2f    Brake %.2f" % [axis_value("steer"), axis_value("throttle"), axis_value("brake")]
	status.text += "\nBound: " + ", ".join(bindings.keys())
	if not capture.is_empty():
		if capture in BUTTON_CONTROLS:
			status.text += "\nPress the desired paddle/button."
		else:
			var steps := ["Turn fully LEFT", "Return to CENTRE", "Turn fully RIGHT"] if capture == "steer" else ["Move pedal to identify it, then RELEASE fully", "PRESS pedal fully"]
			status.text += "\n" + steps[samples.size()] + ", then click Capture."
			status.text += "\nSelected: " + str(candidate.get("name", "move the desired axis"))
	else:
		if menu_mode:
			status.text += "\nCalibrate each axis, then enable. Settings are saved automatically."
		else:
			status.text += "\nCalibrate each axis, then enable. Practice continues while setup is open.\nPlayer throttle is cut and brakes applied during setup."
