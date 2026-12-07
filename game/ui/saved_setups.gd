extends VBoxContainer
const Setups = preload("res://game/vehicle/saved_setups.gd")
var shell: Node
var title_edit: LineEdit
var choices: OptionButton
var load_button: Button
var status: Label
var overwrite: ConfirmationDialog
var load_confirm: ConfirmationDialog
var comparison: GridContainer
var comparison_values: Array[Label] = []
var pending_name := ""
var pending_load := ""

func _ready() -> void:
	add_theme_constant_override("separation",12)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",18)
	add_child(columns)
	comparison = GridContainer.new()
	comparison.columns = 3
	comparison.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	comparison.add_theme_constant_override("h_separation",15)
	comparison.add_theme_constant_override("v_separation",6)
	columns.add_child(comparison)
	for title in ["SETTING", "ON CAR", "SAVED"]:
		_label(comparison,title)
	for setting in ["Body package","Front wing","Rear wing","Final drive","Sixth gear","Front bar","Rear bar","Fuel load"]:
		_label(comparison,setting).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in range(2):
			var value := _label(comparison,"—")
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			comparison_values.append(value)
	var controls := VBoxContainer.new()
	controls.custom_minimum_size.x = 275
	controls.add_theme_constant_override("separation",8)
	columns.add_child(controls)
	_label(controls,"SAVED FOR THIS TRACK")
	choices = OptionButton.new()
	choices.fit_to_longest_item = false
	choices.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	choices.item_selected.connect(func(_index: int): _compare())
	controls.add_child(choices)
	load_button = Button.new()
	load_button.text = "Load Setup"
	load_button.pressed.connect(_load_selected)
	controls.add_child(load_button)
	controls.add_child(HSeparator.new())
	_label(controls,"SAVE CURRENT CAR")
	title_edit = LineEdit.new()
	title_edit.placeholder_text = "Setup name (e.g. Qualifying or Race)"
	title_edit.max_length = 64
	title_edit.text_submitted.connect(func(_text: String): _save())
	controls.add_child(title_edit)
	var save_button := Button.new()
	save_button.text = "Save Setup"
	save_button.pressed.connect(_save)
	controls.add_child(save_button)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	overwrite = ConfirmationDialog.new()
	overwrite.title = "Replace saved setup?"
	overwrite.confirmed.connect(_write)
	add_child(overwrite)
	load_confirm = ConfirmationDialog.new()
	load_confirm.title = "Discard unapplied edits?"
	load_confirm.confirmed.connect(_load)
	add_child(load_confirm)

func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label

func refresh(selected: String = "") -> void:
	if selected.is_empty() and choices.selected >= 0:
		selected = choices.get_item_text(choices.selected)
	choices.clear()
	for title in Setups.names(shell.practice.track_session_file):
		choices.add_item(title)
		if title == selected: choices.select(choices.item_count-1)
	choices.disabled = choices.item_count == 0
	if choices.disabled:
		choices.text = "No saved setups"
	status.text = "No saved setups for this track yet." if choices.disabled else ""
	_compare()

func _compare() -> void:
	var selected := "" if choices.selected < 0 else choices.get_item_text(choices.selected)
	var saved := Setups.read(shell.practice.track_session_file,selected) if not selected.is_empty() else {}
	load_button.disabled = saved.is_empty()
	var current_values := _summary(Setups.capture(shell.player))
	var saved_values := _summary(saved) if not saved.is_empty() else PackedStringArray()
	for i in range(current_values.size()):
		comparison_values[2*i].text = current_values[i]
		var saved_value := "—" if saved.is_empty() else saved_values[i]
		comparison_values[2*i+1].text = saved_value
		var changed := not saved.is_empty() and saved_value != current_values[i]
		comparison_values[2*i+1].add_theme_color_override("font_color",shell.AMBER if changed else shell.INK)
	if not selected.is_empty() and saved.is_empty():
		status.text = "This setup could not be read."
	elif status.text == "This setup could not be read.":
		status.text = ""

func _summary(data: Dictionary) -> PackedStringArray:
	return PackedStringArray([
		"Speedway" if data.body_package == "speedway" else "Road course",
		"%.2f°" % data.front_wing_deg, "%.2f°" % data.rear_wing_deg,
		"%.2f" % data.final_drive, "%.2f" % data.forward_ratios[5],
		"%.0f%%" % (data.bar_scales_front_rear[0]*100),
		"%.0f%%" % (data.bar_scales_front_rear[1]*100), "%.1f gal" % data.fuel_gal])

func _save() -> void:
	pending_name = title_edit.text.strip_edges()
	if pending_name.is_empty():
		status.text = "Enter a setup name first."
		return
	if pending_name in Setups.names(shell.practice.track_session_file):
		overwrite.dialog_text = "Replace ‘%s’ with the current car setup?" % pending_name
		overwrite.popup_centered()
	else:
		_write()

func _write() -> void:
	if not shell.player.can_adjust_aero():
		status.text = "Park in your pit box to save a setup."
		return
	var error := Setups.save(shell.practice.track_session_file,pending_name,Setups.capture(shell.player))
	refresh(pending_name)
	status.text = "Saved ‘%s’." % pending_name if error == OK else "Could not save setup: "+error_string(error)
	if error == OK and shell.has_pending_edits():
		status.text += " Unapplied edits were excluded."

func _load_selected() -> void:
	if choices.selected < 0: return
	pending_load = choices.get_item_text(choices.selected)
	if shell.has_pending_edits():
		load_confirm.dialog_text = "Load ‘%s’ and discard the unapplied edits?" % pending_load
		load_confirm.popup_centered()
	else:
		_load()

func _load() -> void:
	var error := Setups.load_in_pits(shell.player,shell.practice.track_session_file,pending_load)
	if error == OK:
		shell.refresh_editors()
		_compare()
	status.text = "Loaded ‘%s’." % pending_load if error == OK else "Could not load setup: "+error_string(error)
