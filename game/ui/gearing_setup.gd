extends VBoxContainer
const Gearing = preload("res://game/vehicle/gearing_setup.gd")
var shell: Node
var final_drive: SpinBox
var gears: Array[SpinBox] = []
var speeds: Array[Label] = []
var summary: Label
var active_values: Array[Label] = []
var status: Label
var apply_button: Button

func _ready() -> void:
	add_theme_constant_override("separation",10)
	var help := Label.new()
	help.text = "Lower ratios give more speed per RPM. Higher ratios give more wheel torque."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",18)
	add_child(columns)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",3)
	columns.add_child(grid)
	for title in ["SETTING","ON CAR","EDIT","SHIFT / REDLINE"]:
		_label(grid,title)
	_label(grid,"Final drive")
	active_values.append(_label(grid,""))
	final_drive = _ratio(grid,2.0,6.0)
	_label(grid,"Affects all gears")
	for i in range(6):
		_label(grid,"Gear %d" % (i+1))
		active_values.append(_label(grid,""))
		gears.append(_ratio(grid,0.5,5.0))
		speeds.append(_label(grid,""))
	var notes := VBoxContainer.new()
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(notes)
	summary = _label(notes,"")
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var speeds_note := _label(notes,"Speeds are in km/h and assume no tyre slip. Power and drag can limit top speed.")
	speeds_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	apply_button = Button.new()
	apply_button.text = "Apply Gearing"
	apply_button.pressed.connect(_apply)
	notes.add_child(apply_button)
	status = _label(self,"")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.hide()
	final_drive.value_changed.connect(func(_value: float): _preview())
	for control in gears:
		control.value_changed.connect(func(_value: float): _preview())

func _label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",16)
	parent.add_child(label)
	return label

func _ratio(parent: Node, minimum: float, maximum: float) -> SpinBox:
	var control := SpinBox.new()
	control.min_value = minimum
	control.max_value = maximum
	control.step = 0.01
	control.select_all_on_focus = true
	control.custom_minimum_size.x = 110
	var entry_style: StyleBoxFlat = shell._surface(Color("edeee4"),Color("788375"))
	entry_style.content_margin_top = 3
	entry_style.content_margin_bottom = 3
	control.get_line_edit().add_theme_stylebox_override("normal",entry_style)
	parent.add_child(control)
	return control

func _ratios() -> Array:
	var result: Array = []
	for control in gears:
		result.append(control.value)
	return result

func refresh() -> void:
	var p: Dictionary = shell.practice.player.sim.p
	final_drive.set_value_no_signal(p.final_drive)
	for i in range(6):
		gears[i].set_value_no_signal(p.forward_ratios[i])
	for control in [final_drive]+gears:
		control.get_line_edit().text = "%.2f" % control.value
	status.hide()
	_show_active()
	_preview()

func _show_active() -> void:
	var p: Dictionary = shell.practice.player.sim.p
	active_values[0].text = "%.2f" % p.final_drive
	for i in range(6):
		active_values[i+1].text = "%.2f" % p.forward_ratios[i]

func has_pending_edits() -> bool:
	var p: Dictionary = shell.practice.player.sim.p
	if not is_equal_approx(final_drive.value,snappedf(p.final_drive,final_drive.step)):
		return true
	for i in range(6):
		if not is_equal_approx(gears[i].value,snappedf(p.forward_ratios[i],gears[i].step)):
			return true
	return false

func _preview() -> void:
	var p: Dictionary = shell.practice.player.sim.p
	final_drive.get_line_edit().add_theme_color_override("font_color",shell.INK if is_equal_approx(final_drive.value,snappedf(p.final_drive,final_drive.step)) else shell.AMBER)
	for i in range(6):
		var changed := not is_equal_approx(gears[i].value,snappedf(p.forward_ratios[i],gears[i].step))
		gears[i].get_line_edit().add_theme_color_override("font_color",shell.AMBER if changed else shell.INK)
		var redline := Gearing.speed_kph(p.redline_rpm,p.rear_radius_m,final_drive.value,gears[i].value)
		var shift := Gearing.speed_kph(p.automatic_upshift_rpm,p.rear_radius_m,final_drive.value,gears[i].value)
		speeds[i].text = ("%.1f / %.1f" % [shift,redline]) if i < 5 else ("— / %.1f" % redline)
	var top := Gearing.speed_kph(p.redline_rpm,p.rear_radius_m,final_drive.value,gears[5].value)
	summary.text = "Sixth at 345 km/h: %.0f RPM   |   Redline: %.0f RPM" % [p.redline_rpm*345.0/top,p.redline_rpm]
	if not Gearing.valid(final_drive.value,_ratios()):
		summary.text = "Ratios must decrease from first to sixth."
	elif has_pending_edits():
		summary.text += "\nUNSAVED CHANGES — use Apply below."

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	apply_button.disabled = not shell.practice.player.can_adjust_aero() or not Gearing.valid(final_drive.value,_ratios())
	apply_button.tooltip_text = "Park in your practice or qualifying pit box. Ratios must decrease from first to sixth."

func _apply() -> void:
	final_drive.apply()
	for control in gears:
		control.apply()
	var error: Error = shell.practice.player.save_gearing_setup(final_drive.value,_ratios())
	status.text = ("Applied and saved: final drive %.2f, sixth %.2f" % [shell.practice.player.sim.p.final_drive,shell.practice.player.sim.p.forward_ratios[5]]) if error == OK else "Could not apply gearing: "+error_string(error)
	_show_active()
	_preview()
	status.show()
