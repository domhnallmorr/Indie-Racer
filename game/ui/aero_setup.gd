extends VBoxContainer
const Aero = preload("res://game/vehicle/aero_model.gd")
var shell: Node
var package: OptionButton
var front: SpinBox
var rear: SpinBox
var preview: Label
var balance: ProgressBar
var active_labels: Array[Label] = []
var status: Label
var apply_button: Button

func _ready() -> void:
	add_theme_constant_override("separation",12)
	var help := Label.new()
	help.text = "More wing adds grip and drag. Applying saves the edits for this track."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",18)
	add_child(columns)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",7)
	columns.add_child(grid)
	for title in ["SETTING", "ON CAR", "EDIT"]:
		_label(grid,title)
	_label(grid,"Body package")
	active_labels.append(_label(grid,""))
	package = OptionButton.new()
	package.add_item("Speedway")
	package.add_item("Road course")
	grid.add_child(package)
	front = _wing_control(grid,"Front wing")
	rear = _wing_control(grid,"Rear wing")
	var instrument := PanelContainer.new()
	instrument.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	instrument.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	instrument.add_theme_stylebox_override("panel",shell._surface(Color("1c2927"),Color("718674")))
	columns.add_child(instrument)
	var readout := VBoxContainer.new()
	instrument.add_child(readout)
	preview = _label(readout,"")
	preview.add_theme_font_size_override("font_size",16)
	preview.add_theme_color_override("font_color",Color("c2dbc9"))
	var instrument_font := SystemFont.new()
	instrument_font.font_names = PackedStringArray(["Courier New","DejaVu Sans Mono"])
	preview.add_theme_font_override("font",instrument_font)
	balance = ProgressBar.new()
	balance.show_percentage = false
	balance.custom_minimum_size.y = 10
	balance.add_theme_stylebox_override("background",shell._surface(Color("4e675b"),Color("4e675b"),0))
	balance.add_theme_stylebox_override("fill",shell._surface(Color("89c7a0"),Color("89c7a0"),0))
	readout.add_child(balance)
	apply_button = Button.new()
	apply_button.text = "Apply Aero"
	apply_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	apply_button.pressed.connect(_apply)
	add_child(apply_button)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.hide()
	add_child(status)
	package.item_selected.connect(func(_index: int): _preview())
	front.value_changed.connect(func(_value: float): _preview())
	rear.value_changed.connect(func(_value: float): _preview())

func _wing_control(grid: GridContainer, title: String) -> SpinBox:
	_label(grid,title)
	active_labels.append(_label(grid,""))
	var control := SpinBox.new()
	control.min_value = 3.0
	control.max_value = 18.0
	control.step = 0.05
	control.suffix = "°"
	control.custom_minimum_size.x = 180
	grid.add_child(control)
	return control

func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label

func refresh() -> void:
	var p: Dictionary = shell.practice.player.sim.p
	package.select(0 if p.body_package == "speedway" else 1)
	front.set_value_no_signal(p.front_wing_deg)
	rear.set_value_no_signal(p.rear_wing_deg)
	for angle in [front,rear]:
		angle.get_line_edit().text = "%.2f °" % angle.value
	status.text = ""
	status.hide()
	_preview()

func has_pending_edits() -> bool:
	var p: Dictionary = shell.practice.player.sim.p
	return package.selected != (0 if p.body_package == "speedway" else 1) \
		or not is_equal_approx(front.value,snappedf(p.front_wing_deg,front.step)) \
		or not is_equal_approx(rear.value,snappedf(p.rear_wing_deg,rear.step))

func _preview() -> void:
	if shell == null or shell.practice == null:
		return
	var p: Dictionary = shell.practice.player.sim.p
	var result := Aero.areas("speedway" if package.selected == 0 else "road",front.value,rear.value,
		p.coefficient_area_scale,p.downforce_multiplier)
	var pressure: float = 0.5*p.air_density_kg_m3*pow(300.0/3.6,2)
	balance.value = 100.0 * result.front_downforce_fraction
	active_labels[0].text = "Speedway" if p.body_package == "speedway" else "Road course"
	active_labels[1].text = "%.2f°" % p.front_wing_deg
	active_labels[2].text = "%.2f°" % p.rear_wing_deg
	package.add_theme_color_override("font_color",shell.INK if package.text == active_labels[0].text else shell.AMBER)
	for pair in [[front,p.front_wing_deg],[rear,p.rear_wing_deg]]:
		var control: SpinBox = pair[0]
		var changed := not is_equal_approx(control.value,snappedf(pair[1],control.step))
		control.get_line_edit().add_theme_color_override("font_color",shell.AMBER if changed else shell.INK)
	var downforce: float = pressure * result.downforce_area_m2
	preview.text = "AERO BALANCE  /  300 km/h\nFront %.1f%%  /  Rear %.1f%%\nDownforce %.0f N  /  Drag %.0f N\nFront %.0f N  /  Rear %.0f N" % [
		balance.value,100.0-balance.value,downforce,pressure*result.drag_area_m2,
		downforce*result.front_downforce_fraction,downforce*(1.0-result.front_downforce_fraction)]

func _process(_delta: float) -> void:
	if not is_visible_in_tree() or shell == null or shell.practice == null:
		return
	apply_button.disabled = not shell.practice.player.can_adjust_aero()
	apply_button.tooltip_text = "Park in your practice or qualifying pit box to apply changes." if apply_button.disabled else ""

func _apply() -> void:
	# Commit text still being edited before reading either angle.
	front.apply()
	rear.apply()
	var error: Error = shell.practice.player.save_aero_setup("speedway" if package.selected == 0 else "road",front.value,rear.value)
	_preview()
	status.text = "Setup applied and saved." if error == OK else "Setup could not be applied: "+error_string(error)
	status.show()
