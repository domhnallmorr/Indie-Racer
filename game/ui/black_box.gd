extends "res://game/ui/broadcast_panel.gd"
## Compact driving screens. Mouse controls never take keyboard focus.
enum Page { LAPS, STANDINGS, RELATIVE, FUEL, TYRES, LOADS }
const PAGE_NAMES := ["LAP TIMING", "STANDINGS", "RELATIVE", "FUEL", "TYRES", "TYRE LOADS"]
const TAB_NAMES := ["Lap", "Pos", "Rel", "Fuel", "Tyres", "Load"]
const CORNERS := ["FL", "FR", "RL", "RR"]
const PANEL_WIDTH := 320
const BODY := Color("10141ce6")
const LIGHT := Color("dce3eb")
const GOOD := Color("89bfa8")
const COOL := Color("94bbdc")
const WARNING := Color("ff787c")
const RULE := Color("424a57")

var practice: Node
var active_page: int = Page.LAPS
var relative = preload("res://game/race/track_relative.gd").new()
var relative_rows: Array[Dictionary] = []
var leaders: Array[Dictionary] = []
var status: Label
var footer: Label
var pages: Array[Control] = []
var tabs: Array[Button] = []
var lap_values: Dictionary = {}
var fuel_values: Dictionary = {}
var mix_controls: HBoxContainer
var mix_label: Label
var race_service_controls: HBoxContainer
var race_tyres_button: Button
var tyre_value: Label
var tyre_temperature: Label
var temperature_grip: Label
var tyre_bar: ProgressBar
var tyre_rows: Array[Array] = []
var tyre_fill: StyleBoxFlat
var standing_rows: Array[Array] = []
var refresh_time := 0.0
var load_rows: Array[Array] = []
var roll_balance: Label
var standings_first := -1
var displayed_first := 0
var standings_count := 0
var scroll_up: Button
var scroll_down: Button
var follow_player: Button

var navigation: HBoxContainer
var standings_navigation: HBoxContainer
var standing_numbers: Array[Label] = []
var standing_colours: Array[Color] = []
var player_position := -1

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -PANEL_WIDTH - 18
	offset_right = -18
	offset_bottom = -36 # Leave the frame counter clear.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for unused in PAGE_NAMES:
		var page := Control.new()
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pages.append(page)
	status = _label(self, "", Rect2(147, 0, 157, 26), 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	footer = _label(self, "", Rect2(8, 0, 304, 26), 11, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_build_laps()
	_build_standings()
	_build_fuel()
	_build_tyres()
	_build_loads()
	navigation = _button_row(self, -28)
	for i in PAGE_NAMES.size():
		var tab := _button(navigation, "F%d %s" % [i + 1, TAB_NAMES[i]], select_page.bind(i))
		tab.add_theme_font_size_override("font_size", 10)
		tab.toggle_mode = true
		tabs.append(tab)
	navigation.hide()
	standings_navigation.hide()
	select_page(Page.LAPS)

func _label(parent: Control, value: String, bounds: Rect2, pixels: int, colour := LIGHT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = value
	label.uppercase = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", colour)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	parent.add_child(label)
	label.position = bounds.position
	label.size = bounds.size
	return label

func _button_row(parent: Control, y: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.position = Vector2(0, y)
	row.size = Vector2(PANEL_WIDTH, 26)
	parent.add_child(row)
	return row

func _button(row: HBoxContainer, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text = caption.to_upper()
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_color", LIGHT)
	button.add_theme_color_override("font_pressed_color", FOLLOWED)
	button.add_theme_color_override("font_disabled_color", Color("8c98a9"))
	for key in ["normal", "disabled", "hover", "pressed", "hover_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("344459") if key.begins_with("hover") else Color("19222ff5")
		style.skew.x = 0.24
		button.add_theme_stylebox_override(key, style)
	button.pressed.connect(action)
	row.add_child(button)
	return button

func _build_laps() -> void:
	var qualifying: bool = practice.session_mode == "qualifying"
	for i in 6:
		var key: String = ["Lap", "Current", "To go", "Last", "Position", "Best"][i]
		var caption: String = {"Last": "Lap 1", "Best": "Total"}.get(key, key) if qualifying else key
		var left := i % 2 == 0
		var y := 30 + (i / 2) * 34
		var x := 15 if left else 156
		_label(pages[Page.LAPS], caption, Rect2(x, y, 56, 32), 11, MUTED)
		lap_values[key] = _label(pages[Page.LAPS], "—", Rect2(x + 54, y, 68 if left else 94, 32),
			14 if left else 16, FOLLOWED if i == 1 else LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)

func _build_standings() -> void:
	for i in 5:
		var y := 30 + i * 27
		var row := [
			_label(pages[Page.STANDINGS], "", Rect2(4, y, 30, 25), 14, INK, HORIZONTAL_ALIGNMENT_CENTER),
			_label(pages[Page.STANDINGS], "", Rect2(90, y, 145, 25), 14),
			_label(pages[Page.STANDINGS], "", Rect2(235, y, 69, 25), 13, MUTED, HORIZONTAL_ALIGNMENT_RIGHT),
			_label(pages[Page.STANDINGS], "", Rect2(167, y, 33, 25), 12, MUTED, HORIZONTAL_ALIGNMENT_RIGHT),
			_label(pages[Page.STANDINGS], "", Rect2(201, y, 31, 25), 12, MUTED, HORIZONTAL_ALIGNMENT_RIGHT),
		]
		standing_rows.append(row)
		standing_numbers.append(_label(pages[Page.STANDINGS], "", Rect2(45, y, 31, 25), 14, WHITE, HORIZONTAL_ALIGNMENT_CENTER))
		standing_colours.append(Color.GRAY)
	standings_navigation = _button_row(pages[Page.STANDINGS], -56)
	scroll_up = _button(standings_navigation, "↑ Up", scroll_standings.bind(-1))
	follow_player = _button(standings_navigation, "Follow player", _follow_player)
	scroll_down = _button(standings_navigation, "↓ Down", scroll_standings.bind(1))

func _build_fuel() -> void:
	mix_controls = _button_row(pages[Page.FUEL], 30)
	practice.player.fuel_mix_selected.connect(_show_selected_mix)
	mix_label = _label(mix_controls, "", Rect2(), 12, FOLLOWED, HORIZONTAL_ALIGNMENT_CENTER)
	mix_label.custom_minimum_size.x = 152
	for step in [-1, 1]:
		_button(mix_controls, "[,] Richer" if step < 0 else "[.] Leaner", practice.player.adjust_live_mix.bind(step))
	var keys := ["Remaining", "Use / lap", "Est. laps left", "Pit service", "Next stop"]
	for i in keys.size():
		var y := 59 + 24 * i
		_label(pages[Page.FUEL], keys[i], Rect2(15, y, 92, 24), 11, MUTED)
		fuel_values[keys[i]] = _label(pages[Page.FUEL], "—", Rect2(108, y, 196, 24),
			16 if i == 2 else 13, FOLLOWED if i == 2 else LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	race_service_controls = _button_row(pages[Page.FUEL], 182)
	for step in [-1.0, 1.0]:
		_button(race_service_controls, "- 1 gal" if step < 0 else "+ 1 gal", practice.player_state.adjust_race_fuel.bind(step))
	race_tyres_button = _button(race_service_controls, "Tyres", _toggle_tyres)

func _toggle_tyres() -> void:
	var state = practice.player_state
	if state.pit_stall_state != state.StallState.SERVICING:
		state.race_change_tyres = not state.race_change_tyres
		refresh()

func _build_tyres() -> void:
	tyre_value = _label(pages[Page.TYRES], "", Rect2(204, 0, 100, 26), 12, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	tyre_bar = ProgressBar.new()
	tyre_bar.show_percentage = false
	tyre_bar.step = 0.01
	tyre_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color("364250")
	tyre_fill = StyleBoxFlat.new()
	tyre_bar.add_theme_stylebox_override("background", background)
	tyre_bar.add_theme_stylebox_override("fill", tyre_fill)
	tyre_bar.position = Vector2(154, 11)
	tyre_bar.size = Vector2(60, 4)
	pages[Page.TYRES].add_child(tyre_bar)
	for i in 4:
		var p := _corner_origin(i)
		tyre_rows.append([_label(pages[Page.TYRES], CORNERS[i], Rect2(p, Vector2(24, 20)), 13, MUTED),
			_label(pages[Page.TYRES], "", Rect2(p + Vector2(24, 0), Vector2(69, 20)), 17, LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)])
	tyre_temperature = _label(pages[Page.TYRES], "", Rect2(48, 135, 132, 29), 12, WHITE)
	temperature_grip = _label(pages[Page.TYRES], "", Rect2(249, 135, 55, 29), 13, LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)

func _build_loads() -> void:
	var headings := ["Tyre", "Load", "Grip used", "State"]
	var widths := [36, 67, 74, 112]
	var x := 15
	for col in 4:
		var align := HORIZONTAL_ALIGNMENT_LEFT if col == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		_label(pages[Page.LOADS], headings[col], Rect2(x, 30, widths[col], 22), 11, MUTED, align)
		for i in 4:
			if col == 0:
				load_rows.append([])
			load_rows[i].append(_label(pages[Page.LOADS], CORNERS[i] if col == 0 else "",
				Rect2(x, 53 + i * 23, widths[col], 23), 13, WHITE, align))
		x += widths[col]
	roll_balance = _label(pages[Page.LOADS], "", Rect2(12, 150, 296, 58), 12, MUTED, HORIZONTAL_ALIGNMENT_CENTER)

func _draw() -> void:
	_plate(Vector2.ZERO, Vector2(PANEL_WIDTH, 26), 7, Color("10141ced"))
	draw_rect(Rect2(0, 25, PANEL_WIDTH - 7, 2), ACCENT)
	_text(Vector2(15, 18), "F%d" % (active_page + 1), 23, 12, MUTED)
	draw_line(Vector2(40, 6), Vector2(40, 20), RULE)
	_text(Vector2(51, 18), PAGE_NAMES[active_page], 100, 13, WHITE)
	match active_page:
		Page.LAPS:
			_plate(Vector2(0, 30), Vector2(PANEL_WIDTH, 100), 7, BODY)
			draw_line(Vector2(147, 38), Vector2(147, 122), RULE)
		Page.STANDINGS:
			_draw_standings()
		Page.RELATIVE:
			_draw_relative()
		Page.FUEL:
			_plate(Vector2(0, 30), Vector2(PANEL_WIDTH, 149), 7, BODY)
		Page.TYRES:
			_draw_tyres()
		Page.LOADS:
			_plate(Vector2(0, 30), Vector2(PANEL_WIDTH, 116), 7, BODY)
			_plate(Vector2(0, 149), Vector2(PANEL_WIDTH, footer.position.y - 152), 7, BODY)
			draw_line(Vector2(15, 52), Vector2(304, 52), RULE)
	if footer.visible:
		_plate(Vector2(0, footer.position.y), Vector2(PANEL_WIDTH, 26), 7, Color("111722eb"))

func _draw_standings() -> void:
	if _show_details():
		_text(Vector2(157, 18), "LAPS", 43, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(204, 18), "PIT", 28, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(235, 18), "GAP (S)", 69, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in mini(standing_rows.size(), standings_count - displayed_first):
		var p := Vector2(0, 30 + 27 * i)
		var followed := displayed_first + i == player_position
		_draw_driver_plate(p, followed, standing_colours[i], _show_details())

func _draw_driver_plate(p: Vector2, followed: bool, team: Color, details := false) -> void:
	_plate(p, Vector2(PANEL_WIDTH, 25), 7, Color("302a23ef") if followed else BODY)
	_plate(p + Vector2(1, 1), Vector2(40, 23), 7, Color("bdc8d4"))
	if not details:
		_plate(p + Vector2(42, 1), Vector2(42, 23), 7, team)
	if followed:
		draw_rect(Rect2(p + Vector2(0, 24), Vector2(313, 1)), FOLLOWED)

func _draw_relative() -> void:
	_text(Vector2(155, 18), "ON TRACK", 80, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(235, 18), "GAP (S)", 69, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in relative_rows.size():
		var row := relative_rows[i]
		var followed: bool = row.entry.car == practice.player
		var plate := _driver_plate(row.entry, followed)
		var p := Vector2(0, 30 + 27 * i)
		_draw_driver_plate(p, followed, plate.team)
		_text(p + Vector2(4, 17), str(row.position), 30, 14, INK, HORIZONTAL_ALIGNMENT_CENTER)
		_text(p + Vector2(45, 17), plate.number, 31, 14, plate.ink, HORIZONTAL_ALIGNMENT_CENTER)
		var colour := FOLLOWED if followed else LIGHT
		if row.laps != 0:
			colour = SLOWER if row.laps > 0 else COOL
			_text(p + Vector2(200, 17), "%+dL" % row.laps, 36, 12, colour, HORIZONTAL_ALIGNMENT_RIGHT)
		var name_width := 107 if row.laps != 0 else 144
		_text(p + Vector2(90, 17), str(plate.driver).to_upper(), name_width, 14, colour)
		_text(p + Vector2(238, 17), row.gap, 66, 13, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)


func _corner_origin(i: int) -> Vector2:
	return Vector2(18 if i % 2 == 0 else 208, 43 if i < 2 else 90)

func _tyre_colour(condition: float) -> Color:
	return GOOD if condition > 0.5 else FOLLOWED if condition > 0.25 else SLOWER

func _draw_tyres() -> void:
	var state = practice.player_state
	var wear: bool = state.tyre_wear_active()
	_plate(Vector2(0, 30), Vector2(PANEL_WIDTH, 102), 7, BODY)
	_draw_car(Vector2(160, 39), state, wear)
	for i in 4:
		var p := _corner_origin(i) + Vector2(0, 23)
		_plate(p, Vector2(94, 6), 2, Color("364250"))
		var value: float = state.tyre_conditions[i]
		if wear and value > 0:
			_plate(p, Vector2(94 * value, 6), minf(2, 47 * value), _tyre_colour(value))
	_plate(Vector2(0, 135), Vector2(PANEL_WIDTH, 29), 7, Color("111722eb"))
	if wear:
		_text(Vector2(179, 154), "TEMP GRIP", 67, 11, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
		for i in state.TYRE_WARMUP_LAPS:
			var colour := tyre_temperature.modulate if i < state.tyre_warmup_laps else RULE
			_plate(Vector2(14 + i * 7, 145), Vector2(6, 10), 2, colour)

func _draw_car(p: Vector2, state: Node, wear: bool) -> void:
	draw_set_transform(p)
	var metal := Color("9facba")
	var shadow := Color("566576")
	var dark := Color("161f2b")
	for axle in [19, 69]:
		for side in [-1, 1]:
			for d in [-1, 1]:
				draw_line(Vector2(4*side, axle+7*d), Vector2(20*side, axle+2*d), metal, 1.3, true)
	for side in [-1, 1]:
		var pod := PackedVector2Array([Vector2(side*5, 32), Vector2(side*14, 34), Vector2(side*14, 48), Vector2(side*7, 62), Vector2(side*4, 63)])
		draw_colored_polygon(pod, shadow)
		draw_line(Vector2(side*13, 36), Vector2(side*13, 47), metal, 1, true)
	draw_colored_polygon(PackedVector2Array([Vector2(-2, 3), Vector2(2, 3), Vector2(6, 33), Vector2(6, 51), Vector2(3, 76), Vector2(-3, 76), Vector2(-6, 51), Vector2(-6, 33)]), metal)
	draw_rect(Rect2(-21, 2, 42, 5), metal)
	draw_rect(Rect2(-15, 77, 30, 6), metal)
	for side in [-1, 1]:
		draw_rect(Rect2(side*21-1, 0, 2, 9), metal)
		draw_rect(Rect2(side*15-1, 74, 2, 10), metal)
	draw_rect(Rect2(-4, 34, 8, 10), dark)
	draw_circle(Vector2(0, 34), 4, dark, true, -1, true)
	draw_circle(Vector2(0, 44), 4, dark, true, -1, true)
	draw_circle(Vector2(0, 42), 2.6, shadow, true, -1, true)
	for i in 4:
		var x := -21 if i%2 == 0 else 21
		var y := 19 if i < 2 else 69
		var width := 10 if i < 2 else 12
		var col := _tyre_colour(state.tyre_conditions[i]) if wear else shadow
		draw_rect(Rect2(x-width/2, y-9, width, 18), col)
		for s in [-2, 2]:
			draw_line(Vector2(x+s, y-8), Vector2(x+s, y+8), Color(0, 0, 0, 0.19), 1)
	draw_set_transform(Vector2.ZERO)

func _show_details() -> bool:
	return navigation.visible or standings_first >= 0

func _layout() -> void:
	var height := 164
	if active_page == Page.LAPS:
		height = 159
	elif active_page == Page.STANDINGS:
		height = 29 + maxi(1, mini(standing_rows.size(), standings_count)) * 27
	elif active_page == Page.RELATIVE:
		height = 29 + relative_rows.size() * 27
	elif active_page == Page.FUEL:
		height = 237 if race_service_controls.visible else 208
	elif active_page == Page.LOADS:
		height = 178 + 20 * roll_balance.text.get_slice_count("\n")
	offset_top = offset_bottom - height
	status.visible = active_page in [Page.LAPS, Page.FUEL, Page.LOADS]
	footer.visible = active_page in [Page.LAPS, Page.FUEL, Page.LOADS]
	footer.position.y = height - 26 if footer.visible else height
	roll_balance.size.y = height - 178 if active_page == Page.LOADS else 60
	standings_navigation.visible = navigation.visible and active_page == Page.STANDINGS

func select_page(index: int) -> void:
	if active_page == Page.STANDINGS and index == Page.STANDINGS:
		standings_first = -1
	active_page = posmod(index, PAGE_NAMES.size())
	for i in range(pages.size()):
		pages[i].visible = i == active_page
		tabs[i].set_pressed_no_signal(i == active_page)
	refresh()

func _unhandled_input(event: InputEvent) -> void:
	if practice.spectator_mode or (practice.race_director != null and practice.race_director.enabled):
		return
	if visible and active_page == Page.STANDINGS and event is InputEventMouseButton and event.pressed and get_global_rect().has_point(event.position):
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			scroll_standings(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.keycode if event.keycode != 0 else event.physical_keycode
	if key in [KEY_COMMA,KEY_PERIOD]:
		if practice.player.adjust_live_mix(-1 if key == KEY_COMMA else 1):
			get_viewport().set_input_as_handled()
	elif not visible:
		return
	elif key in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6]:
		select_page(key - KEY_F1)
		get_viewport().set_input_as_handled()
	elif active_page == Page.STANDINGS and key in [KEY_UP,KEY_DOWN]:
		scroll_standings(-1 if key == KEY_UP else 1)
		get_viewport().set_input_as_handled()

func _show_selected_mix() -> void:
	if is_visible_in_tree():
		select_page(Page.FUEL)

func navigate(control: String) -> void:
	match control:
		"screen_next": select_page(active_page + 1)
		"screen_previous": select_page(active_page - 1)
		"screen_up", "screen_down":
			if active_page == Page.STANDINGS:
				scroll_standings(-1 if control == "screen_up" else 1)

func scroll_standings(direction: int) -> void:
	standings_first = clampi(displayed_first+direction,0,maxi(0,standings_count-standing_rows.size()))
	refresh()

func _follow_player() -> void:
	standings_first = -1
	refresh()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_update_hover(get_local_mouse_position())
	refresh_time += delta
	if refresh_time >= 0.1:
		refresh_time = 0.0
		refresh()

func _update_hover(mouse: Vector2) -> void:
	# Keep the tab strip open while crossing the small gaps between its buttons.
	var reach := 56 if standings_navigation.visible else 28
	var area := Rect2(Vector2.ZERO, size).grow_side(SIDE_TOP, reach if navigation.visible else 0)
	var hovering := area.has_point(mouse)
	if hovering != navigation.visible:
		navigation.visible = hovering
		refresh()

func refresh() -> void:
	var timing = practice.lap_timing
	var session = practice.session
	var state = practice.player_state
	if active_page == Page.LOADS:
		_refresh_loads()
	_refresh_tyres()
	var racing: bool = session.session_type == session.SessionType.RACE
	var cooldown: bool = session.is_cooldown()
	var sorted: Array = timing.track_order() if racing and not cooldown else timing.standings()
	var entry: Dictionary = {}
	player_position = -1
	for i in sorted.size():
		if sorted[i].car == practice.player:
			entry = sorted[i]
			player_position = i
			break
	if entry.is_empty():
		leaders = []
		return
	leaders = []
	if racing and session.status == session.Status.RUNNING and practice.player.get_node("Cockpit").active and not entry.get("retired", false):
		for row in relative.update(practice, sorted, entry, true):
			var own: bool = row.entry.car == practice.player
			var plate := _driver_plate(row.entry, own)
			plate.driver = str(plate.driver).get_slice(". ", 1) if ". " in plate.driver else plate.driver
			var laps: int = row.get("player_laps", 0)
			plate.laps = "%+dL" % laps if laps else ("0L" if row.has("distance") and not own else "")
			plate.gap = row.gap
			if own:
				plate.driver = "PLAYER"
				plate.gap = "YOU"
			elif row.has("distance") and row.gap != "—":
				var seconds: String = row.gap.replace("+", "").replace("-", "")
				plate.gap = seconds if seconds == "0.00" else seconds + (" AHEAD" if row.distance > 0 else " BACK")
			leaders.append(plate)
	_refresh_laps(entry, sorted.size(), racing)
	if active_page == Page.STANDINGS:
		_refresh_standings(sorted, entry, racing)
	elif active_page == Page.RELATIVE:
		relative_rows = relative.update(practice, sorted, entry)
	elif active_page == Page.FUEL:
		_refresh_fuel(state, session, racing)
	_layout()
	queue_redraw()

func _refresh_loads() -> void:
	var sim = practice.player.sim
	for i in range(4):
		load_rows[i][1].text = "%.0f N" % sim.wheel_loads[i]
		load_rows[i][2].text = "%.0f%%" % (sim.wheel_usage[i]*100.0)
		load_rows[i][3].text = "UNLOADED" if sim.wheel_loads[i] < 1.0 else "SLIDING" if sim.wheel_demand[i] > 1.0 else "NEAR LIMIT" if sim.wheel_usage[i] > .9 else "GRIPPING"
		load_rows[i][3].modulate = WARNING if sim.wheel_demand[i] > 1.0 else FOLLOWED if sim.wheel_usage[i] > .9 else MUTED
	roll_balance.text = "Roll split     %.0f%% front   /   %.0f%% rear" % [sim.front_roll_fraction()*100.0,(1.0-sim.front_roll_fraction())*100.0]
	if sim.suspension.enabled:
		var roll := snappedf(rad_to_deg(sim.suspension.roll), 0.01)
		var pitch := snappedf(rad_to_deg(sim.suspension.pitch), 0.01)
		roll_balance.text += "\nBody roll %+.2f° / pitch %+.2f°" % [roll, pitch]
		if sim.suspension.travel_active():
			var travel := PackedStringArray()
			for i in 4:
				travel.append("%s %d" % [CORNERS[i], roundi(sim.suspension.compression[i] * 1000)])
			roll_balance.text += "\nTravel (mm)    " + "    ".join(travel)
	footer.text = "Grip used can drop during a slide"

func _refresh_laps(entry: Dictionary, count: int, racing: bool) -> void:
	var session = practice.session
	var timing = practice.lap_timing
	var cooldown: bool = session.is_cooldown()
	var finished: bool = session.status == session.Status.FINISHED
	var formation: bool = session.status == session.Status.FORMATION
	var took_flag := entry.has("checkered_time")
	status.text = "%d laps" % session.race_laps if racing else session.clock_text() + " left"
	if formation:
		status.text = "Formation"
	elif finished:
		status.text += "  •  Finished"
	elif cooldown:
		status.text += "  •  Checkered"
	elif session.race_control != null and session.race_control.active():
		status.text += "  •  YELLOW"
	lap_values["Lap"].text = str(entry.laps if took_flag else mini(entry.laps + 1, session.race_laps)) if racing else (str(entry.laps + 1) if entry.armed else "OUT")
	if formation:
		lap_values["Lap"].text = "—"
	lap_values["To go"].text = ("0" if finished or took_flag else str(maxi(0, session.race_laps - entry.laps))) if racing else "—"
	lap_values["Position"].text = "%d / %d" % [player_position + 1, count]
	lap_values["Current"].text = timing.format_lap(maxf(0.0, timing.clock - entry.started)) if entry.armed and not took_flag else "--:--.---"
	lap_values["Last"].text = timing.format_lap(entry.last)
	lap_values["Best"].text = timing.format_lap(entry.best)
	if practice.qualifying_control != null:
		status.text = "Qualifying"
		var phase := "OUT"
		if entry.qualifying_status == "Complete": phase = "DONE"
		elif entry.qualifying_status.begins_with("No time"): phase = "NO TIME"
		elif entry.laps > 0: phase = "%d / 2" % mini(entry.laps, 2)
		elif entry.armed: phase = "WARM-UP"
		lap_values["Lap"].text = phase
		lap_values["To go"].text = str(maxi(0, 2-entry.qualifying_laps.size()))
		lap_values["Last"].text = timing.format_lap(entry.qualifying_laps[0] if entry.qualifying_laps.size() > 0 else 0.0)
		lap_values["Best"].text = timing.format_lap(entry.qualifying_total)
	if active_page == Page.LAPS:
		footer.text = session.display_name() if entry.armed else "Cross start/finish to begin timing"
		if practice.qualifying_control != null:
			footer.text = entry.qualifying_status
		elif racing:
			if finished or took_flag:
				footer.text = "Race complete"
			elif formation:
				footer.text = "Formation lap"
			elif entry.last > 0 and entry.best > 0:
				footer.text = "Last vs best     %+.3f s" % (entry.last - entry.best)

func _refresh_standings(sorted: Array, entry: Dictionary, racing: bool) -> void:
	var last := maxi(0, sorted.size() - standing_rows.size())
	standings_count = sorted.size()
	displayed_first = clampi(player_position - 2, 0, last)
	if standings_first >= 0:
		standings_first = mini(standings_first, last)
		displayed_first = standings_first
	scroll_up.disabled = displayed_first == 0
	scroll_down.disabled = displayed_first == last
	follow_player.disabled = standings_first < 0
	var details := _show_details()
	for i in standing_rows.size():
		var index := displayed_first + i
		var row := standing_rows[i]
		for cell in row:
			cell.visible = index < sorted.size()
		standing_numbers[i].visible = index < sorted.size() and not details
		if index >= sorted.size():
			continue
		var driver: Dictionary = sorted[index]
		var followed := index == player_position
		var plate := _driver_plate(driver, followed)
		standing_numbers[i].text = plate.number
		standing_colours[i] = plate.team
		standing_numbers[i].modulate = plate.ink
		row[0].text = str(index + 1)
		row[1].text = plate.driver
		row[1].position.x = 47 if details else 90
		row[1].size.x = 118 if details else 145
		row[1].modulate = FOLLOWED if followed else WHITE
		row[2].text = "0.000" if followed else practice.lap_timing.gap_to_player(driver, entry)
		if driver.get("retired", false):
			row[2].text = "OUT"
		row[3].visible = details
		row[4].visible = details
		row[3].text = str(driver.qualifying_laps.size() if practice.qualifying_control != null else driver.laps)
		row[4].text = str(driver.laps - driver.last_pit_lap) if racing and driver.has("last_pit_lap") else "-"

func _refresh_tyres() -> void:
	var state = practice.player_state
	var wear: bool = state.tyre_wear_active()
	for i in 4:
		var condition: float = state.tyre_conditions[i]
		var value: Label = tyre_rows[i][1]
		value.text = "%.1f%%" % (condition * 100.0) if wear else "—"
		value.modulate = _tyre_colour(condition) if wear and condition <= 0.5 else WHITE
	tyre_value.text = "Avg  %.1f%%" % (state.tyre_condition * 100.0) if wear else "Wear off"
	tyre_bar.visible = wear
	tyre_bar.value = state.tyre_condition * 100.0
	tyre_fill.bg_color = _tyre_colour(state.tyre_condition)
	var hot: bool = state.tyre_warmup_laps >= state.TYRE_WARMUP_LAPS
	var heat := "Cold tyres" if state.tyre_temperature_fraction() == 0.0 else "Warming"
	tyre_temperature.text = "At temperature" if hot else "%s  %d/%d" % [heat, state.tyre_warmup_laps, state.TYRE_WARMUP_LAPS]
	if not wear:
		tyre_temperature.text = "Temperature off"
	temperature_grip.visible = wear
	temperature_grip.text = "%.1f%%" % (state.tyre_temperature_grip_multiplier() * 100.0)
	tyre_temperature.modulate = (GOOD if hot else COOL) if wear else MUTED

func _refresh_fuel(state: Node, session: Node, racing: bool) -> void:
	var finished: bool = session.status == session.Status.FINISHED
	var cooldown: bool = session.is_cooldown()
	mix_controls.visible = not finished and not cooldown
	var mix: int = state.fuel_mix
	mix_label.text = "Mix  %s  ·  %.0f%%" % [state.MIX_NAMES[mix],100.0*state.MIX_BURN[mix]]
	mix_controls.get_child(1).disabled = mix == state.FuelMix.NORMAL
	mix_controls.get_child(2).disabled = mix == state.FuelMix.EXTRA_LEAN
	var burn: float = state.green_fuel_per_lap_gal()
	var laps_left: float = state.green_laps_remaining()
	fuel_values["Remaining"].text = "%.2f / %.1f gal  ·  %.1f L" % [state.fuel_gal,state.fuel_capacity_gal,state.fuel_litres()]
	fuel_values["Use / lap"].text = "%.2f gal" % burn
	if racing and burn > 0.0:
		fuel_values["Use / lap"].text += "  ·  %.1f laps full" % (state.fuel_capacity_gal/burn)
	fuel_values["Est. laps left"].text = "%.1f" % laps_left if laps_left >= 0.0 else "—"
	fuel_values["Remaining"].modulate = WARNING if laps_left >= 0.0 and laps_left < state.LOW_FUEL_LAPS else Color.WHITE
	fuel_values["Pit service"].text = ("Fuel + tyres: %.1f s" if state.service_change_tyres else "Fuel only: %.1f s") % state.service_remaining if state.pit_stall_state == state.StallState.SERVICING else ("In pit lane" if state.is_in_pit_lane else "On track")
	race_service_controls.visible = racing
	race_tyres_button.text = "TYRES   YES" if state.race_change_tyres else "TYRES   NO"
	var finish_target: float = state.finish_fuel_target_gal() if racing else INF
	var auto_fuel := is_finite(finish_target)
	var servicing: bool = state.pit_stall_state == state.StallState.SERVICING
	for button in race_service_controls.get_children():
		button.disabled = servicing or (auto_fuel and button != race_tyres_button)
	var fuel_target: float = finish_target if auto_fuel else state.planned_race_fuel()
	fuel_values["Next stop"].text = ("%s %.1f gal / %s" % ["Auto" if auto_fuel else "To",fuel_target,"tyres" if state.race_change_tyres else "fuel only"]) if racing else "Full race service"
	footer.text = "US gallons  •  Range at green pace"
	if racing and session.status == session.Status.RUNNING and session.race_control != null:
		var remaining: float = session.race_control.projected_laps_to_flag(practice.player)
		var mode := "Yellow %.0f%%" % (state.fuel_burn_factor * 100.0) if state.fuel_burn_factor < 1.0 else "Green"
		footer.text = "%s  •  %.1f to flag  •  %+.1f at green" % [mode, remaining, laps_left - remaining]
