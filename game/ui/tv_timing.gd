extends Control
## Broadcast graphics for the trackside camera.
const TOP_ROWS := 10
const ROW_HEIGHT := 27
const TOWER_ORIGIN := Vector2(18, 20)
const TOWER_WIDTH := 320.0
const COUNTER_WIDTH := 284.0
const ACCENT := Color("c33745")
const INK := Color("13171f")
const WHITE := Color("f5f7fa")
const MUTED := Color("bec8d3")
const FOLLOWED := Color("ffdc8c")

var timing: Node
var camera: Camera3D
var font := FontVariation.new()
var rows: Array[Dictionary] = []
var counter_label := ""
var counter_value := ""
var counter_color := WHITE
var refresh_in := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.65
	resized.connect(queue_redraw)
	hide()
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)

func _on_visibility_changed() -> void:
	set_process(is_visible_in_tree())
	if is_visible_in_tree():
		_refresh()

func _process(delta: float) -> void:
	refresh_in -= delta
	if refresh_in <= 0.0:
		_refresh()

func _refresh() -> void:
	refresh_in = 0.2
	var session: Node = timing.session
	var racing: bool = session.session_type == session.SessionType.RACE
	var formation: bool = racing and session.status == session.Status.FORMATION
	var standings: Array[Dictionary] = timing.standings()
	if formation:
		standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	var leader: Dictionary = standings[0] if not standings.is_empty() else {}
	var followed_car: Node3D = camera.followed_subject()
	rows.clear()
	for i in range(standings.size()):
		var entry := standings[i]
		var followed: bool = entry.car == followed_car
		if i >= TOP_ROWS and not followed:
			continue
		var roster: Dictionary = entry.car.get_meta("roster_entry", {})
		rows.append({
			"position": i + 1,
			"name": str(entry.name).to_upper(),
			"number": str(roster.get("number", "—")),
			"color": Color.from_string(str(roster.get("colour", "")), Color("9ba8b8")),
			"gap": "—" if formation else timing.gap_to_leader(entry, leader),
			"followed": followed,
		})

	counter_label = session.display_name().to_upper()
	counter_color = WHITE
	if racing:
		if formation:
			counter_value = "FORMATION LAP"
		elif session.status == session.Status.FINISHED:
			counter_value = "RACE COMPLETE"
		else:
			counter_value = "LAP %d / %d" % [mini(int(leader.get("laps", 0)) + 1, session.race_laps), session.race_laps]
			if session.race_control != null and session.race_control.active():
				counter_label = "CAUTION"
				counter_color = FOLLOWED
	elif session.status == session.Status.FINISHED:
		counter_value = "SESSION COMPLETE"
	elif session.session_type == session.SessionType.QUALIFYING:
		var control: Node = session.qualifying_control
		var seconds := int(control.attempt_seconds if control != null else timing.clock)
		counter_value = "%02d:%02d" % [int(seconds / 60.0), seconds % 60]
	else:
		counter_value = session.clock_text()
	queue_redraw()

func _draw() -> void:
	var counter := Vector2((size.x - COUNTER_WIDTH) * 0.5, 0)
	_plate(counter, Vector2(COUNTER_WIDTH, 41), 8, Color("10141c"))
	draw_rect(Rect2(counter + Vector2(0, 40), Vector2(COUNTER_WIDTH - 8, 2)), ACCENT)
	_text(counter + Vector2(13, 25), counter_label, 122, 12, counter_color)
	draw_line(counter + Vector2(136, 9), counter + Vector2(136, 32), Color("424a57"))
	_text(counter + Vector2(145, 26), counter_value, 126, 15, WHITE, HORIZONTAL_ALIGNMENT_CENTER)

	_plate(TOWER_ORIGIN, Vector2(TOWER_WIDTH, 26), 7, Color("10141c"))
	draw_rect(Rect2(TOWER_ORIGIN + Vector2(0, 25), Vector2(TOWER_WIDTH - 7, 2)), ACCENT)
	_text(TOWER_ORIGIN + Vector2(15, 18), "TIMING", 140, 13, WHITE)
	_text(TOWER_ORIGIN + Vector2(205, 18), "GAP TO LEADER", 99, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

	for i in range(rows.size()):
		var origin := TOWER_ORIGIN + Vector2(0, 30 + i * ROW_HEIGHT)
		if i >= TOP_ROWS:
			origin.y += 5
		_draw_row(origin, rows[i])

func _draw_row(origin: Vector2, row: Dictionary) -> void:
	var background := Color("302a23") if row.followed else Color(0.061, 0.075, 0.103, 0.95)
	var trim := FOLLOWED if row.followed else ACCENT
	_plate(origin + Vector2(0, 1), Vector2(TOWER_WIDTH, 25), 7, trim)
	_plate(origin, Vector2(TOWER_WIDTH, 24), 7, background)
	_plate(origin + Vector2(1, 1), Vector2(40, 22), 7, Color("e8edf2"))
	var number_color: Color = row.color
	_plate(origin + Vector2(42, 1), Vector2(42, 22), 7, number_color)
	_text(origin + Vector2(4, 17), str(row.position), 30, 14, INK, HORIZONTAL_ALIGNMENT_CENTER)
	var number_ink := INK if number_color.get_luminance() > 0.36 else WHITE
	_text(origin + Vector2(45, 17), row.number, 31, 14, number_ink, HORIZONTAL_ALIGNMENT_CENTER)
	_text(origin + Vector2(90, 17), row.name, 147, 14, FOLLOWED if row.followed else WHITE)
	_text(origin + Vector2(239, 17), row.gap, 65, 13, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

func _plate(origin: Vector2, extent: Vector2, slant: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		origin + Vector2(slant, 0),
		origin + Vector2(extent.x, 0),
		origin + Vector2(extent.x - slant, extent.y),
		origin + Vector2(0, extent.y),
	]), color)

func _text(at: Vector2, value: String, width: float, font_size: int, color: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	while font_size > 11 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	draw_string(font, at, value, alignment, width, font_size, color)
