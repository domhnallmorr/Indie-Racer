extends PanelContainer
## Always-on driving information; switching pages never captures driving input.
const AMBER := Color(1.0, 0.76, 0.16)
const MUTED := Color(0.65, 0.68, 0.71)
const PAGE_NAMES := ["Lap Timing", "Standings", "Fuel", "Tyres", "Tyre Loads"]
const TAB_NAMES := ["Laps", "Order", "Fuel", "Tyres", "Loads"]
var practice: Node
var active_page := 0
var title: Label
var status: Label
var footer: Label
var pages: Array[Control] = []
var tabs: Array[Button] = []
var lap_values: Dictionary = {}
var fuel_values: Dictionary = {}
var race_service_controls: HBoxContainer
var race_tyres_button: Button
var tyre_value: Label
var tyre_temperature: Label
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

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -458
	offset_right = -18
	offset_top = -378
	offset_bottom = -42
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.015, 0.018, 0.022, 0.82)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	title = _label(column, "Lap Timing", 25, AMBER)
	status = _label(column, "", 13, MUTED)
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var host := Control.new()
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(host)
	for unused in PAGE_NAMES:
		var page := VBoxContainer.new()
		host.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pages.append(page)
	var lap_grid := GridContainer.new()
	lap_grid.columns = 4
	lap_grid.add_theme_constant_override("h_separation", 12)
	lap_grid.add_theme_constant_override("v_separation", 12)
	pages[0].add_child(lap_grid)
	for key in ["Lap", "Current", "To go", "Last", "Position", "Best"]:
		_label(lap_grid, ({"Last": "Lap 1", "Best": "Total"}.get(key, key) if practice.session_mode == "qualifying" else key) + ":", 17, AMBER)
		lap_values[key] = _label(lap_grid, "—", 17)
		lap_values[key].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lap_values[key].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var standings_grid := GridContainer.new()
	var headings := ["POS", "DRIVER", "GAP", "LAPS", "Pit"]
	standings_grid.columns = headings.size()
	standings_grid.add_theme_constant_override("h_separation", 12)
	standings_grid.add_theme_constant_override("v_separation", 2)
	pages[1].add_child(standings_grid)
	for heading in headings:
		_label(standings_grid, heading, 12, AMBER)
	for unused in range(5):
		var row: Array = []
		for cell in range(standings_grid.columns):
			var label := _label(standings_grid, "", 15)
			if cell == 1:
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				label.custom_minimum_size.x = 140
				label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			row.append(label)
		standing_rows.append(row)
	var standings_navigation := HBoxContainer.new()
	pages[1].add_child(standings_navigation)
	for caption in ["↑ Up","Follow Player","↓ Down"]:
		var button := Button.new()
		button.text = caption
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",13)
		standings_navigation.add_child(button)
	scroll_up = standings_navigation.get_child(0)
	follow_player = standings_navigation.get_child(1)
	scroll_down = standings_navigation.get_child(2)
	scroll_up.pressed.connect(scroll_standings.bind(-1))
	scroll_down.pressed.connect(scroll_standings.bind(1))
	follow_player.pressed.connect(_follow_player)
	var fuel_grid := GridContainer.new()
	fuel_grid.columns = 2
	fuel_grid.add_theme_constant_override("v_separation", 6)
	pages[2].add_child(fuel_grid)
	for key in ["Remaining", "Tank capacity", "Use / lap", "Est. laps left", "Pit service", "Next stop"]:
		_label(fuel_grid, key + ":", 16, AMBER).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fuel_values[key] = _label(fuel_grid, "—", 16)
		fuel_values[key].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	race_service_controls = HBoxContainer.new()
	pages[2].add_child(race_service_controls)
	for step in [-1.0,1.0]:
		var button := Button.new()
		button.text = "- 1 GAL" if step < 0 else "+ 1 GAL"
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func(): practice.player_state.adjust_race_fuel(step))
		race_service_controls.add_child(button)
	race_tyres_button = Button.new()
	race_tyres_button.focus_mode = Control.FOCUS_NONE
	race_tyres_button.pressed.connect(func():
		if practice.player_state.pit_stall_state != practice.player_state.StallState.SERVICING:
			practice.player_state.race_change_tyres = not practice.player_state.race_change_tyres)
	race_service_controls.add_child(race_tyres_button)
	pages[3].add_theme_constant_override("separation", 4)
	_label(pages[3], "Tyre condition", 17, AMBER)
	tyre_value = _label(pages[3], "100.0%", 30)
	tyre_bar = ProgressBar.new()
	tyre_bar.custom_minimum_size.y = 28
	tyre_bar.show_percentage = false
	tyre_bar.step = 0.01
	tyre_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tyre_background := StyleBoxFlat.new()
	tyre_background.bg_color = Color(0.12, 0.14, 0.16)
	tyre_background.set_corner_radius_all(4)
	tyre_bar.add_theme_stylebox_override("background", tyre_background)
	tyre_fill = StyleBoxFlat.new()
	tyre_fill.set_corner_radius_all(4)
	tyre_bar.add_theme_stylebox_override("fill", tyre_fill)
	pages[3].add_child(tyre_bar)
	var tyre_grid := GridContainer.new()
	tyre_grid.columns = 4
	tyre_grid.add_theme_constant_override("h_separation",16)
	tyre_grid.add_theme_constant_override("v_separation",6)
	pages[3].add_child(tyre_grid)
	for corner in ["FL","FR","RL","RR"]:
		var row: Array = [_label(tyre_grid,corner,17,AMBER),_label(tyre_grid,"100.0%",17)]
		tyre_rows.append(row)
	tyre_temperature = _label(pages[3], "Cold tyres · 0/4 laps", 16)
	var loads := GridContainer.new()
	loads.columns = 4
	loads.add_theme_constant_override("h_separation",16)
	loads.add_theme_constant_override("v_separation",6)
	pages[4].add_child(loads)
	for text in ["TYRE","LOAD","GRIP USED","STATE"]:
		_label(loads,text,13,AMBER)
	for corner in ["FL","FR","RL","RR"]:
		var row: Array = []
		for text in [corner,"0 N","0%","—"]:
			var label := _label(loads,text,16)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.append(label)
		load_rows.append(row)
	roll_balance = _label(pages[4],"",13,MUTED)
	footer = _label(column, "", 12, MUTED)
	var navigation := HBoxContainer.new()
	column.add_child(navigation)
	for i in range(PAGE_NAMES.size()):
		var button := Button.new()
		button.text = "F%d  %s" % [i + 1, TAB_NAMES[i]]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 13)
		button.add_theme_color_override("font_pressed_color", AMBER)
		button.pressed.connect(select_page.bind(i))
		navigation.add_child(button)
		tabs.append(button)
	select_page(0)

func _label(parent: Node, value: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func select_page(index: int) -> void:
	active_page = posmod(index, PAGE_NAMES.size())
	title.text = PAGE_NAMES[active_page]
	for i in range(pages.size()):
		pages[i].visible = i == active_page
		tabs[i].set_pressed_no_signal(i == active_page)
	refresh()

func _unhandled_input(event: InputEvent) -> void:
	if visible and active_page == 1 and event is InputEventMouseButton and event.pressed and get_global_rect().has_point(event.position):
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			scroll_standings(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			get_viewport().set_input_as_handled()
			return
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.keycode if event.keycode != 0 else event.physical_keycode
	if key in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5]:
		select_page(key - KEY_F1)
		get_viewport().set_input_as_handled()
	elif active_page == 1 and key in [KEY_UP,KEY_DOWN]:
		scroll_standings(-1 if key == KEY_UP else 1)
		get_viewport().set_input_as_handled()

func navigate(control: String) -> void:
	match control:
		"screen_next": select_page(active_page + 1)
		"screen_previous": select_page(active_page - 1)
		"screen_up", "screen_down":
			if active_page == 1:
				scroll_standings(-1 if control == "screen_up" else 1)

func scroll_standings(direction: int) -> void:
	standings_first = clampi(displayed_first+direction,0,maxi(0,standings_count-standing_rows.size()))
	refresh()

func _follow_player() -> void:
	standings_first = -1
	refresh()

func _process(delta: float) -> void:
	refresh_time += delta
	if visible and refresh_time >= 0.1:
		refresh_time = 0.0
		refresh()

func refresh() -> void:
	var timing = practice.lap_timing
	var session = practice.session
	var state = practice.player_state
	var sim = practice.player.sim
	for i in range(4):
		load_rows[i][1].text = "%.0f N" % sim.wheel_loads[i]
		load_rows[i][2].text = "%.0f%%" % (sim.wheel_usage[i]*100.0)
		load_rows[i][3].text = "UNLOADED" if sim.wheel_loads[i] < 1.0 else "SLIDING" if sim.wheel_demand[i] > 1.0 else "NEAR LIMIT" if sim.wheel_usage[i] > .9 else "GRIPPING"
		load_rows[i][3].modulate = Color(1,.35,.25) if sim.wheel_demand[i] > 1.0 else AMBER if sim.wheel_usage[i] > .9 else MUTED
	roll_balance.text = "Roll stiffness: %.0f%% front / %.0f%% rear" % [sim.front_roll_fraction()*100.0,(1.0-sim.front_roll_fraction())*100.0]
	if sim.suspension.enabled:
		roll_balance.text += "\nBody roll %+.2f° / pitch %+.2f°" % [rad_to_deg(sim.suspension.roll),rad_to_deg(sim.suspension.pitch)]
		if sim.suspension.travel_active():
			roll_balance.text += "\nTravel FL/FR/RL/RR: %.0f / %.0f / %.0f / %.0f mm" % [sim.suspension.compression[0]*1000,sim.suspension.compression[1]*1000,sim.suspension.compression[2]*1000,sim.suspension.compression[3]*1000]
	var racing: bool = session.session_type == session.SessionType.RACE
	var cooldown: bool = session.is_cooldown()
	var sorted: Array = timing.track_order() if racing and not cooldown else timing.standings()
	var entry: Dictionary = {}
	var player_index := -1
	for i in range(sorted.size()):
		if sorted[i].car == practice.player:
			entry = sorted[i]
			player_index = i
			break
	if entry.is_empty():
		return
	var finished: bool = session.status == session.Status.FINISHED
	var formation: bool = session.status == session.Status.FORMATION
	var took_flag := entry.has("checkered_time")
	status.text = ("RACE  •  %d laps" % session.race_laps) if racing else session.display_name().to_upper()+"  •  Remaining: " + session.clock_text()
	if formation:
		status.text += "  •  Formation"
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
	lap_values["Position"].text = "%d / %d" % [player_index + 1, sorted.size()]
	lap_values["Current"].text = timing.format_lap(maxf(0.0, timing.clock - entry.started)) if entry.armed and not took_flag else "--:--.---"
	lap_values["Last"].text = timing.format_lap(entry.last)
	lap_values["Best"].text = timing.format_lap(entry.best)
	if practice.qualifying_control != null:
		status.text = practice.qualifying_control.instruction()
		var phase := "OUT"
		if entry.qualifying_status == "Complete": phase = "DONE"
		elif entry.qualifying_status.begins_with("No time"): phase = "NO TIME"
		elif entry.laps > 0: phase = "%d / 2" % mini(entry.laps, 2)
		elif entry.armed: phase = "WARM-UP"
		lap_values["Lap"].text = phase
		lap_values["To go"].text = str(maxi(0, 2-entry.qualifying_laps.size()))
		lap_values["Last"].text = timing.format_lap(entry.qualifying_laps[0] if entry.qualifying_laps.size() > 0 else 0.0)
		lap_values["Best"].text = timing.format_lap(entry.qualifying_total)
	# Keep the player's row and nearby competitors visible in a full field.
	var first := clampi(player_index - 2, 0, maxi(0, sorted.size() - standing_rows.size()))
	standings_count = sorted.size()
	if standings_first >= 0:
		standings_first = clampi(standings_first,0,maxi(0,sorted.size()-standing_rows.size()))
		first = standings_first
	displayed_first = first
	scroll_up.disabled = first == 0
	scroll_down.disabled = first >= maxi(0,sorted.size()-standing_rows.size())
	follow_player.disabled = standings_first < 0
	for row_index in range(standing_rows.size()):
		var index := first + row_index
		var values := ["", "", "", "", ""]
		if index < sorted.size():
			var driver: Dictionary = sorted[index]
			var pit := str(driver.laps - driver.last_pit_lap) if racing and driver.has("last_pit_lap") else "-"
			values = [str(index + 1), str(driver.name), timing.gap_to_player(driver,entry), str(driver.qualifying_laps.size() if practice.qualifying_control != null else driver.laps), pit]
			if driver.get("retired",false):
				values[2] = "OUT"
		for cell in range(values.size()):
			standing_rows[row_index][cell].text = values[cell]
			standing_rows[row_index][cell].modulate = AMBER if index == player_index else Color.WHITE
	var laps_left: float = state.fuel_gal / state.fuel_per_lap_gal if state.fuel_per_lap_gal > 0.0 else -1.0
	fuel_values["Remaining"].text = "%.2f gal / %.1f L" % [state.fuel_gal, state.fuel_litres()]
	fuel_values["Tank capacity"].text = "%.1f gal" % state.fuel_capacity_gal
	fuel_values["Use / lap"].text = "%.2f gal" % state.fuel_per_lap_gal
	fuel_values["Est. laps left"].text = "%.1f" % laps_left if laps_left >= 0.0 else "—"
	fuel_values["Remaining"].modulate = Color(1, 0.35, 0.25) if laps_left >= 0.0 and laps_left < 3.0 else Color.WHITE
	for i in range(4):
		var condition: float = state.tyre_conditions[i]
		tyre_rows[i][1].text = "%.1f%%" % (condition*100.0) if state.tyre_wear_active() else "Off"
		tyre_rows[i][1].modulate = Color(.3,.85,.45) if condition > .5 else AMBER if condition > .25 else Color(1,.35,.25)
	tyre_value.text = "Average %.1f%%" % (state.tyre_condition*100.0) if state.tyre_wear_active() else "Wear off"
	tyre_bar.value = state.tyre_condition*100.0
	var heat_status: String = "At temperature" if state.tyre_warmup_laps >= state.TYRE_WARMUP_LAPS else ("Cold tyres" if state.tyre_temperature_fraction() == 0.0 else "Warming tyres")
	tyre_temperature.text = "%s · %d/%d laps · %.1f%% temp grip" % [heat_status,state.tyre_warmup_laps,state.TYRE_WARMUP_LAPS,state.tyre_temperature_grip_multiplier()*100.0] if state.tyre_wear_active() else "Temperature off"
	tyre_temperature.modulate = Color(.3,.85,.45) if state.tyre_warmup_laps >= state.TYRE_WARMUP_LAPS else Color(.45,.75,1.0)
	tyre_bar.visible = state.tyre_wear_active()
	tyre_fill.bg_color = Color(0.3, 0.85, 0.45) if state.tyre_condition > 0.5 else (AMBER if state.tyre_condition > 0.25 else Color(1.0, 0.35, 0.25))
	fuel_values["Pit service"].text = ("Fuel + tyres: %.1f s" if state.service_change_tyres else "Fuel only: %.1f s") % state.service_remaining if state.pit_stall_state == state.StallState.SERVICING else ("In pit lane" if state.is_in_pit_lane else "On track")
	race_service_controls.visible = racing
	race_tyres_button.text = "Tyres: YES" if state.race_change_tyres else "Tyres: NO"
	var finish_target: float = state.finish_fuel_target_gal() if racing else INF
	var auto_fuel := is_finite(finish_target)
	var servicing: bool = state.pit_stall_state == state.StallState.SERVICING
	for button in race_service_controls.get_children():
		button.disabled = servicing or (auto_fuel and button != race_tyres_button)
	var fuel_target: float = finish_target if auto_fuel else state.planned_race_fuel()
	fuel_values["Next stop"].text = ("%s %.1f gal / %s" % ["Auto" if auto_fuel else "To",fuel_target,"tyres" if state.race_change_tyres else "fuel only"]) if racing else "Full race service"
	match active_page:
		0: footer.text = "Player  •  " + ("Timed lap" if entry.armed else "Cross start/finish to begin timing")
		1: footer.text = "P%d–%d / %d • ↑/↓ scroll • Gap seconds (− ahead)" % [first + 1, mini(first + standing_rows.size(), sorted.size()), sorted.size()]
		2: footer.text = "US gallons  •  Range at green pace"+("  •  Yellow burn: %.0f%%" % (state.fuel_burn_factor*100.0) if state.fuel_burn_factor < 1.0 else "")
		3: footer.text = "Fresh tyres with pit service" if racing else ("Fresh tyres when parked in your pit box" if state.tyre_wear_active() else "Tyre wear disabled in qualifying")
		4: footer.text = "Grip used can fall after the peak; watch SLIDING."
