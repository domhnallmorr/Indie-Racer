extends VBoxContainer

const LapTiming = preload("res://game/race/lap_timing.gd")
const HEADINGS := ["POS", "DRIVER", "LAP 1", "LAP 2", "TOTAL / STATUS"]
const COLUMN_WIDTHS := [30, 0, 62, 62, 96]
const CELL_SEPARATION := 6
const ROW_INSET := 9

@export var timing_font: Font

@onready var header: PanelContainer = $Header
@onready var scroll: ScrollContainer = $Body/Scroll
@onready var entries: VBoxContainer = $Body/Scroll/Entries
@onready var empty: Label = $Body/Empty
@onready var field_count: Label = $Title/FieldCount

var row_styles: Array[StyleBoxFlat] = []

func _ready() -> void:
	for color: Color in [Color("#132539"), Color("#0e1e30"), Color("#2d2b24")]:
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.content_margin_left = ROW_INSET
		style.content_margin_right = ROW_INSET
		row_styles.append(style)
	var header_style := header.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	header_style.content_margin_left = ROW_INSET
	header_style.content_margin_right = ROW_INSET + scroll.get_v_scroll_bar().get_combined_minimum_size().x
	header.add_theme_stylebox_override("panel", header_style)
	_add_cells(header, HEADINGS, true)
	scroll.gui_input.connect(_on_scroll_input)

func show_results(results: Array) -> void:
	for row in entries.get_children():
		entries.remove_child(row)
		row.queue_free()
	scroll.scroll_vertical = 0
	scroll.visible = not results.is_empty()
	empty.visible = results.is_empty()
	field_count.text = "%02d DRIVERS" % results.size() if results.size() != 1 else "01 DRIVER"
	field_count.visible = not results.is_empty()
	for index in range(results.size()):
		var result: Dictionary = results[index]
		var laps: Array = result.get("laps", [])
		var total := float(result.get("total", result.get("best", 0.0)))
		var status := str(result.get("status", "No time"))
		var row := PanelContainer.new()
		row.custom_minimum_size.y = 27.0
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var on_pole := index == 0 and total > 0.0
		row.add_theme_stylebox_override("panel", row_styles[2 if on_pole else index % 2])
		entries.add_child(row)
		var lap_one := _display_time(float(laps[0])) if laps.size() > 0 else "—"
		var lap_two := _display_time(float(laps[1])) if laps.size() > 1 else "—"
		var values := [
			"%02d" % (index + 1), str(result.get("name", "")), lap_one, lap_two,
			_display_time(total) if total > 0.0 else status.trim_prefix("No time: "),
		]
		var cells := _add_cells(row, values)
		if on_pole:
			cells[0].add_theme_color_override("font_color", Color("#ffc476"))
			cells[4].add_theme_color_override("font_color", Color("#ffc476"))
		if total <= 0.0:
			cells[4].add_theme_color_override("font_color", Color("#a3b9cd"))
			cells[4].remove_theme_font_override("font")
			cells[4].tooltip_text = status
			cells[4].mouse_filter = Control.MOUSE_FILTER_PASS

func _add_cells(row: PanelContainer, values: Array, heading := false) -> Array[Label]:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", CELL_SEPARATION)
	row.add_child(line)
	var cells: Array[Label] = []
	for index in range(values.size()):
		var cell := Label.new()
		cell.text = values[index]
		cell.custom_minimum_size.x = COLUMN_WIDTHS[index]
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.add_theme_font_size_override("font_size", 12 if heading else 14)
		match index:
			0:
				cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			1:
				cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if not heading:
					cell.tooltip_text = cell.text
					cell.mouse_filter = Control.MOUSE_FILTER_PASS
			_:
				cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if heading:
			cell.add_theme_color_override("font_color", Color("#b7cde0"))
		elif index != 1:
			cell.add_theme_font_override("font", timing_font)
		line.add_child(cell)
		cells.append(cell)
	return cells

func _display_time(seconds: float) -> String:
	return LapTiming.format_lap(seconds) if seconds > 0.0 else "—"

func _on_scroll_input(event: InputEvent) -> void:
	if not scroll.has_focus():
		return
	var direction := int(event.is_action_pressed("ui_page_down")) - int(event.is_action_pressed("ui_page_up"))
	if direction != 0:
		scroll.scroll_vertical += roundi(scroll.size.y) * direction
		scroll.accept_event()
