extends VBoxContainer
const Setups = preload("res://game/vehicle/saved_setups.gd")
var shell: Node
var title_edit: LineEdit
var choices: OptionButton
var status: Label
var overwrite: ConfirmationDialog
var pending_name := ""

func _ready() -> void:
	add_theme_constant_override("separation",12)
	var help := Label.new()
	help.text = "Save the applied car settings: wings, gears, suspension and fuel.\nApply edits on each setup page first. Setups are saved for this track."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)
	title_edit = LineEdit.new()
	title_edit.placeholder_text = "Setup name (e.g. Qualifying or Race)"
	title_edit.max_length = 64
	add_child(title_edit)
	var save_button := Button.new()
	save_button.text = "Save Current Car Setup"
	save_button.pressed.connect(_save)
	add_child(save_button)
	choices = OptionButton.new()
	add_child(choices)
	var load_button := Button.new()
	load_button.text = "Load Selected Setup"
	load_button.pressed.connect(_load_selected)
	add_child(load_button)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	overwrite = ConfirmationDialog.new()
	overwrite.title = "Replace saved setup?"
	overwrite.confirmed.connect(_write)
	add_child(overwrite)

func refresh(selected: String = "") -> void:
	choices.clear()
	for title in Setups.names(shell.practice.track_session_file):
		choices.add_item(title)
		if title == selected: choices.select(choices.item_count-1)
	choices.disabled = choices.item_count == 0
	status.text = "No saved setups for this track yet." if choices.disabled else ""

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

func _load_selected() -> void:
	if choices.selected < 0: return
	var title := choices.get_item_text(choices.selected)
	var error := Setups.load_in_pits(shell.player,shell.practice.track_session_file,title)
	status.text = "Loaded ‘%s’." % title if error == OK else "Could not load setup: "+error_string(error)
