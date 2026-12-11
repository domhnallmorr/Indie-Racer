extends Control

const LapTiming = preload("res://game/race/lap_timing.gd")
const QUALIFYING_HEADERS := ["Pos", "Driver", "Lap 1", "Lap 2", "Total", "Gap", "Status"]
const RACE_HEADERS := ["Pos", "Driver", "Grid", "Laps", "Best lap", "Laps led", "Status"]
const INCIDENT_HEADERS := ["Race time", "Race lap", "Driver(s)", "Incident", "Details"]
const QUALIFYING_CSV := ["position", "driver", "lap_1_seconds", "lap_2_seconds", "total_seconds", "gap_seconds", "status"]
const RACE_CSV := ["position", "driver", "grid", "laps_completed", "best_lap_seconds", "laps_led", "most_laps_led", "status"]
const INCIDENT_CSV := ["race_time_seconds", "race_lap", "drivers", "incident", "details"]

@onready var tabs: TabContainer = %Tabs
@onready var results_table: Tree = %Classification
@onready var incidents_table: Tree = %IncidentTable
@onready var export_button: Button = %Export
@onready var save_dialog: FileDialog = %SaveCSV
@onready var export_status: Label = %ExportStatus

var results: Dictionary
var race := false
var exporting_incidents := false

func _ready() -> void:
	results = get_tree().root.get_meta("session_results", {})
	get_tree().root.remove_meta("session_results")
	race = results.get("mode") == "race"
	%Heading.text = "Race results" if race else "Qualifying results"
	var track := str(results.get("track_name", ""))
	%Track.text = "%s  /  %d laps" % [track, results.race_laps] if race else track
	var rows: Array = results.get("rows", [])
	var incidents: Array = results.get("incidents", [])
	tabs.tabs_visible = race
	if race:
		tabs.set_tab_title(1, "Incidents (%d)" % incidents.size())
		_show_race_summary(rows)
		_setup_table(incidents_table, INCIDENT_HEADERS, [100, 82, 162, 162, 260], [0, 0, 2, 1, 4], [1])
		var incident_root := incidents_table.create_item()
		for incident in incidents:
			_add_row(incidents_table, incident_root, _incident_cells(incident, false))
		incidents_table.visible = not incidents.is_empty()
		%NoIncidents.visible = incidents.is_empty()
	else:
		tabs.set_tab_hidden(1, true)
		%Summary.hide()

	_setup_table(results_table, RACE_HEADERS if race else QUALIFYING_HEADERS,
		[50, 165, 82, 82, 100, 83, 180], [0, 3, 0, 0, 0, 0, 2], [0, 2, 3, 4, 5])
	var result_root := results_table.create_item()
	for index in range(rows.size()):
		var row: Dictionary = rows[index]
		_add_row(results_table, result_root, _result_cells(index + 1, row, false), row.get("player", row.get("id") == "player"))

	%Continue.pressed.connect(_return_to_weekend)
	tabs.tab_changed.connect(_on_tab_changed)
	export_button.pressed.connect(_open_export)
	save_dialog.file_selected.connect(_export)
	var documents := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if DirAccess.dir_exists_absolute(documents):
		save_dialog.current_dir = documents

func _show_race_summary(rows: Array) -> void:
	%Winner.text = "Winner  •  %s" % rows[0].name if not rows.is_empty() and rows[0].status == "Finished" else "No finisher"
	var leaders: Array = results.leaders
	var count: int = results.most_laps_led
	%LapsLed.text = "Most laps led  •  %s (%d %s)" % [", ".join(leaders), count, "lap" if count == 1 else "laps"] if count > 0 else "No laps led recorded"

func _setup_table(table: Tree, headers: Array, widths: Array, ratios: Array, centered: Array) -> void:
	table.columns = headers.size()
	table.column_titles_visible = true
	table.hide_root = true
	table.select_mode = Tree.SELECT_ROW
	for column in range(headers.size()):
		table.set_column_title(column, headers[column])
		table.set_column_custom_minimum_width(column, widths[column])
		table.set_column_expand(column, ratios[column] > 0)
		if ratios[column] > 0:
			table.set_column_expand_ratio(column, ratios[column])
		var alignment := HORIZONTAL_ALIGNMENT_CENTER if column in centered else HORIZONTAL_ALIGNMENT_LEFT
		table.set_column_title_alignment(column, alignment)

func _add_row(table: Tree, parent: TreeItem, cells: PackedStringArray, player := false) -> void:
	var item := table.create_item(parent)
	for column in range(cells.size()):
		item.set_text(column, cells[column])
		item.set_tooltip_text(column, cells[column])
		item.set_text_alignment(column, table.get_column_title_alignment(column))
		item.set_text_overrun_behavior(column, TextServer.OVERRUN_TRIM_ELLIPSIS)
		if player:
			item.set_custom_color(column, Color("#ffd199"))

func _result_cells(position: int, row: Dictionary, csv: bool) -> PackedStringArray:
	if race:
		var cells := PackedStringArray([str(position), row.name, str(row.grid), str(row.laps),
			_time_cell(row.best, csv), str(row.led)])
		if csv:
			cells.append("yes" if row.led > 0 and row.led == results.most_laps_led else "no")
		cells.append(row.status)
		return cells

	var laps: Array = row.laps
	var gap := "" if csv else "—"
	if row.total > 0.0:
		var pole: Dictionary = results.rows[0]
		var delta: float = row.total - pole.total
		if csv or position > 1:
			gap = "%.3f" % delta if csv else "+%.3f s" % delta
	return PackedStringArray([str(position), row.name, _time_cell(laps[0] if laps.size() > 0 else 0.0, csv),
		_time_cell(laps[1] if laps.size() > 1 else 0.0, csv), _time_cell(row.total, csv), gap, row.status])

func _incident_cells(row: Dictionary, csv: bool) -> PackedStringArray:
	var at := "%.3f" % row.time if csv else (LapTiming.format_lap(row.time) if row.time > 0.0 else "0:00.000")
	return PackedStringArray([at, str(row.lap), row.driver, row.kind, row.details])

func _time_cell(seconds: float, csv: bool) -> String:
	if seconds <= 0.0:
		return "" if csv else "—"
	return "%.3f" % seconds if csv else LapTiming.format_lap(seconds)

func _on_tab_changed(tab: int) -> void:
	export_button.text = "Export incidents CSV" if tab == 1 else "Export results CSV"
	export_status.text = ""

func _open_export() -> void:
	exporting_incidents = tabs.current_tab == 1
	var suffix := "race-incidents" if exporting_incidents else "%s-results" % results.get("mode", "session")
	save_dialog.current_file = "%s-%s.csv" % [results.get("track_id", "oval"), suffix]
	save_dialog.popup_centered_ratio(0.7)

func _export(path: String) -> void:
	var error := _write_csv(path)
	export_status.text = "Saved %s" % path.get_file() if error == OK else "Export failed (%s)" % error_string(error)
	export_status.tooltip_text = path

func _write_csv(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if exporting_incidents:
		if not file.store_csv_line(PackedStringArray(INCIDENT_CSV)):
			return ERR_FILE_CANT_WRITE
		for incident in results.get("incidents", []):
			if not file.store_csv_line(_incident_cells(incident, true)):
				return ERR_FILE_CANT_WRITE
	else:
		if not file.store_csv_line(PackedStringArray(RACE_CSV if race else QUALIFYING_CSV)):
			return ERR_FILE_CANT_WRITE
		var rows: Array = results.get("rows", [])
		for index in range(rows.size()):
			if not file.store_csv_line(_result_cells(index + 1, rows[index], true)):
				return ERR_FILE_CANT_WRITE
	file.flush()
	return file.get_error()

func _return_to_weekend() -> void:
	get_tree().root.set_meta("return_to_weekend", true)
	get_tree().change_scene_to_file("res://game/main/menu.tscn")
