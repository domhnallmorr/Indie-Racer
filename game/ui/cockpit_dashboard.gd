extends Control
## Period LCD: driving instruments, lap timing and car condition.
const SIZE := Vector2(960,440)
const INK := Color("192119")
const LIGHT := Color("a6b492")
const RULE := Color("495742")
const FAINT := Color("7a886f")
const OCHRE := Color("7a4822")
const TACH_STEPS := 56
const RPM_PER_STEP := 250
const SMALL_DIGIT_PITCH := 0.705
const GLASS = preload("res://game/ui/cockpit_lcd_glass.tres")
const WING_STATUS := ["OK", "LIGHT", "SEVERE", "LOST"]
const WING_STATUS_COLORS := [INK, Color("f5d54a"), Color("f69c47"), Color("bfc3c7")]
const SEGMENTS := {
	"0": [0,1,2,3,4,5], "1": [1,2], "2": [0,1,6,4,3],
	"3": [0,1,6,2,3], "4": [5,6,1,2], "5": [0,5,6,2,3],
	"6": [0,5,6,4,2,3], "7": [0,1,2], "8": [0,1,2,3,4,5,6],
	"9": [0,1,2,3,5,6], "-": [6]
}
var font := FontVariation.new()
var player: Node
var refresh_time := 0.0
var fuel_flash_time := 0.0
var readouts: Dictionary = {}

func _ready() -> void:
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.63
	custom_minimum_size = SIZE
	refresh()

func refresh() -> void:
	readouts = sample_readouts()
	if not readouts.critical_fuel:
		fuel_flash_time = 0.0
	queue_redraw()
	var display := get_viewport() as SubViewport
	if display != null:
		display.render_target_update_mode = SubViewport.UPDATE_ONCE

func _process(delta: float) -> void:
	if readouts.critical_fuel:
		fuel_flash_time = fmod(fuel_flash_time + delta, 1.0)
	refresh_time += delta
	if refresh_time >= .05:
		refresh_time = fmod(refresh_time,.05)
		refresh()

func sample_readouts() -> Dictionary:
	var data := {"speed":0,"gear":"N","rpm":0.0,"redline":13800.0,"fuel":0.0,
		"low_fuel":false,"critical_fuel":false,
		"lap":"OUT","race_laps":0,"current":"--:--.---","last":"--:--.---","best":"--:--.---",
		"session":"PRACTICE","servicing":false,"service_remaining":0.0,"pit_service_call":"","limiter":false,"engine":true,
		"bars_active":false,"front_bar":1.0,"rear_bar":1.0,"front_wing_damage":0}
	if not is_instance_valid(player):
		return data
	data.speed = clampi(int(round(absf(player.speed_mps)/0.44704)),0,999)
	data.gear = player.gear_text
	data.rpm = player.engine_rpm
	data.front_wing_damage = player.front_wing_damage
	if player.physics_ready:
		data.redline = player.sim.p.redline_rpm
		data.bars_active = player.sim.suspension.enabled and player.sim.suspension.wheel_travel_enabled and player.sim.suspension.rate_model.independent_bars
		data.front_bar = player.sim.suspension.rate_model.bar_scales[0]
		data.rear_bar = player.sim.suspension.rate_model.bar_scales[1]
	var state = player.player_state
	if state != null:
		data.fuel = state.fuel_gal
		var laps_left: float = state.green_laps_remaining()
		data.low_fuel = laps_left >= 0.0 and laps_left < state.LOW_FUEL_LAPS
		data.critical_fuel = laps_left >= 0.0 and laps_left < 1.0
		data.servicing = state.pit_stall_state == state.StallState.SERVICING
		data.service_remaining = state.service_remaining
		data.pit_service_call = state.pit_service_call
		data.limiter = state.is_in_pit_speed_zone
		data.engine = state.engine_running
		if state.session != null:
			data.session = state.session.display_name().to_upper()
	var timing = player.get_parent().get_node_or_null("LapTiming")
	if timing != null:
		for entry in timing.entries:
			if entry.car != player:
				continue
			data.lap = str(int(entry.laps)+1) if entry.armed else "OUT"
			data.current = timing.format_lap(maxf(0.0,timing.clock-entry.started)) if entry.armed else "--:--.---"
			data.last = timing.format_lap(entry.last)
			data.best = timing.format_lap(entry.best)
			if state != null and state.session != null and state.session.session_type == state.session.SessionType.RACE:
				data.race_laps = state.session.race_laps
				if state.session.status == state.session.Status.FORMATION:
					data.lap = "--"
					data.current = "--:--.---"
				elif entry.armed:
					data.lap = str(mini(int(entry.laps)+1,state.session.race_laps))
					if entry.has("checkered_time"):
						data.lap = str(entry.laps)
					if state.session.status == state.session.Status.FINISHED or state.cooling_down:
						data.current = timing.format_lap(entry.last)
			break
	return data

func _caption(value: String, at: Vector2, pixels: int, colour := INK, centred := false) -> void:
	if centred:
		at.x -= font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * 0.5
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, colour)

func _segment(a: Vector2, b: Vector2, thickness: float, color: Color) -> void:
	var direction := (b-a).normalized()
	var normal := Vector2(-direction.y,direction.x)*thickness*.5
	var inset := direction*thickness*.5
	draw_colored_polygon(PackedVector2Array([a,a+inset+normal,b-inset+normal,b,b-inset-normal,a+inset-normal]),color)

func digits(value: String, position: Vector2, height: float, color := INK) -> void:
	var large := height > 80
	var width := height*(.555 if large else .505)
	var thickness := maxf(height*.104,4.0)
	var x := position.x
	for character in value:
		if character == ".":
			draw_rect(Rect2(x,position.y+height-thickness,thickness,thickness),color)
			x += height*.225
			continue
		if character == ":":
			for y in [.30,.70]:
				draw_rect(Rect2(x,position.y+height*y,thickness,thickness),color)
			x += height*.254
			continue
		var origin := Vector2(x,position.y)
		var gap := thickness*.125
		var points := [Vector2(gap,0),Vector2(width-gap,0),Vector2(width,gap),
			Vector2(width,height*.5-gap),Vector2(width,height*.5+gap),Vector2(width,height-gap),
			Vector2(width-gap,height),Vector2(gap,height),Vector2(0,height-gap),
			Vector2(0,height*.5+gap),Vector2(0,height*.5-gap),Vector2(0,gap),
			Vector2(gap,height*.5),Vector2(width-gap,height*.5)]
		for i in SEGMENTS[character]:
			_segment(origin+points[i*2],origin+points[i*2+1],thickness,color)
		x += height * (0.735 if large else SMALL_DIGIT_PITCH)

func _draw_tach() -> void:
	_caption("RPM × 1000", Vector2(37, 44), 21)
	var step_width := 888.0 / TACH_STEPS
	var warning_rpm: float = readouts.redline - 800
	for i in TACH_STEPS:
		var x := 36.0 + step_width * i
		var rpm := (i + 1) * RPM_PER_STEP
		var top := Vector2(x + 5, 54 if rpm > 12000 else 61)
		var bottom := Vector2(x, 104)
		var span := Vector2(step_width - (4.0 if i % 4 == 3 else 2.5), 0)
		var lit: bool = readouts.rpm >= rpm
		var colour := INK if lit else FAINT
		if rpm >= warning_rpm:
			colour = OCHRE if lit else Color("908269")
		draw_colored_polygon(PackedVector2Array([top, top + span, bottom + span, bottom]), colour)
	for rev in [4, 6, 8, 10, 11, 12, 13, 14]:
		var x: float = 36 + rev * 1000.0 / RPM_PER_STEP * step_width
		var colour := OCHRE if rev * 1000 >= warning_rpm else INK
		_caption(str(rev), Vector2(x - 5 if rev == 14 else x, 42), 22 if rev < 10 else 25, colour, true)
		draw_line(Vector2(x, 47), Vector2(x, 54), INK, 2.0)

func _draw_instruments() -> void:
	_caption("MPH", Vector2(250, 164), 26)
	digits("%03d" % readouts.speed, Vector2(53, 201), 125)
	draw_rect(Rect2(343, 135, 138, 207), INK)
	_caption("GEAR", Vector2(412, 169), 25, LIGHT, true)
	if readouts.gear.is_valid_int():
		digits(readouts.gear, Vector2(377, 200), 121, LIGHT)
	else:
		_caption(readouts.gear, Vector2(412, 308), 132, LIGHT, true)

func _draw_timing() -> void:
	_caption("LAP", Vector2(505, 173), 24)
	var lap: String = readouts.lap
	if lap.is_valid_int():
		# Keep the slash fixed even at the 1,000-lap race limit.
		var lap_height := 31.0 if readouts.race_laps >= 1000 or lap.length() > 3 else 39.0
		var lap_y := 140 + (39 - lap_height) * 0.5
		digits(lap, Vector2(657 - SMALL_DIGIT_PITCH * lap_height * lap.length(), lap_y), lap_height)
		if readouts.race_laps > 0:
			draw_line(Vector2(673, 182), Vector2(687, 137), RULE, 4)
			digits(str(readouts.race_laps), Vector2(712, lap_y), lap_height)
	else:
		_caption(lap, Vector2(602, 175), 37)
	draw_line(Vector2(505, 194), Vector2(797, 194), RULE, 2)
	var times := [readouts.current, readouts.last, readouts.best]
	for row in times.size():
		var y := 210 + 48 * row
		_caption(["TIME", "LAST", "BEST"][row], Vector2(505, y + 27), 22)
		var value: String = times[row]
		var height := 37.0 * minf(1.0, 9.0 / value.length())
		digits(value, Vector2(594, y + (37 - height) * 0.5), height)

static func bar_fill_width(scale: float) -> float:
	return clampf((scale-.5)*160.0,0.0,160.0)

func _anti_roll_bar(label: String, scale: float, y: float) -> void:
	_caption(label, Vector2(350, y + 15), 18)
	var lit := roundi(bar_fill_width(scale) / 8.0)
	for i in 20:
		draw_rect(Rect2(418 + 8 * i, y, 6, 15), INK if i < lit else FAINT)
	draw_line(Vector2(497, y - 3), Vector2(497, y + 18), INK, 2)
	_caption("%3d%%" % roundi(scale * 100), Vector2(590, y + 15), 19)

func _draw_car_overview(wing_damage: int) -> void:
	draw_set_transform(Vector2(875,145))
	# Each wheel and its suspension have their own shape at both axles.
	for axle_y in [38,110]:
		for side in [-1,1]:
			draw_colored_polygon(PackedVector2Array([
				Vector2(9*side,axle_y-9),Vector2(31*side,axle_y-3),
				Vector2(31*side,axle_y+3),Vector2(9*side,axle_y+9),
			]),Color("62715e"))
			var tyre_x := -44 if side < 0 else 29
			draw_rect(Rect2(tyre_x,axle_y-14,15,28),INK)
	# Narrow nose, sidepods and tapered engine cover.
	draw_colored_polygon(PackedVector2Array([
		Vector2(-5,12),Vector2(5,12),Vector2(9,50),Vector2(22,61),
		Vector2(22,85),Vector2(12,102),Vector2(10,128),Vector2(-10,128),
		Vector2(-12,102),Vector2(-22,85),Vector2(-22,61),Vector2(-9,50),
	]),INK)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-6,59),Vector2(6,59),Vector2(8,72),Vector2(4,83),
		Vector2(-4,83),Vector2(-8,72),
	]),FAINT)
	# The rear wing is distinct from the chassis so it can show its own condition.
	draw_rect(Rect2(-30,125,60,14),INK)
	draw_line(Vector2(-25,131),Vector2(25,131),FAINT,2)
	draw_rect(Rect2(-41,0,82,18),INK)
	draw_rect(Rect2(-38,3,76,12),WING_STATUS_COLORS[wing_damage])
	_caption("WING", Vector2(0, 164), 18, INK, true)
	_caption(WING_STATUS[wing_damage], Vector2(0, 190), 20, INK, true)
	draw_set_transform(Vector2.ZERO)

func fuel_inverted() -> bool:
	return readouts.low_fuel and (not readouts.critical_fuel or fuel_flash_time < 0.5)

func _draw_fuel() -> void:
	var gallons := "%04.1f" % readouts.fuel
	if not readouts.low_fuel:
		_caption("FUEL", Vector2(39, 404), 23)
		digits(gallons, Vector2(130, 373), 44)
		_caption("GAL", Vector2(256, 409), 21)
		return
	# Flip contrast without blanking the quantity during the critical warning.
	var inverted := fuel_inverted()
	var ink := LIGHT if inverted else INK
	draw_rect(Rect2(36, 367, 276, 58), INK if inverted else LIGHT)
	_caption("LOW", Vector2(78, 392), 24, ink, true)
	_caption("FUEL", Vector2(78, 417), 23, ink, true)
	digits(gallons, Vector2(130, 374), 44, ink)
	_caption("GAL", Vector2(275, 405), 21, ink, true)

func _draw_footer() -> void:
	_draw_fuel()
	draw_line(Vector2(323, 370), Vector2(323, 423), RULE, 2)
	if readouts.servicing:
		# During a stop the crew message takes the space normally used by the bars.
		var call: String = readouts.pit_service_call
		_caption("PIT SERVICE" if call.is_empty() else call, Vector2(348, 405), 25)
		draw_rect(Rect2(799, 372, 123, 47), INK)
		_caption("%.1f s" % readouts.service_remaining, Vector2(860, 406), 26, LIGHT, true)
		return
	if readouts.bars_active:
		_anti_roll_bar("F ARB", readouts.front_bar, 374)
		_anti_roll_bar("R ARB", readouts.rear_bar, 401)
		draw_line(Vector2(665, 370), Vector2(665, 423), RULE, 2)
	else:
		_caption(readouts.session, Vector2(350, 405), 23)
	if not readouts.engine or readouts.limiter:
		draw_rect(Rect2(684, 372, 238, 47), INK)
		_caption("ENGINE OFF" if not readouts.engine else "PIT LIMIT", Vector2(803, 406), 28, LIGHT, true)
		return
	if readouts.bars_active:
		var mode: String = readouts.session
		if mode == "PRIVATE TESTING":
			_caption("PRIVATE", Vector2(732, 392), 18, INK, true)
			_caption("TESTING", Vector2(732, 414), 18, INK, true)
		else:
			_caption(mode, Vector2(732, 405), 18 if mode == "QUALIFYING" else 23, INK, true)
	draw_rect(Rect2(799, 376, 121, 40), INK)
	_caption("RUN", Vector2(859, 405), 24, LIGHT, true)

func _draw() -> void:
	if readouts.is_empty():
		return
	draw_texture_rect(GLASS, Rect2(Vector2.ZERO, SIZE), false, Color(.965, .979, .958))
	_draw_tach()
	draw_line(Vector2(36, 119), Vector2(925, 119), RULE, 2)
	_draw_instruments()
	_draw_timing()
	draw_line(Vector2(815, 135), Vector2(815, 342), RULE, 2)
	_draw_car_overview(readouts.front_wing_damage)
	draw_line(Vector2(36, 357), Vector2(925, 357), RULE, 2)
	_draw_footer()
