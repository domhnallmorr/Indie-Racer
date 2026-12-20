extends Control
## A viewer inside the pause menu. Playback never unpauses the scene tree.
signal closed
const History = preload("res://game/race/replay_buffer.gd")
const Camera = preload("res://game/camera/replay_camera.gd")
const Recovery = preload("res://game/race/retirement_recovery_visual.gd")
const RATES := [.1, .25, .5, 1.0, 2.0, 4.0]
const NORMAL := 3

@onready var main := get_parent().get_parent()
@onready var history: History = main.get_node("ReplayBuffer")
var camera: Camera
var previous_camera: Camera3D
var hidden_nodes: Array[Node] = []
var frame := 0.0
var playing := false
var direction := 1
var controls := PanelContainer.new()
var driver := OptionButton.new()
var view := OptionButton.new()
var rate := OptionButton.new()
var timeline := HSlider.new()
var clock := Label.new()
var info := Label.new()
var play: Button
var reverse: Button

func _ready() -> void:
	set_process(false)
	add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
	controls.offset_left = 22
	controls.offset_right = -22
	controls.offset_bottom = -18
	var panel := controls.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	panel.set_content_margin_all(14)
	panel.border_width_top = 3
	controls.add_theme_stylebox_override("panel", panel)
	var stack := VBoxContainer.new()
	controls.add_child(stack)
	stack.add_theme_constant_override("separation", 8)
	var header := _row(stack)
	var title := Label.new()
	title.text = "INSTANT REPLAY"
	title.add_theme_color_override("font_color", Color("ffb566"))
	title.theme_type_variation = &"Heading"
	header.add_child(title)
	header.add_child(VSeparator.new())
	_button(header, "‹", 38, "Previous car  [6]", _cycle_driver.bind(-1))
	for trace in history.cars:
		driver.add_item(trace.title)
	_option(header, driver, 218, "Choose car  [6 / 7]", _select_driver)
	_button(header, "›", 38, "Next car  [7]", _cycle_driver.bind(1))
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(info)
	for label in Camera.LABELS:
		view.add_item(label)
	_option(header, view, 170, "Change camera  [C]", _select_view)
	_button(header, "Hide  [H]", 102, "Click or press H to show controls again", _toggle_controls)
	_button(header, "Back to pause", 158, "Return to pause menu  [Esc]", _close)

	var transport := _row(stack)
	reverse = _button(transport, "Reverse", 100, "Reverse direction  [R]", _reverse)
	_button(transport, "−5s", 54, "Back five seconds  [←]", _jump.bind(-5))
	_button(transport, "|‹", 38, "Previous frame  [,]", _step.bind(-1))
	play = _button(transport, "Play", 86, "Play / pause  [Space]", _toggle_play)
	play.theme_type_variation = &"PrimaryButton"
	_button(transport, "›|", 38, "Next frame  [.]", _step.bind(1))
	_button(transport, "+5s", 54, "Forward five seconds  [→]", _jump.bind(5))
	for speed in RATES:
		rate.add_item(str(speed).trim_suffix(".0") + "×")
	_option(transport, rate, 96, "Playback speed  [↑ / ↓]", _select_rate)
	timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("ffb566")
	fill.set_corner_radius_all(3)
	timeline.add_theme_stylebox_override("grabber_area", fill)
	timeline.add_theme_stylebox_override("grabber_area_highlight", fill)
	timeline.focus_mode = Control.FOCUS_NONE
	timeline.scrollable = false
	timeline.step = 0.0
	timeline.tooltip_text = "Scrub replay  [Home / End]"
	timeline.value_changed.connect(_scrub)
	transport.add_child(timeline)
	clock.custom_minimum_size.x = 184
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	transport.add_child(clock)

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _button(parent: Control, label: String, width: int, hint: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(width, 38)
	button.tooltip_text = hint
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _option(parent: Control, choices: OptionButton, width: int, hint: String, action: Callable) -> void:
	choices.custom_minimum_size = Vector2(width, 38)
	choices.fit_to_longest_item = false
	choices.clip_text = true
	choices.tooltip_text = hint
	choices.focus_mode = Control.FOCUS_NONE
	# A long popup can open under the pointer at the bottom of the window.
	# Finish the original click before allowing an item to be selected.
	choices.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	choices.get_popup().max_size = Vector2i(0, 480)
	for state in ["normal", "hover", "pressed"]:
		var style := get_theme_stylebox("hover" if state == "pressed" else state, "Button").duplicate() as StyleBoxFlat
		style.content_margin_left = 10
		choices.add_theme_stylebox_override(state, style)
	choices.item_selected.connect(action)
	parent.add_child(choices)

func _hide_for_replay(node: Node) -> void:
	if is_instance_valid(node) and node.visible:
		hidden_nodes.append(node)
		node.hide()

func open() -> void:
	previous_camera = get_viewport().get_camera_3d()
	var inspection := main.get_node("InspectionCamera")
	var subject: Node3D = inspection.followed_subject() if previous_camera == inspection else main.player
	driver.select(0)
	for i in history.cars.size():
		if history.cars[i].car == subject:
			driver.select(i)
			break
	_hide_for_replay(main.get_node("HUD"))
	_hide_for_replay(inspection.get_node("OnboardInstruments"))
	# Don't leave a stationary duplicate of a recovered car or frozen smoke
	# on track while scrubbing back to before an incident.
	for child in main.get_children():
		if child is Recovery:
			_hide_for_replay(child)
	for trace in history.cars:
		_hide_for_replay(trace.car.get_node_or_null("EngineFailureSmoke"))
	if main.has_node("PitMonitor"):
		_hide_for_replay(main.get_node("PitMonitor").overlay)
		_hide_for_replay(main.player.get_node("Cockpit").virtual_mirror)
	if camera == null:
		camera = Camera.new()
		camera.name = "ReplayCamera"
		main.add_child(camera)
	history.begin_playback()
	camera.make_current()
	timeline.max_value = history.last_frame - history.first_frame
	view.select(Camera.View.TV)
	rate.select(NORMAL)
	direction = 1
	playing = true
	controls.show()
	show()
	_seek(maxi(history.first_frame, history.last_frame - 10 * History.HZ), true)
	set_process(true)

func _close() -> void:
	set_process(false)
	hide()
	camera.release_subject()
	previous_camera.make_current()
	history.end_playback()
	for node in hidden_nodes:
		node.show()
	hidden_nodes.clear()
	closed.emit()

func _process(delta: float) -> void:
	if playing:
		# Qualifying fast-forward applies to simulation time only.
		_seek(frame + direction * History.HZ * RATES[rate.selected] * delta / Engine.time_scale)

func _seek(at: float, cut := false) -> void:
	frame = clampf(at, history.first_frame, history.last_frame)
	if (direction > 0 and frame >= history.last_frame) or (direction < 0 and frame <= history.first_frame):
		playing = false
	history.present(frame)
	timeline.set_value_no_signal(frame - history.first_frame)
	clock.text = "%s / %s" % [_timestamp(frame - history.first_frame), _timestamp(timeline.max_value)]
	_show_subject(cut)
	_update_transport()

func _timestamp(frames: float) -> String:
	var centiseconds := roundi(frames * 100.0 / History.HZ)
	return "%02d:%02d.%02d" % [floori(centiseconds / 6000.0), floori(centiseconds / 100.0) % 60, centiseconds % 100]

func _show_subject(cut: bool) -> void:
	var car := history.cars[driver.selected]
	camera.frame_car(car, view.selected, cut)
	var lap := "LAP %d     " % car.lap if car.lap > 0 else ""
	info.text = lap + "%d MPH" % roundi(absf(car.speed) * 2.236936)

func _update_transport() -> void:
	play.text = "Pause" if playing else "Play"
	reverse.text = "Forward" if direction < 0 else "Reverse"

func _toggle_play() -> void:
	playing = not playing
	if playing and direction == 1 and frame >= history.last_frame:
		_seek(history.first_frame, true)
	elif playing and direction == -1 and frame <= history.first_frame:
		_seek(history.last_frame, true)
	_update_transport()

func _reverse() -> void:
	direction *= -1
	playing = false
	_toggle_play()

func _jump(seconds: int) -> void:
	_seek(frame + seconds * History.HZ, true)

func _step(frames: int) -> void:
	playing = false
	_seek((floori(frame) if frames > 0 else ceili(frame)) + frames)

func _scrub(offset: float) -> void:
	playing = false
	_seek(history.first_frame + offset, true)

func _cycle_driver(change: int) -> void:
	_select_driver(posmod(driver.selected + change, driver.item_count))

func _select_driver(index: int) -> void:
	driver.select(index)
	_show_subject(true)

func _select_view(index: int) -> void:
	view.select(index)
	_show_subject(true)

func _select_rate(index: int) -> void:
	rate.select(clampi(index, 0, RATES.size() - 1))

func _toggle_controls() -> void:
	controls.visible = not controls.visible

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not controls.visible and event is InputEventMouseButton and event.pressed:
		controls.show()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.is_command_or_control_pressed() or event.alt_pressed:
		return
	get_viewport().set_input_as_handled()
	if event.echo and event.keycode not in [KEY_LEFT, KEY_RIGHT, KEY_COMMA, KEY_PERIOD]:
		return
	match event.keycode:
		KEY_ESCAPE, KEY_PAUSE, KEY_P: _close()
		KEY_SPACE: _toggle_play()
		KEY_R: _reverse()
		KEY_LEFT: _jump(-5)
		KEY_RIGHT: _jump(5)
		KEY_HOME: _scrub(0)
		KEY_END: _scrub(timeline.max_value)
		KEY_COMMA: _step(-1)
		KEY_PERIOD: _step(1)
		KEY_UP: _select_rate(rate.selected + 1)
		KEY_DOWN: _select_rate(rate.selected - 1)
		KEY_6: _cycle_driver(-1)
		KEY_7: _cycle_driver(1)
		KEY_C: _select_view((view.selected + 1) % Camera.LABELS.size())
		KEY_PAGEDOWN: _select_view(Camera.View.CHASE)
		KEY_PAGEUP: _select_view(Camera.View.TCAM if view.selected < Camera.View.TCAM or view.selected == Camera.View.REAR else view.selected + 1)
		KEY_H: _toggle_controls()
