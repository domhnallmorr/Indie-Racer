extends PanelContainer
var timing: Node
@export var embedded := false
var wide_layout := false
var shell: Control
var rows: Array[Label] = []
var refresh_time := 0.0
var title: Label
var subtitle: Label
var qualifying := false
var column_count := 5

func _ready() -> void:
	if not embedded:
		set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		offset_left = -440
		offset_right = -18
		offset_top = 18
	else:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.025,.04,.06,.94)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel",style)
	var column := VBoxContainer.new()
	add_child(column)
	title = Label.new()
	if wide_layout:
		title.add_theme_font_size_override("font_size",22)
	column.add_child(title)
	subtitle = Label.new()
	subtitle.add_theme_font_size_override("font_size",15 if wide_layout else 12)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(subtitle)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not embedded: scroll.custom_minimum_size.y = 300
	column.add_child(scroll)
	var grid := GridContainer.new()
	qualifying = timing.session.session_type == timing.session.SessionType.QUALIFYING
	column_count = 7 if qualifying else 5
	grid.columns = column_count
	grid.add_theme_constant_override("h_separation",14)
	if wide_layout:
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("v_separation",6)
	scroll.add_child(grid)
	for heading in (["POS", "DRIVER", "LAP 1", "LAP 2", "TOTAL", "GAP", "STATUS"] if qualifying else ["POS", "DRIVER", "BEST", "LAST", "LAPS"]):
		var label := Label.new()
		label.text = heading
		label.add_theme_font_size_override("font_size",15 if wide_layout else 13)
		if wide_layout and heading != "POS":
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(label)
	for i in range(timing.entries.size()*column_count):
		var label := Label.new()
		label.add_theme_font_size_override("font_size",17 if wide_layout else 14)
		grid.add_child(label)
		rows.append(label)
	refresh()
	if not embedded:
		hide()

func _unhandled_input(event: InputEvent) -> void:
	if embedded:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_9:
		_toggle()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_9 and event.physical_keycode == 0:
		_toggle()

func _toggle() -> void:
	visible = not visible
	refresh()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	refresh_time += delta
	if refresh_time >= .2:
		refresh_time = 0
		refresh()

func refresh() -> void:
	var racing: bool = timing.session.session_type == timing.session.SessionType.RACE
	title.text = "RACE STANDINGS" if racing else timing.session.display_name().to_upper()+" TIMING"
	subtitle.text = "Position by laps and track progress" if racing else "Position by best lap • out-lap not counted"
	if qualifying: subtitle.text = "Two consecutive timed laps combined • one warm-up lap • one car at a time"
	var sorted: Array = timing.standings()
	for i in range(sorted.size()):
		var entry: Dictionary = sorted[i]
		var values := [str(i+1),entry.name,timing.format_lap(entry.best),timing.format_lap(entry.last),str(entry.laps)]
		if qualifying:
			var laps: Array = entry.get("qualifying_laps", [])
			var total: float = entry.get("qualifying_total", 0.0)
			var leader: float = sorted[0].get("qualifying_total", 0.0)
			values = [str(i+1), entry.name, timing.format_lap(laps[0] if laps.size() > 0 else 0.0), timing.format_lap(laps[1] if laps.size() > 1 else 0.0), timing.format_lap(total), ("+%.3f" % (total-leader) if total > 0.0 and i > 0 else "—"), entry.get("qualifying_status", "Waiting")]
		if entry.get("retired",false):
			values[1] += " — OUT (engine)"
		for cell in range(column_count):
			rows[i*column_count+cell].text = values[cell]
			rows[i*column_count+cell].tooltip_text = str(entry.get("retirement_reason","Retired")) if entry.get("retired",false) else ("Returning to pits — Other" if entry.car.get_meta("withdrawing",false) else ("Fuel strategy: +%d laps per tank" % int(entry.car.get_meta("strategy_extra_laps",0)) if racing else ""))
			rows[i*column_count+cell].modulate = Color(1,.9,.5) if entry.name == "Player" else Color.WHITE
