extends PanelContainer
var practice: Node
@export var embedded := false
var shell: Control
var choices := OptionButton.new()
var seed_input := SpinBox.new()
var preview := Label.new()
var start := Button.new()
var paths: Array[String] = []
var record_ai := CheckButton.new()
var record_player := CheckButton.new()
var session_choice := OptionButton.new()
const SESSION_MODES = ["practice", "race", "qualifying", "private_testing"]
const WeekendPreferences = preload("res://game/main/weekend_preferences.gd")

func _ready() -> void:
	if not embedded:
		set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		offset_left = -440
		offset_right = -18
		offset_top = 18
		custom_minimum_size = Vector2(410,0)
	else:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
	z_index = 20
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.025,.04,.06,.98)
	style.set_content_margin_all(16)
	add_theme_stylebox_override("panel",style)
	var column := VBoxContainer.new()
	add_child(column)
	var title := Label.new()
	title.text = "Choose the session format and starting field"
	title.add_theme_font_size_override("font_size",18)
	column.add_child(title)
	session_choice.add_item("Practice")
	session_choice.add_item("%d-lap rolling-start race" % practice.track_data.race_laps)
	session_choice.add_item("10-minute qualifying")
	session_choice.add_item("Private Testing")
	var track_id: String = str(get_tree().root.get_meta("roster_selection", {}).get("track_id", "mile_oval"))
	for index in range(SESSION_MODES.size()):
		session_choice.set_item_disabled(index, not ContentCatalog.supports_session(track_id, SESSION_MODES[index]))
	session_choice.select(SESSION_MODES.find(practice.session_mode))
	column.add_child(session_choice)
	column.add_child(choices)
	paths = preload("res://game/race/roster_data.gd").discover()
	for path in paths:
		var model = preload("res://game/race/roster_data.gd").new()
		var data: Dictionary = model.read_json(path)
		choices.add_item(str(data.get("display_name",path.get_base_dir().get_file())))
		if path == practice.roster_file:
			choices.select(choices.item_count-1)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0,250)
	column.add_child(scroll)
	scroll.add_child(preview)
	var label := Label.new()
	label.text = "Session seed (-1 = new random session)"
	column.add_child(label)
	seed_input.min_value = -1
	seed_input.max_value = 2147483647
	seed_input.value = practice.roster_seed
	column.add_child(seed_input)
	var current := Label.new()
	current.text = "Current seed: %d  •  Wind: %s" % [practice.active_seed,practice.wind.description()]
	column.add_child(current)
	record_player.text = "Record player telemetry"
	record_player.button_pressed = practice.player_telemetry_enabled
	record_player.tooltip_text = "Start or stop recording now. F11 also toggles player recording while driving."
	record_player.toggled.connect(practice.player.set_telemetry_recording)
	practice.player.telemetry_recording_changed.connect(record_player.set_pressed_no_signal)
	column.add_child(record_player)
	record_player.visible = not practice.spectator_mode
	record_ai.text = "Record AI telemetry"
	record_ai.button_pressed = practice.ai_telemetry_enabled
	record_ai.tooltip_text = "Start or stop recording for the current AI field."
	record_ai.toggled.connect(practice.set_ai_telemetry_recording)
	column.add_child(record_ai)
	_update_start_text()
	column.add_child(start)
	start.disabled = paths.is_empty()
	start.pressed.connect(func():
		var selection: Dictionary = get_tree().root.get_meta("roster_selection", {}).duplicate(true)
		var selected_file: String = paths[choices.selected] if not paths.is_empty() else practice.roster_file
		if selected_file != practice.roster_file or session_choice.selected == 2:
			selection.erase("qualifying_grid")
			selection.erase("qualifying_results")
		var changes := {}
		if selected_file != practice.roster_file:
			changes["file"] = selected_file
		if int(seed_input.value) != practice.roster_seed:
			changes["seed"] = int(seed_input.value)
		WeekendPreferences.save_changes(changes)
		selection.merge({"file":selected_file,"seed":int(seed_input.value),"ai_telemetry":record_ai.button_pressed,"player_telemetry":record_player.button_pressed,"session_mode":SESSION_MODES[session_choice.selected],"race_laps":practice.track_data.race_laps,"max_fuel_capacity_gal":practice.max_fuel_capacity_gal}, true)
		get_tree().root.set_meta("roster_selection", selection)
		get_tree().reload_current_scene())
	var weekend := Button.new()
	weekend.text = "Return to Race Weekend"
	weekend.pressed.connect(practice._return_to_weekend)
	column.add_child(weekend)
	choices.item_selected.connect(func(_index): _preview())
	session_choice.item_selected.connect(func(_index):
		_update_start_text()
		_preview())
	_preview()
	if not embedded:
		hide()

func _update_start_text() -> void:
	start.text = "Start %d-lap race" % practice.track_data.race_laps if session_choice.selected == 1 else ("Restart qualifying" if session_choice.selected == 2 else "Restart practice")
	if get_tree().root.get_meta("roster_selection", {}).get("spectator", false):
		start.text = ["Watch practice", "Watch %d-lap race" % practice.track_data.race_laps, "Watch qualifying", "Start Private Testing"][session_choice.selected]
	if session_choice.selected == 3:
		start.text = "Start Private Testing"

func _preview() -> void:
	var private_test: bool = session_choice.selected == 3
	choices.disabled = private_test
	record_ai.disabled = private_test and practice.ai_cars.is_empty()
	if private_test:
		start.disabled = false
		preview.text = "Player car only. Lap timing, fuel, tyres and pit setup remain available."
		return
	if paths.is_empty():
		start.disabled = true
		preview.text = "No rosters found"
		return
	var model = preload("res://game/race/roster_data.gd").new()
	if not model.load_roster(paths[choices.selected]):
		start.disabled = true
		preview.text = "Invalid roster: "+"; ".join(model.errors)
		return
	start.disabled = false
	preview.text = ""
	var track_id: String = practice.track_session_file.get_base_dir().get_file()
	if ContentCatalog.tracks.get(track_id,{}).get("limit_roster_to_pit_boxes",false):
		var spectator: bool = get_tree().root.get_meta("roster_selection", {}).get("spectator", false)
		model.limit_to_capacity(practice.track_data.pit_boxes.size() - (0 if spectator else 1))
		preview.text = "%d AI drivers fit this track's assigned pit stalls.\n" % model.entries.size()
	for entry in model.entries:
		preview.text += "#%s  %s — %s\n" % [entry.number,entry.driver_name,entry.team]

func _unhandled_input(event: InputEvent) -> void:
	if embedded:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F12:
		visible = not visible
		get_viewport().set_input_as_handled()
