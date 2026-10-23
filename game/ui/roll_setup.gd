extends VBoxContainer
var shell: Node
var front: SpinBox
var preview: Label
var status: Label
var apply_button: Button
var dynamic_body: CheckBox
var wheel_travel: CheckBox
var suspension_info: Label
var damping_controls: VBoxContainer
var bump: SpinBox
var rebound: SpinBox
var legacy_row: HBoxContainer
var mechanical_controls: VBoxContainer
var front_bar: SpinBox
var rear_bar: SpinBox
var shocks: Array[SpinBox] = []
var cambers: Array[SpinBox] = []
var advanced: CheckButton

func _ready() -> void:
	add_theme_constant_override("separation",18)
	var help := Label.new()
	help.text = "More front roll stiffness generally adds understeer; more rear encourages rotation.\nApply saves suspension settings for the current track."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)
	var row := HBoxContainer.new()
	legacy_row = row
	add_child(row)
	var caption := Label.new()
	caption.text = "Front roll stiffness"
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	front = SpinBox.new()
	front.min_value = 35
	front.max_value = 65
	front.step = 1
	front.suffix = "%"
	front.custom_minimum_size.x = 180
	row.add_child(front)
	preview = Label.new()
	add_child(preview)
	dynamic_body = CheckBox.new()
	dynamic_body.text = "Dynamic suspension (Indianapolis / Texas / Phoenix)"
	add_child(dynamic_body)
	wheel_travel = CheckBox.new()
	wheel_travel.text = "Heave and wheel travel"
	add_child(wheel_travel)
	mechanical_controls = VBoxContainer.new()
	mechanical_controls.add_theme_constant_override("separation",8)
	add_child(mechanical_controls)
	front_bar = _number_control(mechanical_controls,"Front anti-roll bar",50,150,5,"%")
	rear_bar = _number_control(mechanical_controls,"Rear anti-roll bar",50,150,5,"%")
	var bar_help := Label.new()
	bar_help.text = "Bars: 50–150%, 20 clicks; 100% = reference tune.\nHalf sensitivity: each click changes physical bar stiffness by 2.5%."
	mechanical_controls.add_child(bar_help)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",18)
	mechanical_controls.add_child(grid)
	for column_title in ["Wheel","Shock (0–100)","Camber"]:
		var label := Label.new()
		label.text = column_title
		grid.add_child(label)
	for corner in ["Left front","Right front","Left rear","Right rear"]:
		var label := Label.new()
		label.text = corner
		grid.add_child(label)
		shocks.append(_spin(grid,0,100,5,""))
		cambers.append(_spin(grid,-5,5,.1,"°"))
	var corner_help := Label.new()
	corner_help.text = "Higher shock settings are stiffer. Negative camber tilts the wheel top inward."
	corner_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mechanical_controls.add_child(corner_help)
	advanced = CheckButton.new()
	advanced.text = "Advanced bump / rebound damping"
	add_child(advanced)
	damping_controls = VBoxContainer.new()
	damping_controls.add_theme_constant_override("separation",8)
	add_child(damping_controls)
	bump = _damping_control("Bump damping (compression)")
	rebound = _damping_control("Rebound damping (extension)")
	var damping_help := Label.new()
	damping_help.text = "100% keeps the current tune. Higher values resist motion more."
	damping_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	damping_controls.add_child(damping_help)
	advanced.toggled.connect(func(on: bool): damping_controls.visible = on and advanced.visible)
	suspension_info = Label.new()
	suspension_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(suspension_info)
	front.value_changed.connect(func(value: float):
		if legacy_row.visible: preview.text = "Rear roll stiffness: %.0f%%" % (100-value))
	apply_button = Button.new()
	apply_button.text = "Apply Suspension Setup"
	apply_button.custom_minimum_size.y = 44
	apply_button.pressed.connect(_apply)
	add_child(apply_button)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	refresh()

func _damping_control(caption: String) -> SpinBox:
	return _number_control(damping_controls,caption,25,200,5,"%")

func _number_control(parent: Control, caption: String, low: float, high: float, step: float, suffix: String) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return _spin(row,low,high,step,suffix)

func _spin(parent: Control, low: float, high: float, step: float, suffix: String) -> SpinBox:
	var control := SpinBox.new()
	control.min_value = low
	control.max_value = high
	control.step = step
	control.suffix = suffix
	control.custom_minimum_size.x = 180
	parent.add_child(control)
	return control

func _set_control(control: SpinBox, value: float) -> void:
	control.value = value
	control.get_line_edit().text = str(control.value)+(" "+control.suffix if not control.suffix.is_empty() else "")

func refresh() -> void:
	front.value = shell.practice.player.sim.p.front_roll_stiffness_fraction*100.0
	preview.text = "Rear roll stiffness: %.0f%%" % (100-front.value)
	status.text = ""
	var suspension = shell.practice.player.sim.suspension
	dynamic_body.visible = suspension.profile_id != "disabled"
	wheel_travel.visible = dynamic_body.visible
	mechanical_controls.visible = dynamic_body.visible
	advanced.visible = dynamic_body.visible
	damping_controls.visible = advanced.visible and advanced.button_pressed
	legacy_row.visible = not dynamic_body.visible or not suspension.enabled or not suspension.wheel_travel_enabled
	_set_control(front_bar,suspension.rate_model.bar_scales[0]*100)
	_set_control(rear_bar,suspension.rate_model.bar_scales[1]*100)
	for i in range(4):
		_set_control(shocks[i],suspension.rate_model.shock_settings[i])
		_set_control(cambers[i],suspension.rate_model.camber_deg[i])
	bump.value = suspension.rate_model.bump_damping_scale*100
	rebound.value = suspension.rate_model.rebound_damping_scale*100
	# Reopening the page discards uncommitted text, including when the SpinBox
	# value already equals the saved value and emits no value-changed signal.
	bump.get_line_edit().text = str(bump.value)+" %"
	rebound.get_line_edit().text = str(rebound.value)+" %"
	suspension_info.visible = dynamic_body.visible
	dynamic_body.button_pressed = suspension.enabled
	wheel_travel.button_pressed = suspension.wheel_travel_enabled
	suspension_info.text = "Travel mode uses the independent bars, corner shocks and camber above.\nUncheck travel to compare with the earlier roll/pitch model."
	if dynamic_body.visible:
		var rates: Dictionary = suspension.rate_model.effective(shell.practice.player.sim.p,shell.practice.player.sim.vehicle_mass_kg)
		preview.text = "Current roll stiffness: %.1f%% front / %.1f%% rear" % [rates.front_roll_fraction*100,(1-rates.front_roll_fraction)*100]
		suspension_info.text += "\nWheel rates LF / RF / LR / RR: %.1f / %.1f / %.1f / %.1f N/mm." % [rates.corner_k[0]/1000,rates.corner_k[1]/1000,rates.corner_k[2]/1000,rates.corner_k[3]/1000]

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		apply_button.disabled = not shell.practice.player.can_adjust_aero()
		dynamic_body.disabled = apply_button.disabled
		wheel_travel.disabled = apply_button.disabled
		legacy_row.visible = not dynamic_body.visible or not dynamic_body.button_pressed or not wheel_travel.button_pressed
		front_bar.editable = not apply_button.disabled and not legacy_row.visible
		rear_bar.editable = front_bar.editable
		for control in shocks+cambers: control.editable = front_bar.editable
		bump.editable = not apply_button.disabled and dynamic_body.button_pressed and wheel_travel.button_pressed
		rebound.editable = bump.editable

func _apply() -> void:
	front.apply()
	bump.apply()
	rebound.apply()
	front_bar.apply()
	rear_bar.apply()
	var shock_values: Array = []
	var camber_values: Array = []
	for i in range(4):
		shocks[i].apply()
		cambers[i].apply()
		shock_values.append(shocks[i].value)
		camber_values.append(cambers[i].value)
	var error: Error = OK
	if not dynamic_body.visible or not dynamic_body.button_pressed or not wheel_travel.button_pressed:
		error = shell.practice.player.save_roll_setup(front.value/100.0)
	if error == OK and dynamic_body.visible:
		error = shell.practice.player.save_suspension_enabled(dynamic_body.button_pressed,wheel_travel.button_pressed,bump.value/100,rebound.value/100,
			{"bars":[front_bar.value/100,rear_bar.value/100],"shocks":shock_values,"cambers":camber_values})
	if error == OK: refresh()
	status.text = "Roll balance applied and saved." if error == OK else "Could not apply roll balance: "+error_string(error)
	if error == OK and dynamic_body.visible:
		status.text = "Suspension setup applied and saved."
