extends "res://game/ui/broadcast_panel.gd"
## Broadcast standings and in-session lap timing for the viewed driver.
const TOP_ROWS := 10
const ROW_HEIGHT := 27
const TOWER_ORIGIN := Vector2(18, 20)
const TOWER_WIDTH := 320.0
const COUNTER_WIDTH := 284.0
const LAP_CARD_WIDTH := 320.0
const DIRECTOR_CARD_WIDTH := 382.0
const CAUTION_STOP_ROWS := 3
const CAUTION_STOP_PAGE_SECONDS := 5.0

var timing: Node
var camera: Camera3D
var player: Node3D
var director: Node
var director_graphics := false
var spectator_view := false
var director_card: Dictionary = {}
var rows: Array[Dictionary] = []
var counter_label := ""
var counter_value := ""
var counter_color := WHITE
var caution_heading := ""
var caution_status := ""
var caution_stops: Array[Dictionary] = []
var caution_stop_page := 0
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
	super()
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
	if director_graphics:
		_refresh_director_card(standings, racing, formation)
	else:
		director_card.clear()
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
	caution_heading = ""
	caution_status = ""
	caution_stops.clear()
	if racing:
		if formation:
			counter_value = "FORMATION LAP"
		elif session.status == session.Status.FINISHED:
			counter_value = "RACE COMPLETE"
		elif session.is_cooldown():
			counter_value = "CHECKERED FLAG"
		else:
			counter_value = "LAP %d / %d" % [mini(int(leader.get("laps", 0)) + 1, session.race_laps), session.race_laps]
			var control: Node = session.race_control
			if control != null and control.active():
				counter_label = "CAUTION"
				counter_color = FOLLOWED
				caution_heading = control.caution_heading()
				caution_status = control.caution_status()
				for car: Node3D in control.caution_emergency_services:
					var roster: Dictionary = car.get_meta("roster_entry", {})
					var number := "#%s  " % roster.number if roster.has("number") else ""
					caution_stops.append({"name": number + str(car.get_meta("driver_name", "Player")),
						"service": control.caution_emergency_services[car]})
				var pages := maxi(1, ceili(float(caution_stops.size()) / CAUTION_STOP_ROWS))
				caution_stop_page = floori(maxf(0.0, timing.clock - control.caution_started) / CAUTION_STOP_PAGE_SECONDS) % pages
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

func _refresh_director_card(standings: Array[Dictionary], racing: bool, formation: bool) -> void:
	director_card.clear()
	for i in range(standings.size()):
		var entry := standings[i]
		if entry.car != followed_car:
			continue
		var roster: Dictionary = entry.car.get_meta("roster_entry", {})
		var number := "#%s   " % roster.number if roster.has("number") else ""
		var shot: Dictionary = director.shot
		var status := "P%d" % (i + 1)
		if entry.get("retired", false):
			status = "OUT"
		var view: String = ["T-CAM", "NOSE CAM", "REAR CAM"][camera.onboard_index] if camera.onboard_mode else "TRACKSIDE"
		var metric := _director_metric(standings, i, racing, formation)
		director_card = {"story": str(shot.get("title", "")).to_upper(), "driver": number + str(entry.name),
			"status": status, "view": view, "label": metric[0], "value": metric[1]}
		return

func _director_metric(standings: Array[Dictionary], index: int, racing: bool, formation: bool) -> Array:
	var entry := standings[index]
	var shot: Dictionary = director.shot
	if director.shot_age < 4.0 and not str(shot.get("detail", "")).is_empty():
		return ["", shot.detail]
	if entry.get("retired", false):
		return ["RETIRED", entry.get("retirement_reason", "")]
	if timing.session.session_type == timing.session.SessionType.QUALIFYING:
		var status: String = entry.get("qualifying_status", "")
		var last: float = entry.last
		return [status.to_upper(), timing.format_lap(last) if last > 0.0 else ""]
	var metrics: Array[Array] = []
	if racing:
		var grid: int = int(entry.order) + 1
		var change := grid - index - 1
		var movement := "   /   %+d places" % change if change != 0 and not formation else ""
		metrics.append(["STARTED", "P%d%s" % [grid, movement]])
		if formation:
			return metrics[0]
		if index > 0:
			var interval: String = timing.interval_to_ahead(entry, standings[index - 1])
			if not interval.is_empty():
				metrics.append(["GAP TO CAR AHEAD", interval])
		var pit_window := _pit_window(entry)
		if not pit_window.is_empty():
			metrics.append(pit_window)
		if entry.has("last_pit_lap"):
			metrics.append(["LAST STOP", "Lap %d" % (int(entry.last_pit_lap) + 1)])
	if entry.best > 0.0:
		metrics.append(["BEST LAP", timing.format_lap(entry.best)])
	if entry.last > 0.0:
		metrics.append(["LAST LAP", timing.format_lap(entry.last)])
	metrics.append(["SPEED", "%.0f mph" % (absf(entry.car.speed_mps) / .44704)])
	return metrics[(director.shot_id + floori(director.shot_age / 4.0)) % metrics.size()]

func _pit_window(entry: Dictionary) -> Array:
	var car: Node3D = entry.car
	var driver := car.get_node_or_null("Driver")
	if driver == null or not entry.armed or timing.session.status != timing.session.Status.RUNNING:
		return []
	var control: Node = timing.session.race_control
	if car.player_state.is_in_pit_lane or control.committed.has(car):
		return ["PIT STATUS", "In the pit lane" if car.player_state.is_in_pit_lane else "Coming in"]
	if control.active() or not str(car.player_state.incident_name).is_empty():
		return []
	var laps: float = driver.race_plan.estimated_laps_to_stop(driver, control.projected_laps_to_flag(car))
	if is_nan(laps):
		return []
	if is_inf(laps):
		return ["FUEL OUTLOOK", "Fuel to the finish"]
	var estimate := ceili(laps)
	return ["EST. NEXT STOP", "This lap" if estimate == 0 else "In ~%d lap%s" % [estimate, "" if estimate == 1 else "s"]]

func _draw() -> void:
	if show_broadcast:
		_draw_broadcast()
	if show_live_lap and not live_lap.is_empty():
		_draw_live_lap()
	if director_graphics and not director_card.is_empty():
		_draw_director_card()
	elif show_broadcast and spectator_view:
		var origin := size - Vector2(192, 46)
		_plate(origin, Vector2(174, 28), 6, Color("10141c"))
		_text(origin + Vector2(12, 19), "INS   RACE DIRECTOR", 151, 12, MUTED)

func _draw_director_card() -> void:
	var origin := size - Vector2(DIRECTOR_CARD_WIDTH + 18, 114)
	var width := DIRECTOR_CARD_WIDTH
	_plate(origin, Vector2(width, 31), 7, Color("10141c"))
	draw_rect(Rect2(origin + Vector2(0, 30), Vector2(width - 7, 2)), ACCENT)
	_text(origin + Vector2(13, 20), director_card.story, 222, 13, WHITE)
	_text(origin + Vector2(238, 20), director_card.view, 129, 12, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_plate(origin + Vector2(0, 34), Vector2(width, 62), 7, Color(0.061, 0.075, 0.103, 0.95))
	_plate(origin + Vector2(9, 41), Vector2(43, 22), 5, FOLLOWED)
	_text(origin + Vector2(10, 57), director_card.status, 39, 13, INK, HORIZONTAL_ALIGNMENT_CENTER)
	_text(origin + Vector2(63, 58), director_card.driver, 301, 19, WHITE)
	var label: String = director_card.label
	var value_x := 13.0 if label.is_empty() else 161.0
	_text(origin + Vector2(13, 82), label, 145, 11, MUTED)
	_text(origin + Vector2(value_x, 82), director_card.value, width - value_x - 17, 15, FOLLOWED)

func _draw_broadcast() -> void:
	var counter := Vector2((size.x - COUNTER_WIDTH) * 0.5, 0)
	_plate(counter, Vector2(COUNTER_WIDTH, 41), 8, Color("10141c"))
	var caution := not caution_heading.is_empty()
	draw_rect(Rect2(counter + Vector2(0, 40), Vector2(COUNTER_WIDTH - 8, 2)), FOLLOWED if caution else ACCENT)
	_text(counter + Vector2(13, 25), counter_label, 122, 12, counter_color)
	draw_line(counter + Vector2(136, 9), counter + Vector2(136, 32), Color("424a57"))
	_text(counter + Vector2(145, 26), counter_value, 126, 15, WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	if caution:
		var width := minf(406.0, size.x - 2.0 * (TOWER_ORIGIN.x + TOWER_WIDTH + 8.0))
		width = maxf(COUNTER_WIDTH, width)
		var origin := Vector2((size.x - width) * 0.5, 45)
		_plate(origin, Vector2(width, 53), 8, Color(0.061, 0.075, 0.103, 0.95))
		_text(origin + Vector2(12, 21), caution_heading, width - 24, 15, FOLLOWED, HORIZONTAL_ALIGNMENT_CENTER)
		_text(origin + Vector2(12, 42), caution_status, width - 24, 14, WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		if not caution_stops.is_empty():
			_draw_caution_stops(origin + Vector2(0, 57), width)

	_plate(TOWER_ORIGIN, Vector2(TOWER_WIDTH, 26), 7, Color("10141c"))
	draw_rect(Rect2(TOWER_ORIGIN + Vector2(0, 25), Vector2(TOWER_WIDTH - 7, 2)), ACCENT)
	_text(TOWER_ORIGIN + Vector2(15, 18), "TIMING", 140, 13, WHITE)
	_text(TOWER_ORIGIN + Vector2(205, 18), "GAP TO LEADER", 99, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

	for i in range(rows.size()):
		var origin := TOWER_ORIGIN + Vector2(0, 30 + i * ROW_HEIGHT)
		if i >= TOP_ROWS:
			origin.y += 5
		_draw_row(origin, rows[i])

func _draw_caution_stops(origin: Vector2, width: float) -> void:
	var first := caution_stop_page * CAUTION_STOP_ROWS
	var last := mini(first + CAUTION_STOP_ROWS, caution_stops.size())
	_plate(origin, Vector2(width, 31 + (last - first) * 22), 8, Color(0.061, 0.075, 0.103, 0.95))
	_text(origin + Vector2(13, 19), "EMERGENCY STOPS", width - 111, 12, FOLLOWED)
	if caution_stops.size() > CAUTION_STOP_ROWS:
		_text(origin + Vector2(width - 91, 19), "%d–%d / %d" % [first + 1, last, caution_stops.size()], 77, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(origin + Vector2(13, 25), origin + Vector2(width - 14, 25), Color("424a57"))
	for i in range(first, last):
		var y := 44 + (i - first) * 22
		var row := caution_stops[i]
		_text(origin + Vector2(13, y), row.name, width - 146, 14, WHITE)
		_text(origin + Vector2(width - 124, y), row.service, 110, 13, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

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
