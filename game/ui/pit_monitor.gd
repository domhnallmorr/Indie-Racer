extends Node3D
## The same controls move between the physical screen and its readable close-up.
const PAPER := Color("d3d4c7")
const INK := Color("242927")
const NAVY := Color("294560")
const AMBER := Color("795008")
const BEZEL := Color("c9bea3")
const SCREEN_SIZE := Vector2i(900, 580)

var practice: Node
var cockpit: Node3D
var player: Node
var display: SubViewport
var hardware: Node3D
var screen: MeshInstance3D
var overlay: CanvasLayer
var backdrop: ColorRect
var center: CenterContainer
var panel: PanelContainer
var home: VBoxContainer
var timing_page: VBoxContainer
var timing_panel: PanelContainer
var timing_button: Button
var timing_back: Button
var weather_page: VBoxContainer
var weather_panel: PanelContainer
var weather_button: Button
var weather_back: Button
var setup_page: VBoxContainer
var fuel_page: VBoxContainer
var wings_page: VBoxContainer
var gearing_page: VBoxContainer
var gearing: VBoxContainer
var gearing_button: Button
var roll_page: VBoxContainer
var roll: VBoxContainer
var roll_button: Button
var aero: VBoxContainer
var fuel: Label
var heading: Label
var session_strip: Label
var tabs: HBoxContainer
var setup_summary: Label
var footer: HBoxContainer
var footer_status: Label
var track_title: String
var depart: Button
var setup_button: Button
var close_button: Button
var fuel_button: Button
var wings_button: Button
var saved_button: Button
var fuel_minus: Button
var focused := false
var saved_page: VBoxContainer
var saved_setups: VBoxContainer

func _ready() -> void:
	player = practice.player
	cockpit = player.get_node("Cockpit")
	var track_id: String = practice.track_session_file.get_base_dir().get_file()
	track_title = ContentCatalog.tracks.get(track_id, {}).get("display_name", track_id.capitalize())
	display = SubViewport.new()
	display.size = SCREEN_SIZE
	display.disable_3d = true
	add_child(display)
	hardware = Node3D.new()
	cockpit.add_child(hardware)
	_box(Vector3(0,1.04,-1.05),Vector3(1.02,.69,.09),BEZEL)
	_box(Vector3(.46,.713,-1.000),Vector3(.013,.009,.006),Color("84c97b"))
	_box(Vector3(0,.56,-1.10),Vector3(.065,.35,.065),Color("535b63"))
	_box(Vector3(0,.38,-1.10),Vector3(.48,.045,.28),Color("252a30"))
	# Keep the screen below the virtual mirror and above the instruments.
	hardware.position = Vector3(0,-.10,-.35)
	screen = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(.96,.619)
	screen.mesh = quad
	screen.position = Vector3(0,1.04,-.998)
	screen.layers = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = display.get_texture()
	screen.material_override = material
	hardware.add_child(screen)
	overlay = CanvasLayer.new()
	overlay.layer = 2
	add_child(overlay)
	backdrop = ColorRect.new()
	backdrop.color = Color(0.015,0.02,0.025,.86)
	overlay.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(SCREEN_SIZE)
	var frame := _surface(PAPER, BEZEL, 14)
	frame.set_corner_radius_all(10)
	frame.set_content_margin_all(20)
	frame.shadow_color = Color("141917")
	frame.shadow_size = 8
	panel.add_theme_stylebox_override("panel",frame)
	panel.theme = _monitor_theme()
	display.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation",8)
	panel.add_child(layout)
	heading = _strip(layout, NAVY, Color("f0f3e5"), 23)
	session_strip = _strip(layout, Color("b7c1af"), INK, 16)
	home = _page(layout)
	home.alignment = BoxContainer.ALIGNMENT_CENTER
	var home_actions := HBoxContainer.new()
	home_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	home_actions.add_theme_constant_override("separation", 12)
	home.add_child(home_actions)
	setup_button = _button(home_actions,"Edit Car Setup",_open_setup)
	timing_button = _button(home_actions,"Timing",_open_timing)
	weather_button = _button(home_actions,"Weather",_open_weather)
	for button in [setup_button,timing_button,weather_button]:
		button.add_theme_font_size_override("font_size",28)
		button.custom_minimum_size = Vector2(245,70)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timing_page = _page(layout)
	timing_panel = preload("res://game/ui/timing_panel.tscn").instantiate()
	timing_panel.timing = practice.lap_timing
	timing_panel.wide_layout = true
	var timing_theme := Theme.new()
	timing_theme.set_color("font_color", "Label", Color("f0f3e5"))
	timing_panel.theme = timing_theme
	timing_page.add_child(timing_panel)
	timing_back = _button(timing_page,"Back to Monitor",_home.bind(timing_button))
	timing_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	weather_page = _page(layout)
	weather_panel = preload("res://game/ui/pit_weather.gd").new()
	weather_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var weather_style := _surface(Color("151d25"),Color("243a4b"))
	weather_style.set_content_margin_all(14)
	weather_panel.add_theme_stylebox_override("panel",weather_style)
	weather_page.add_child(weather_panel)
	weather_back = _button(weather_page,"Back to Monitor",_home.bind(weather_button))
	weather_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	layout.add_child(tabs)
	var group := ButtonGroup.new()
	group.allow_unpress = true
	wings_button = _tab(group, "Aero", _open_wings)
	gearing_button = _tab(group, "Gearing", _open_gearing)
	roll_button = _tab(group, "Suspension", _open_roll)
	fuel_button = _tab(group, "Fuel", _open_fuel)
	saved_button = _tab(group, "Saved Setups", _open_saved)
	setup_page = _page(layout)
	setup_summary = Label.new()
	setup_summary.add_theme_font_size_override("font_size", 20)
	setup_page.add_child(setup_summary)
	saved_page = _page(layout)
	saved_setups = _editor(saved_page, preload("res://game/ui/saved_setups.gd"))
	fuel_page = _page(layout)
	var row := HBoxContainer.new()
	fuel_page.add_child(row)
	fuel_minus = _button(row,"− 5 GAL",_fuel.bind(-5.0))
	fuel = Label.new()
	fuel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(fuel)
	_button(row,"+ 5 GAL",_fuel.bind(5.0))
	var fuel_help := Label.new()
	fuel_help.text = "Select the fuel load for the start of the race." if practice.session.is_pre_race() else "Fuel load changes take effect immediately. Returning to your pit stall restores the selected load."
	fuel_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fuel_page.add_child(fuel_help)
	wings_page = _page(layout)
	aero = _editor(wings_page, preload("res://game/ui/aero_setup.gd"))
	gearing_page = _page(layout)
	gearing = _editor(gearing_page, preload("res://game/ui/gearing_setup.gd"))
	roll_page = _page(layout)
	roll = _editor(roll_page, preload("res://game/ui/roll_setup.gd"))
	footer = HBoxContainer.new()
	layout.add_child(footer)
	footer_status = Label.new()
	footer_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(footer_status)
	close_button = _button(footer,"Return to Cockpit",close)
	depart = _button(footer,"Go to Track  »",_depart)
	close()

func _editor(page: VBoxContainer, script: GDScript) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	page.add_child(scroll)
	var editor = script.new()
	editor.shell = self
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(editor)
	return editor

func _page(parent: Control) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation",10)
	parent.add_child(page)
	return page

func _surface(fill: Color, edge: Color, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_content_margin_all(7)
	return style

func _monitor_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 17
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Tahoma", "Verdana", "DejaVu Sans"])
	theme.default_font = font
	theme.set_stylebox("panel", "PanelContainer", _surface(PAPER, Color("858b7d")))
	var raised := _surface(PAPER, Color("747a6d"), 2)
	raised.shadow_color = Color("f7f5e8")
	raised.shadow_size = 1
	raised.shadow_offset = Vector2(-1, -1)
	var focus := _surface(Color.TRANSPARENT, Color("a06a14"), 2)
	focus.draw_center = false
	for control in ["Button", "OptionButton", "CheckButton"]:
		theme.set_stylebox("normal", control, raised)
		theme.set_stylebox("hover", control, _surface(Color("e5e8dc"), NAVY, 2))
		theme.set_stylebox("pressed", control, _surface(NAVY, Color("192e50"), 2))
		theme.set_stylebox("hover_pressed", control, _surface(NAVY, Color("192e50"), 2))
		theme.set_stylebox("disabled", control, _surface(Color("c4c6b8"), Color("a0a494")))
		theme.set_stylebox("focus", control, focus)
		for color_name in ["font_color", "font_hover_color", "font_focus_color"]:
			theme.set_color(color_name, control, INK)
		theme.set_color("font_pressed_color", control, Color.WHITE)
		theme.set_color("font_hover_pressed_color", control, Color.WHITE)
		theme.set_color("font_disabled_color", control, Color("555951"))
	theme.set_color("font_color", "Label", INK)
	theme.set_stylebox("normal", "LineEdit", _surface(Color("edeee4"), Color("788375")))
	theme.set_stylebox("focus", "LineEdit", focus)
	theme.set_color("font_color", "LineEdit", INK)
	theme.set_color("caret_color", "LineEdit", INK)
	theme.set_color("font_placeholder_color", "LineEdit", Color("565d51"))
	for icon_color in ["up_icon_modulate","down_icon_modulate","up_hover_icon_modulate","down_hover_icon_modulate"]:
		theme.set_color(icon_color, "SpinBox", INK)
	theme.set_color("icon_normal_color", "OptionButton", INK)
	return theme

func _strip(parent: VBoxContainer, fill: Color, ink: Color, font_size: int) -> Label:
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", _surface(fill, Color("7e8578")))
	parent.add_child(strip)
	var label := Label.new()
	label.add_theme_color_override("font_color", ink)
	label.add_theme_font_size_override("font_size", font_size)
	strip.add_child(label)
	return label

func _tab(group: ButtonGroup, title: String, action: Callable) -> Button:
	var tab := _button(tabs, title, action)
	tab.toggle_mode = true
	tab.button_group = group
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return tab

func _box(pos: Vector3, dimensions: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	mesh.mesh = box
	mesh.position = pos
	mesh.layers = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	hardware.add_child(mesh)

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func available() -> bool:
	var state = player.player_state
	return state != null and state.can_access_pit_setup()

func _process(_delta: float) -> void:
	var usable: bool = available() and cockpit.active and player.driving_enabled
	if not usable and focused:
		close()
	hardware.visible = usable and not focused
	display.render_target_update_mode = SubViewport.UPDATE_ALWAYS if hardware.visible else SubViewport.UPDATE_DISABLED
	if not usable:
		return
	var state = player.player_state
	heading.text = "CAR SETUP" if tabs.visible else ("WEATHER" if weather_page.visible else "PIT MONITOR")
	session_strip.text = "%s   /   %s   /   IN PIT BOX" % [track_title.to_upper(), state.session.display_name().to_upper()]
	fuel.text = "%.1f GAL" % state.selected_fuel_gal
	if setup_page.visible:
		var p: Dictionary = player.sim.p
		var rates = player.sim.suspension.rate_model
		setup_summary.text = "ON CAR\n\nAero          %.2f° front / %.2f° rear\nGearing    %.2f final drive / %.2f sixth\nSuspension    %.0f%% front / %.0f%% rear bar\nFuel           %.1f gal" % [
			p.front_wing_deg, p.rear_wing_deg, p.final_drive, p.forward_ratios[5],
			rates.bar_scales[0] * 100, rates.bar_scales[1] * 100, state.selected_fuel_gal]
	var aero_pending: bool = focused and aero.has_pending_edits()
	var gearing_pending: bool = focused and gearing.has_pending_edits()
	var suspension_pending: bool = focused and roll.has_pending_edits()
	var pending := aero_pending or gearing_pending or suspension_pending
	wings_button.text = "Aero *" if aero_pending else "Aero"
	gearing_button.text = "Gearing *" if gearing_pending else "Gearing"
	roll_button.text = "Suspension *" if suspension_pending else "Suspension"
	footer_status.text = "UNAPPLIED SETUP EDITS" if pending else ("ESC: BACK" if focused else "ENTER: USE MONITOR")
	footer_status.add_theme_color_override("font_color", AMBER if pending else INK)
	var pre_race: bool = state.session.is_pre_race()
	var session_complete: bool = not pre_race and state.session.status != state.session.Status.RUNNING
	depart.disabled = session_complete or pending
	depart.text = "Start Race  »" if pre_race else ("SESSION COMPLETE" if session_complete else "Go to Track  »")

func open() -> void:
	if not available() or not cockpit.active or not player.driving_enabled:
		return
	if focused:
		return
	refresh_editors()
	focused = true
	backdrop.show()
	panel.reparent(center)
	center.show()
	footer.show()
	setup_button.grab_focus()

func close() -> void:
	focused = false
	saved_setups.overwrite.hide()
	saved_setups.load_confirm.hide()
	backdrop.hide()
	_home()
	footer.hide()
	if panel.get_parent() != display:
		panel.reparent(display)
	panel.position = Vector2.ZERO
	panel.size = Vector2(SCREEN_SIZE)
	center.hide()

func _show_page(page: VBoxContainer, first: Control) -> void:
	# Commit the text in the field losing focus, while keeping the edit off the car.
	if focused:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit and focus_owner.get_parent() is SpinBox:
			focus_owner.get_parent().apply()
	for candidate in [home,timing_page,weather_page,setup_page,fuel_page,wings_page,gearing_page,roll_page,saved_page]:
		candidate.visible = candidate == page
	tabs.visible = page not in [home,timing_page,weather_page]
	for pair in [[wings_button,wings_page],[gearing_button,gearing_page],[roll_button,roll_page],[fuel_button,fuel_page],[saved_button,saved_page]]:
		pair[0].set_pressed_no_signal(pair[1] == page)
	if focused:
		first.grab_focus()

func _home(first: Control = null) -> void:
	_show_page(home,setup_button if first == null else first)

func _open_timing() -> void:
	_show_page(timing_page,timing_back)
	timing_panel.refresh()

func _open_weather() -> void:
	var north: float = practice.track_data.wind_profile.north_heading_deg
	if weather_panel.circuit.is_empty():
		weather_panel.load_circuit(practice.track_data.reference_paths_file,north)
	weather_panel.show_wind(practice.wind,player.track.global_basis,north)
	_show_page(weather_page,weather_back)

func _open_setup(return_from: String = "") -> void:
	var buttons := {"wings":wings_button,"gearing":gearing_button,"roll":roll_button,"fuel":fuel_button,"saved":saved_button}
	_show_page(setup_page,buttons.get(return_from,wings_button))

func _open_fuel() -> void:
	_show_page(fuel_page,fuel_button)

func _open_saved() -> void:
	saved_setups.refresh()
	_show_page(saved_page,saved_button)

func _open_wings() -> void:
	_show_page(wings_page,wings_button)

func _open_gearing() -> void:
	_show_page(gearing_page,gearing_button)

func _open_roll() -> void:
	_show_page(roll_page,roll_button)

func refresh_editors() -> void:
	aero.refresh()
	gearing.refresh()
	roll.refresh()

func has_pending_edits() -> bool:
	return aero.has_pending_edits() or gearing.has_pending_edits() or roll.has_pending_edits()

func _fuel(amount: float) -> void:
	if available():
		player.player_state.set_selected_fuel(amount)

func _depart() -> void:
	if not available() or (focused and has_pending_edits()):
		return
	# Remove the monitor before releasing the stationary car.
	close()
	hardware.hide()
	if practice.session.is_pre_race():
		practice.start_race_from_pits()
	else:
		player.player_state.request_departure()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and hardware.visible:
		var local_ray: Transform3D = screen.global_transform.affine_inverse()
		var origin: Vector3 = local_ray * cockpit.camera.project_ray_origin(event.position)
		var direction: Vector3 = local_ray.basis * cockpit.camera.project_ray_normal(event.position)
		if absf(direction.z) > .0001:
			var distance: float = -origin.z / direction.z
			var point := origin + direction * distance
			if distance > 0 and absf(point.x) <= .48 and absf(point.y) <= .3095:
				open()
				get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if focused and event.keycode == KEY_ESCAPE:
		if saved_setups.overwrite.visible:
			saved_setups.overwrite.hide()
		elif saved_setups.load_confirm.visible:
			saved_setups.load_confirm.hide()
		elif saved_page.visible:
			_open_setup("saved")
		elif roll_page.visible:
			_open_setup("roll")
		elif gearing_page.visible:
			_open_setup("gearing")
		elif fuel_page.visible or wings_page.visible:
			_open_setup("wings" if wings_page.visible else "fuel")
		elif timing_page.visible:
			_home(timing_button)
		elif weather_page.visible:
			_home(weather_button)
		elif setup_page.visible:
			_home()
		else:
			close()
		get_viewport().set_input_as_handled()
	elif not focused and event.keycode in [KEY_ENTER,KEY_KP_ENTER] and available() and cockpit.active and player.driving_enabled:
		open()
		get_viewport().set_input_as_handled()
