extends Control
## Broadcast standings and in-session lap timing for the viewed driver.
const TOP_ROWS := 10
const ROW_HEIGHT := 27
const TOWER_ORIGIN := Vector2(18, 20)
const TOWER_WIDTH := 320.0
const COUNTER_WIDTH := 284.0
const LAP_CARD_WIDTH := 320.0
const ACCENT := Color("c33745")
const INK := Color("13171f")
const WHITE := Color("f5f7fa")
const MUTED := Color("bec8d3")
const FOLLOWED := Color("ffdc8c")
const FASTER := Color("8ee6a1")
const SLOWER := Color("ff929b")

var timing: Node
var camera: Camera3D
var player: Node3D
var font := FontVariation.new()
var rows: Array[Dictionary] = []
var counter_label := ""
var counter_value := ""
var counter_color := WHITE
var refresh_in := 0.0
var show_broadcast := false
var show_live_lap := false
var followed_car: Node3D
var lap_driver := ""
var lap_phase := ""
var live_lap: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.65
	resized.connect(queue_redraw)
	hide()
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)

func set_display(broadcast: bool, lap_timing: bool) -> void:
	if show_broadcast == broadcast and show_live_lap == lap_timing:
		return
	show_broadcast = broadcast
	show_live_lap = lap_timing
	var was_visible := is_visible_in_tree()
	visible = show_broadcast or show_live_lap
	if was_visible and is_visible_in_tree():
		_refresh()

func _on_visibility_changed() -> void:
	set_process(is_visible_in_tree())
	if is_visible_in_tree():
		_refresh()

func _process(delta: float) -> void:
	refresh_in -= delta
	if refresh_in <= 0.0 or followed_car != _subject():
		_refresh()

func _subject() -> Node3D:
	if camera.current and (show_broadcast or camera.follow_player):
		return camera.followed_subject()
	return player

func _refresh() -> void:
	refresh_in = 0.1 if show_live_lap else 0.2
	var session: Node = timing.session
	var racing: bool = session.session_type == session.SessionType.RACE
	var formation: bool = racing and session.status == session.Status.FORMATION
	var standings: Array[Dictionary] = timing.standings()
	if formation:
		standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	var leader: Dictionary = standings[0] if not standings.is_empty() else {}
	followed_car = _subject()
	if show_live_lap:
		live_lap.clear()
		for entry in standings:
			if entry.car == followed_car:
				_refresh_live_lap(entry, leader)
				break
	if show_broadcast:
		_refresh_broadcast(standings, leader, racing, formation)
	queue_redraw()

func _refresh_broadcast(standings: Array[Dictionary], leader: Dictionary, racing: bool, formation: bool) -> void:
	var session: Node = timing.session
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
		elif session.is_cooldown():
			counter_value = "CHECKERED FLAG"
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

func _refresh_live_lap(entry: Dictionary, leader: Dictionary) -> void:
	live_lap = timing.live_lap(entry, leader)
	lap_driver = str(entry.name).to_upper()
	if timing.session.session_type == timing.session.SessionType.QUALIFYING:
		lap_phase = str(entry.get("qualifying_status", "")).to_upper()
		if lap_phase.begins_with("NO TIME"):
			lap_phase = "NO TIME"
	elif entry.get("retired", false):
		lap_phase = "OUT"
	else:
		lap_phase = ("LAP %d" % [entry.laps + 1]) if entry.armed else "OUT LAP"

func _draw() -> void:
	if show_broadcast:
		_draw_broadcast()
	if show_live_lap and not live_lap.is_empty():
		_draw_live_lap()

func _draw_broadcast() -> void:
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

func _draw_live_lap() -> void:
	var origin := Vector2(size.x - LAP_CARD_WIDTH - 18, 20)
	_plate(origin, Vector2(LAP_CARD_WIDTH, 26), 7, Color("10141c"))
	draw_rect(Rect2(origin + Vector2(0, 25), Vector2(LAP_CARD_WIDTH - 7, 2)), ACCENT)
	_text(origin + Vector2(15, 18), lap_driver, 169, 14, FOLLOWED)
	_text(origin + Vector2(186, 18), lap_phase, 118, 12, WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_plate(origin + Vector2(0, 29), Vector2(LAP_CARD_WIDTH, 73), 7, Color(0.061, 0.075, 0.103, 0.95))
	_text(origin + Vector2(15, 47), "LAP TIME", 100, 11, MUTED)
	var elapsed: float = live_lap.elapsed
	var clock_text: String = timing.format_lap(elapsed) if is_finite(elapsed) else "—"
	_text(origin + Vector2(15, 72), clock_text if elapsed != 0.0 else "0:00.000", 100, 21, WHITE)
	_draw_delta(origin + Vector2(130, 0), "VS BEST", live_lap.best_delta, 70)
	_draw_delta(origin + Vector2(220, 0), "VS LEADER", live_lap.leader_delta, 84)
	if live_lap.split > 0:
		_text(origin + Vector2(130, 93), "AT SPLIT %d" % live_lap.split, 174, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_delta(origin: Vector2, heading: String, delta: float, width: float) -> void:
	_text(origin + Vector2(0, 47), heading, width, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var rounded := snappedf(delta, 0.001) if is_finite(delta) else NAN
	var value := "%+.3f" % rounded if is_finite(rounded) else "—"
	var color := FASTER if rounded < 0.0 else SLOWER if rounded > 0.0 else WHITE
	_text(origin + Vector2(0, 72), value, width, 19, color, HORIZONTAL_ALIGNMENT_RIGHT)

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
