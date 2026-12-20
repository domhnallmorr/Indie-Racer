extends "res://game/ui/broadcast_panel.gd"
## Driving HUD. Keep the two primary rows fixed as race-control messages come and go.
const WIDTH := 248
const BODY := Color("10141ce6")
const AMBER := Color("ffce72")
const GREEN := Color("90d5ac")

var display: Dictionary = {}
@onready var notes: Label = $Label

func _ready() -> void:
	super()
	notes.add_theme_font_override("font", font)
	notes.resized.connect(queue_redraw)

func refresh(main: Node, place: int) -> void:
	var session = main.session
	var state = main.player_state
	var entry: Dictionary = main.lap_timing.entries[0]
	var data := {
		"title": session.display_name().to_upper(), "flag": "", "colour": MUTED,
		"place": place, "count": main.lap_timing.entries.size(),
		"lap": str(entry.laps + 1) if entry.armed else "OUT", "total": 0,
	}
	var messages := PackedStringArray()
	if session.session_type == session.SessionType.RACE:
		_race(main, entry, data, messages)
	elif main.qualifying_control != null:
		var qualifying = main.qualifying_control
		if qualifying.active_entry.is_empty():
			data.flag = "COMPLETE"
		else:
			data.flag = "RUN %d / %d" % [qualifying.next_index, qualifying.queue.size()]
			data.driver = _driver_plate(qualifying.active_entry, qualifying.active_entry.car == main.player)
			data.attempt = qualifying.active_entry.qualifying_status
			if qualifying.active_entry.car != main.player:
				messages.append("Your turn %d / %d  •  %s" % [entry.order + 1, data.count, entry.qualifying_status])
				messages.append("F7   Fast forward  •  %s" % ("8×" if qualifying.fast_forward else "1×"))
	else:
		data.flag = "COMPLETE" if session.status == session.Status.FINISHED else session.clock_text() + " LEFT"
	var waiting_for_run: bool = main.qualifying_control != null and not main.qualifying_control.is_active(main.player)
	if not waiting_for_run and (state.is_in_pit_lane or state.is_in_pit_speed_zone):
		data.limiter = "LIMITER ON" if state.is_in_pit_speed_zone else "LIMITER OFF"
		data.limit = "%.0f MPH" % (main.track_data.speed_limit_kph / 1.609344)
	if not state.incident_name.is_empty():
		var advice := "PUNCTURE — SLOW DOWN, PIT FOR TYRES"
		if main.player.get_meta("retired", false):
			advice = "OUT — " + state.incident_name.to_upper()
		elif state.terminal_failure:
			advice = state.incident_name.to_upper() + " — RETURN TO PITS TO RETIRE"
		messages.insert(0, advice)
		data.warning = true
	var cockpit: bool = main.player.get_node("Cockpit").active
	if cockpit and session.session_type == session.SessionType.RACE and session.status == session.Status.RUNNING:
		var leaders: Array = main.get_node("HUD/BlackBox").leaders
		if not leaders.is_empty():
			data.leaders = leaders
	if state.can_access_pit_setup():
		messages.append("ENTER   Pit monitor" if cockpit else "5   Cockpit pit monitor")
	if not cockpit and not waiting_for_run:
		messages.append("%.0f MPH  •  GEAR %s  •  %.0f RPM" % [absf(state.speed_mps) / 0.44704, main.player.gear_text, main.player.engine_rpm])
	var camera = main.get_node("InspectionCamera")
	var followed: int = camera.followed_ai
	if not camera.tv_mode and followed >= 0 and followed < main.ai_cars.size():
		var car = main.ai_cars[followed]
		var driver = car.get_node("Driver")
		var status: String = ["IN BOX","PIT EXIT","RACING","FORMATION","PIT IN"][driver.mode]
		if driver.race_plan.returning:
			status = "RETURNING — " + driver.race_plan.failure_name().to_upper()
		elif driver.race_plan.retired:
			status = "OUT — " + driver.race_plan.failure_name().to_upper()
		messages.append("FOLLOWING  %s  •  %s" % [car.get_meta("driver_name", str(car.name)), status])
	var text := "\n".join(messages)
	if data == display and text == notes.text:
		return
	display = data
	notes.text = text
	notes.modulate = SLOWER if data.has("warning") else MUTED
	notes.visible = not text.is_empty()
	var rows := int(data.has("pits")) + int(data.has("ahead")) + int(data.has("limiter"))
	notes.position.y = 76 + 30 * rows
	size.y = notes.position.y + notes.get_minimum_size().y + 5 if notes.visible else 68 + 30 * rows
	if data.has("leaders"):
		size.y += 27 + 24 * data.leaders.size()
	queue_redraw()

func _race(main: Node, entry: Dictionary, data: Dictionary, messages: PackedStringArray) -> void:
	var session = main.session
	var control = main.race_control
	data.total = session.race_laps
	data.lap = str(entry.laps if entry.has("checkered_time") else mini(entry.laps + 1, data.total))
	if session.is_pre_race() or session.status == session.Status.FORMATION:
		data.place = main.player_grid_slot + 1
		data.lap = "—"
		data.flag = "PRE-RACE SETUP" if session.is_pre_race() else "FORMATION"
		if not session.is_pre_race():
			if main.pace_car != null and main.pace_car.phase != main.pace_car.Phase.LEADING:
				messages.append(main.rolling_start.instruction() if main.rolling_start != null else "PACE CAR IN — HOLD FORMATION UNTIL GREEN")
			else:
				messages.append("HOLD %.0f MPH" % (main.track_data.pace_speed_kph / 1.609344))
	elif session.status == session.Status.FINISHED or session.is_cooldown():
		data.flag = "RACE COMPLETE" if session.status == session.Status.FINISHED else "CHECKERED FLAG"
		data.colour = WHITE
	elif control.active():
		data.colour = AMBER
		data.flag = "CAUTION"
		match control.phase:
			control.Phase.ONE_TO_GREEN: data.flag = "ONE TO GREEN"
			control.Phase.RESTART: data.flag = "PACE CAR IN"
			control.Phase.WAVE_AROUND: data.flag = "WAVE-AROUND"
		var seconds := maxi(0, int(main.lap_timing.clock - control.caution_started))
		data.elapsed = "%d:%02d" % [seconds / 60, seconds % 60]
		data.pits = "PITS OPEN" if control.pits_open() else "PITS CLOSED"
		var guidance: Dictionary = control.player_guidance()
		if guidance.has("speed_mps") and is_finite(guidance.speed_mps) and not main.player_state.is_in_pit_speed_zone:
			data.pace = "%.0f MPH" % (guidance.speed_mps / 0.44704)
		if guidance.has("ahead"):
			data.action = guidance.action
			data.ahead = _driver_plate(control.timing_entries[guidance.ahead], false)
		else:
			messages.append(guidance.action)
		messages.append(control.caution_status())
	else:
		data.flag = "GREEN FLAG"
		data.colour = GREEN

func _draw() -> void:
	if not display.is_empty():
		_draw_header()
		_draw_metrics()
		var y := 71
		if display.has("pits"):
			_plate(Vector2(0, y), Vector2(WIDTH, 27), 7, Color("332a20eb"))
			_text(Vector2(15, y + 18), display.pits, 105, 13, AMBER)
			if display.has("pace"):
				_text(Vector2(125, y + 18), "PACE", 40, 12, MUTED)
				_text(Vector2(166, y + 18), display.pace, 66, 13, WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
			y += 30
		if display.has("ahead"):
			_plate(Vector2(0, y), Vector2(WIDTH, 27), 7, BODY)
			var x := 82 if display.action == "FOLLOW" else 109
			_text(Vector2(15, y + 18), display.action, x - 19, 12, MUTED)
			_draw_driver(display.ahead, x, y, 235)
			y += 30
		if display.has("limiter"):
			_plate(Vector2(0, y), Vector2(WIDTH, 27), 7, BODY)
			_text(Vector2(15, y + 18), "PIT LANE", 62, 12, WHITE)
			_text(Vector2(81, y + 18), display.limiter, 84, 12, AMBER)
			_text(Vector2(166, y + 18), display.limit, 66, 13, WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
		if display.has("leaders"):
			_draw_leaders(int(size.y) - 24 - 24 * display.leaders.size())
	# Also backs startup errors before a session has loaded.
	if notes.visible:
		_plate(Vector2(0, notes.position.y - 5), Vector2(WIDTH, notes.get_minimum_size().y + 10), 7, BODY)

func _draw_leaders(y: int) -> void:
	_plate(Vector2(0, y), Vector2(WIDTH, 24 + 24 * display.leaders.size()), 7, BODY)
	_text(Vector2(14, y + 16), "TOP 3", 90, 12, MUTED)
	_text(Vector2(114, y + 16), "YOU", 34, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(151, y + 16), "CAR GAP (s)", 84, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 22
	for i in display.leaders.size():
		var row: Dictionary = display.leaders[i]
		var colour := FOLLOWED if row.gap == "YOU" else WHITE
		_text(Vector2(12, y + 16), str(i + 1), 12, 13, colour)
		_plate(Vector2(26, y + 2), Vector2(27, 19), 4, row.team)
		_text(Vector2(27, y + 16), row.number, 21, 12, row.ink, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(56, y + 16), row.driver.to_upper(), 62, 13, colour)
		var lap_colour := MUTED if row.laps == "0L" else (SLOWER if row.laps.begins_with("-") else FASTER)
		_text(Vector2(119, y + 16), row.laps, 29, 12, lap_colour, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(150, y + 16), row.gap, 85, 13, colour, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 24

func _draw_header() -> void:
	_plate(Vector2.ZERO, Vector2(WIDTH, 26), 7, Color("10141ced"))
	draw_rect(Rect2(0, 25, WIDTH - 7, 2), AMBER if display.has("pits") else ACCENT)
	_text(Vector2(15, 18), display.title, 115, 13, WHITE)
	if display.has("elapsed"):
		_text(Vector2(59, 18), display.elapsed, 43, 12, MUTED)
	var flag: Color = display.colour
	_text(Vector2(105, 18), display.flag, 127, 12, flag, HORIZONTAL_ALIGNMENT_RIGHT)
	if flag == MUTED:
		return
	var x := 210 - font.get_string_size(display.flag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_line(Vector2(x, 7), Vector2(x - 2, 20), flag, 1.5, true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x, 7), Vector2(x + 4, 6), Vector2(x + 9, 8), Vector2(x + 12, 7),
		Vector2(x + 11, 14), Vector2(x + 8, 15), Vector2(x + 3, 13), Vector2(x - 1, 14),
	]), flag)

func _draw_metrics() -> void:
	_plate(Vector2(0, 30), Vector2(WIDTH, 38), 7, BODY)
	if display.has("driver"):
		_draw_driver(display.driver, 10, 35, 136)
		_text(Vector2(141, 54), display.attempt.to_upper(), 91, 13, FOLLOWED, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	var place := "P%d" % display.place
	_text(Vector2(15, 56), place, 49, 22, FOLLOWED)
	var after_pos := 20 + font.get_string_size(place, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	_text(Vector2(after_pos, 55), "/ %d" % display.count, 38, 14, MUTED)
	draw_line(Vector2(107, 38), Vector2(107, 60), Color("525d6d"))
	_text(Vector2(123, 55), "LAP", 30, 13, MUTED)
	_text(Vector2(156, 56), display.lap, 35 if display.total else 74, 22, WHITE)
	if display.total:
		_text(Vector2(189, 55), "/ %d" % display.total, 43, 14, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_driver(plate: Dictionary, x: int, y: int, right: int) -> void:
	_plate(Vector2(x, y + 2), Vector2(39, 23), 6, plate.team)
	_text(Vector2(x + 1, y + 18), plate.number, 33, 14, plate.ink, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(x + 43, y + 18), plate.driver.to_upper(), right - x - 43, 14, WHITE)
