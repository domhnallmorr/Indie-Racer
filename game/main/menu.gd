extends Control

## Front-end flow for selecting a weekend and launching an existing session.
enum Screen { MAIN, SETUP, WEEKEND, OPTIONS }

const GAME_SCENE := "res://game/main/main.tscn"
const INCIDENT_MODES := ["off", "ai_only", "everyone"]
const RosterData = preload("res://game/race/roster_data.gd")
const SessionWind = preload("res://game/race/session_wind.gd")
const WeekendPreferences = preload("res://game/main/weekend_preferences.gd")
const WeekendPreview = preload("res://game/main/weekend_preview.gd")
const WeekendQualifyingTable = preload("res://game/main/weekend_qualifying_table.gd")

@onready var main_screen: Control = $Center/MainMenu
@onready var setup_screen: Control = $Center/WeekendSetup
@onready var weekend_screen: Control = $Center/WeekendMenu
@onready var track_select: OptionButton = $Center/WeekendSetup/Panel/Margin/Layout/TrackSelect
@onready var roster_select: OptionButton = $Center/WeekendSetup/Panel/Margin/Layout/RosterSelect
@onready var laps_select: SpinBox = $Center/WeekendSetup/Panel/Margin/Layout/RaceLimits/Laps/LapsSelect
@onready var fuel_select: SpinBox = $Center/WeekendSetup/Panel/Margin/Layout/RaceLimits/Fuel/FuelSelect
@onready var incident_select: OptionButton = $Center/WeekendSetup/Panel/Margin/Layout/IncidentRow/IncidentSelect
@onready var incident_scale: CheckBox = $Center/WeekendSetup/Panel/Margin/Layout/IncidentScale
@onready var strength_select: HSlider = $Center/WeekendSetup/Panel/Margin/Layout/StrengthRow/StrengthSelect
@onready var strength_label: Label = $Center/WeekendSetup/Panel/Margin/Layout/StrengthRow/StrengthLabel
@onready var wind_row: HBoxContainer = $Center/WeekendSetup/Panel/Margin/Layout/WindRow
@onready var wind_mode: OptionButton = wind_row.get_node("WindMode")
@onready var wind_from_label: Label = wind_row.get_node("WindFromLabel")
@onready var wind_direction: OptionButton = wind_row.get_node("WindDirection")
@onready var wind_speed: SpinBox = wind_row.get_node("WindSpeed")
@onready var wind_seed: SpinBox = wind_row.get_node("SessionSeed")
@onready var weekend_preview: WeekendPreview = $Center/WeekendSetup/Preview
@onready var race_summary: RichTextLabel = weekend_preview.summary
@onready var session_board: VBoxContainer = $Center/WeekendMenu/Panel/Margin/Layout
@onready var qualifying_table: WeekendQualifyingTable = session_board.get_node("QualifyingTable")

var current_screen := Screen.MAIN
var selected_track_name := "Mile Oval"
var options_wheel: CanvasLayer
var race_setup_dialog: ConfirmationDialog
var race_setup_select: OptionButton
var race_setup_status: Label
var last_weekend_choices: Dictionary

func _create_race_setup_dialog() -> void:
	race_setup_dialog = ConfirmationDialog.new()
	race_setup_dialog.title = "Choose Race Setup"
	race_setup_dialog.unresizable = true
	race_setup_dialog.ok_button_text = "Start Race"
	race_setup_dialog.min_size = Vector2i(480,220)
	add_child(race_setup_dialog)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size = Vector2(440,140)
	layout.add_theme_constant_override("separation",16)
	race_setup_dialog.add_child(layout)
	var help := Label.new()
	help.text = "Load a saved car setup before joining the grid."
	layout.add_child(help)
	race_setup_select = OptionButton.new()
	layout.add_child(race_setup_select)
	race_setup_status = Label.new()
	race_setup_status.custom_minimum_size = Vector2(440,60)
	race_setup_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(race_setup_status)
	race_setup_select.item_selected.connect(_preview_race_setup)
	race_setup_dialog.confirmed.connect(_start_race_with_setup)

func _setup_track_key() -> String:
	var track_id := str(track_select.get_item_metadata(track_select.selected))
	return str(ContentCatalog.tracks.get(track_id,{}).get("package_path","res://content/tracks/mile_oval"))+"/session.json"

func _preview_race_setup(index: int) -> void:
	var data := preload("res://game/vehicle/saved_setups.gd").read(_setup_track_key(),race_setup_select.get_item_text(index)) if index > 0 else {}
	race_setup_dialog.get_ok_button().disabled = index > 0 and data.is_empty()
	if index == 0:
		race_setup_status.text = "Use the latest applied track settings and a full race tank."
	elif data.is_empty():
		race_setup_status.text = "This saved setup is invalid and cannot be loaded."
	else:
		race_setup_status.text = "Wings %.2f° / %.2f°  •  Final drive %.2f\nFuel %.1f gal (limited to the race tank capacity)." % [data.front_wing_deg,data.rear_wing_deg,data.final_drive,data.fuel_gal]

func _start_race_with_setup() -> void:
	var selection: Dictionary = get_tree().root.get_meta("roster_selection",{}).duplicate(true)
	selection.erase("race_car_setup")
	if race_setup_select.selected > 0:
		var data := preload("res://game/vehicle/saved_setups.gd").read(_setup_track_key(),race_setup_select.get_item_text(race_setup_select.selected))
		if data.is_empty(): return
		selection["race_car_setup"] = data
	get_tree().root.set_meta("roster_selection",selection)
	_on_start_session("race")

func _ready() -> void:
	# Release templates reject scene-path overrides; expose the repeatable
	# profiler only through an explicit diagnostic command-line argument.
	if "--profile-indy-start" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred("res://tools/profile_indy_race_start.tscn")
		return
	if "--profile-indy" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred("res://tools/profile_indy_practice.tscn")
		return
	options_wheel = preload("res://game/input/wheel_input.gd").new()
	options_wheel.menu_mode = true
	options_wheel.close_callback = _on_options_back_pressed
	add_child(options_wheel)
	$Options/Layout/ControlsPanel.menu_wheel = options_wheel
	var selection := WeekendPreferences.DEFAULTS.duplicate()
	selection.merge(WeekendPreferences.read(), true)
	selection.merge(get_tree().root.get_meta("roster_selection", {}), true)
	_populate_tracks(str(selection.track_id))
	_populate_rosters(str(selection.file))
	laps_select.value = selection.race_laps
	fuel_select.value = selection.max_fuel_capacity_gal
	incident_select.add_item("Off")
	incident_select.add_item("AI only")
	incident_select.add_item("Everyone")
	var incident_index := INCIDENT_MODES.find(selection.incident_mode)
	incident_select.select(incident_index if incident_index >= 0 else INCIDENT_MODES.find(WeekendPreferences.DEFAULTS.incident_mode))
	incident_scale.button_pressed = selection.scale_incidents_with_race_length
	track_select.item_selected.connect(func(_index: int): _update_incident_scale())
	laps_select.value_changed.connect(func(_value: float): _update_incident_scale())
	incident_scale.toggled.connect(func(_enabled: bool): _update_incident_scale())
	_update_incident_scale()
	strength_select.value_changed.connect(_on_strength_changed)
	strength_select.value = selection.ai_strength
	_on_strength_changed(strength_select.value)
	wind_mode.add_item("Constant")
	wind_mode.add_item("Random")
	wind_mode.select(maxi(0, SessionWind.MODES.find(selection.wind_mode)))
	var direction_count := SessionWind.DIRECTIONS.size()
	# Keep saved selections and the simulation's input in the toward convention.
	for source_index in range(direction_count):
		var toward_index := (source_index + (direction_count >> 1)) % direction_count
		wind_direction.add_item(SessionWind.DIRECTIONS[source_index], toward_index)
	var saved_direction := clampi(selection.wind_direction, 0, direction_count - 1)
	wind_direction.select(wind_direction.get_item_index(saved_direction))
	wind_speed.value = selection.wind_speed_mph
	wind_seed.value = selection.seed
	wind_mode.item_selected.connect(_update_wind_controls)
	_update_wind_controls(wind_mode.selected)
	last_weekend_choices = _weekend_choices()
	for option: OptionButton in [track_select, roster_select, incident_select, wind_mode, wind_direction]:
		option.item_selected.connect(func(_index: int): _on_weekend_choice_changed())
	for control: Range in [laps_select, fuel_select, strength_select, wind_speed, wind_seed]:
		control.value_changed.connect(func(_value: float): _on_weekend_choice_changed())
	incident_scale.toggled.connect(func(_enabled: bool): _on_weekend_choice_changed())
	if get_tree().root.get_meta("return_to_weekend", false):
		get_tree().root.set_meta("return_to_weekend", false)
		_show_screen(Screen.WEEKEND)
	else:
		_show_screen(Screen.MAIN)

func _populate_tracks(saved_track: String) -> void:
	track_select.clear()
	ContentCatalog.refresh()
	var track_ids := ContentCatalog.tracks.keys()
	track_ids.sort()
	for track_id in track_ids:
		var track: Dictionary = ContentCatalog.tracks[track_id]
		if track.get("available", false):
			track_select.add_item(str(track.get("display_name", track_id)))
			track_select.set_item_metadata(track_select.item_count-1,track_id)
	if track_select.item_count == 0:
		track_select.add_item(selected_track_name)
		track_select.set_item_metadata(0, WeekendPreferences.DEFAULTS.track_id)
	track_select.select(0)
	for track_id in [WeekendPreferences.DEFAULTS.track_id, saved_track]:
		for index in range(track_select.item_count):
			if track_select.get_item_metadata(index) == track_id:
				track_select.select(index)
				break
	selected_track_name = track_select.get_item_text(track_select.selected)

func _populate_rosters(selected_path: String) -> void:
	roster_select.clear()
	for path in RosterData.discover():
		var data: Dictionary = RosterData.new().read_json(path)
		if data.is_empty():
			continue
		roster_select.add_item(str(data.get("display_name", path.get_base_dir().get_file())))
		roster_select.set_item_metadata(roster_select.item_count - 1, path)
	for path in [WeekendPreferences.DEFAULTS.file, selected_path]:
		for index in range(roster_select.item_count):
			if roster_select.get_item_metadata(index) == path:
				roster_select.select(index)
	roster_select.disabled = roster_select.item_count == 0
	$Center/WeekendSetup/Panel/Margin/Layout/Continue.disabled = roster_select.disabled

func _show_screen(screen: Screen) -> void:
	current_screen = screen
	main_screen.visible = screen == Screen.MAIN
	setup_screen.visible = screen == Screen.SETUP
	weekend_screen.visible = screen == Screen.WEEKEND
	$Options.visible = screen == Screen.OPTIONS
	if screen != Screen.OPTIONS:
		var destination := main_screen
		if screen == Screen.SETUP:
			destination = setup_screen
		elif screen == Screen.WEEKEND:
			destination = weekend_screen
		if weekend_preview.get_parent() != destination:
			weekend_preview.reparent(destination, false)
			destination.move_child(weekend_preview, 0)
		weekend_preview.set_main_menu(screen == Screen.MAIN)
		_refresh_weekend_preview()
	options_wheel.capture = ""
	if screen == Screen.MAIN:
		$Center/MainMenu/Panel/Margin/Layout/RaceWeekend.grab_focus()
	elif screen == Screen.SETUP:
		track_select.grab_focus()
	elif screen == Screen.OPTIONS:
		$Options/Layout/Back.grab_focus()
	else:
		_refresh_session_board()

func _refresh_session_board() -> void:
	var track_id := str(track_select.get_item_metadata(track_select.selected))
	var laps := int(laps_select.value)
	var lap_detail := "%d LAP" % laps if laps == 1 else "%d LAPS" % laps
	for session in [
		["PrivateTesting", "private_testing", "SOLO"],
		["Practice", "practice", "FULL FIELD"],
		["Qualifying", "qualifying", "10 MIN"],
		["Race", "race", lap_detail],
	]:
		var button: Button = session_board.get_node(session[0])
		button.disabled = not ContentCatalog.supports_session(track_id, session[1])
		var detail: Label = button.get_node("Detail")
		detail.text = "UNAVAILABLE" if button.disabled else session[2] + "   ›"
		detail.modulate = Color("#99a6b5") if button.disabled else Color.WHITE
		if session[1] != "private_testing":
			button.tooltip_text = "This track does not support this session." if button.disabled else ""
	var results: Array = get_tree().root.get_meta("roster_selection", {}).get("qualifying_results", [])
	qualifying_table.visible = not session_board.get_node("Qualifying").disabled
	qualifying_table.show_results(results if qualifying_table.visible else [])
	if qualifying_table.visible and not results.is_empty() and not session_board.get_node("Race").disabled:
		session_board.get_node("Race").grab_focus()
	elif not session_board.get_node("Practice").disabled:
		session_board.get_node("Practice").grab_focus()
	else:
		session_board.get_node("PrivateTesting").grab_focus()

func _on_weekend_choice_changed() -> void:
	_refresh_weekend_preview()
	_save_weekend_changes()

func _refresh_weekend_preview() -> void:
	var track_id := str(track_select.get_item_metadata(track_select.selected))
	var track: Dictionary = ContentCatalog.tracks.get(track_id, {})
	selected_track_name = track_select.get_item_text(track_select.selected)
	weekend_preview.show_track(track, selected_track_name)
	var metrics := "%d laps   /   %d gal tank   /   AI strength: %d" % [
		int(laps_select.value), int(fuel_select.value), int(strength_select.value),
	]
	var roster := roster_select.get_item_text(roster_select.selected) if roster_select.selected >= 0 else "No roster available"
	var wind := "Calm"
	if wind_mode.selected == 1:
		wind = "Random" if wind_seed.value < 0.0 else "Random (seed %d)" % int(wind_seed.value)
	elif wind_speed.value > 0.0:
		wind = "%d mph from %s" % [int(wind_speed.value), wind_direction.get_item_text(wind_direction.selected)]
	var lines := PackedStringArray([
		"[font_size=21][color=#ffffff][b]%s[/b][/color][/font_size]" % metrics,
		roster.replace("[", "[lb]"),
		"Incidents: %s   /   Wind: %s" % [incident_select.get_item_text(incident_select.selected), wind],
	])
	if incident_scale.button_pressed:
		lines.append("Incident scaling: %d%% of full-distance chance" % roundi(_incident_scale_factor() * 100.0))
	if not ContentCatalog.supports_session(track_id, "practice"):
		lines.append("[color=#ffbd70]Private Testing only[/color]")
	elif track.get("limit_roster_to_pit_boxes", false):
		lines.append("Up to %d opponents (pit stall capacity)" % (int(track.pit_boxes) - 1))
	race_summary.text = "\n".join(lines)

func _on_race_weekend_pressed() -> void:
	_show_screen(Screen.SETUP)

func _on_strength_changed(value: float) -> void:
	strength_label.text = "AI STRENGTH: %d" % int(value)

func _update_wind_controls(index: int) -> void:
	wind_from_label.visible = index == 0
	wind_direction.visible = index == 0
	wind_speed.visible = index == 0
	wind_seed.visible = index == 1

func _weekend_choices() -> Dictionary:
	var choices := {
		"wind_mode": SessionWind.MODES[wind_mode.selected],
		"wind_direction": wind_direction.get_selected_id(),
		"wind_speed_mph": wind_speed.value,
		"seed": int(wind_seed.value),
		"track_id": track_select.get_item_metadata(track_select.selected),
		"race_laps": int(laps_select.value),
		"max_fuel_capacity_gal": fuel_select.value,
		"ai_strength": int(strength_select.value),
		"incident_mode": INCIDENT_MODES[incident_select.selected],
		"scale_incidents_with_race_length": incident_scale.button_pressed,
	}
	if roster_select.selected >= 0:
		choices["file"] = roster_select.get_item_metadata(roster_select.selected)
	return choices

func _save_weekend_changes() -> void:
	var choices := _weekend_choices()
	var changes := {}
	# Returning from a session can show its generated seed. Save only edited fields.
	for key in choices:
		if choices[key] != last_weekend_choices.get(key):
			changes[key] = choices[key]
	if WeekendPreferences.save_changes(changes) == OK:
		last_weekend_choices = choices

func _full_distance_laps() -> int:
	var track_id := str(track_select.get_item_metadata(track_select.selected))
	var package: Dictionary = ContentCatalog.tracks.get(track_id,{})
	var path := str(package.get("package_path","res://content/tracks/mile_oval"))+"/session.json"
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return maxi(1,int(data.get("race",{}).get("full_distance_laps",200))) if data is Dictionary else 200

func _incident_scale_factor() -> float:
	return preload("res://game/race/incident_rules.gd").distance_scale(int(laps_select.value),_full_distance_laps(),incident_scale.button_pressed)

func _update_incident_scale() -> void:
	incident_scale.text = "Scale incidents with race length (%d%%)" % roundi(_incident_scale_factor()*100.0)
	incident_scale.tooltip_text = "Scale failures, punctures, scripted spins and debris by laps / full distance (%d laps). Capped at 100%%. Physical collisions are unchanged." % _full_distance_laps()

func _on_options_pressed() -> void:
	_show_screen(Screen.OPTIONS)

func _on_options_back_pressed() -> void:
	_show_screen(Screen.MAIN)
	$Center/MainMenu/Panel/Margin/Layout/Options.grab_focus()

func _on_setup_continue_pressed() -> void:
	if roster_select.selected < 0:
		return
	_save_weekend_changes()
	get_tree().root.set_meta("roster_selection", _weekend_choices())
	_show_screen(Screen.WEEKEND)

func _on_back_pressed() -> void:
	_show_screen(Screen.MAIN)

func _on_weekend_back_pressed() -> void:
	_show_screen(Screen.SETUP)

func _on_start_session(mode: String) -> void:
	if not ContentCatalog.supports_session(str(track_select.get_item_metadata(track_select.selected)), mode):
		return
	_save_weekend_changes()
	var selection: Dictionary = get_tree().root.get_meta("roster_selection", {}).duplicate(true)
	selection.merge(_weekend_choices(), true)
	selection["session_mode"] = mode
	if mode == "qualifying":
		selection.erase("qualifying_grid")
		selection.erase("qualifying_results")
	get_tree().root.set_meta("roster_selection", selection)
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_practice_pressed() -> void:
	_on_start_session("practice")

func _on_private_testing_pressed() -> void:
	_on_start_session("private_testing")

func _on_qualifying_pressed() -> void:
	_on_start_session("qualifying")

func _on_race_pressed() -> void:
	if race_setup_dialog == null: _create_race_setup_dialog()
	race_setup_select.clear()
	race_setup_select.add_item("Current track setup")
	for title in preload("res://game/vehicle/saved_setups.gd").names(_setup_track_key()):
		race_setup_select.add_item(title)
	race_setup_select.select(0)
	_preview_race_setup(0)
	race_setup_dialog.popup_centered()

func _on_quit_pressed() -> void:
	get_tree().quit()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and current_screen == Screen.OPTIONS:
		_on_options_back_pressed()
		get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and current_screen != Screen.MAIN:
		if current_screen == Screen.OPTIONS:
			_on_options_back_pressed()
		else:
			_show_screen(Screen.SETUP if current_screen == Screen.WEEKEND else Screen.MAIN)
		get_viewport().set_input_as_handled()
