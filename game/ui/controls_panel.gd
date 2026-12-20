extends PanelContainer

const BroadcastCard = preload("res://game/ui/broadcast_settings_card.tscn")
const KEYBOARD_GROUPS := {
	"DRIVING": [
		["W / S", "Throttle / brake"],
		["A / D", "Steer"],
		["Q / E", "Shift down / up"],
		["M", "Automatic / manual"],
		["V / N", "Reverse / neutral"],
		["R", "Reset to pit box or grid"],
	],
	"CAMERAS": [
		["1–4", "Exterior cameras"],
		["Right / 5", "Cockpit camera"],
		["Left", "TV trackside camera"],
		["Insert", "Activate Race Director. Manual camera shortcuts take over."],
		["6 / 7", "Previous / next opponent outside cockpit"],
		["Page Up", "Cycle T-cam / nose / rear camera"],
		["Page Down", "Chase selected car (player or AI)"],
		["Numpad + / −", "Next car ahead / behind, including pits"],
	],
	"COCKPIT": [
		["2 / 4 / 6 / 8", "Seat down / left / right / up (hold to repeat)"],
		["[ / ]", "Adjust field of view"],
		["Home", "Reset seat position and field of view"],
		["F1–F6", "Lap timing / standings / relative / fuel / tyres / loads"],
		["Wheel buttons", "Assign screen navigation in Wheel & Pedals. Up / Down scroll the standings."],
	],
	"RACE TOOLS": [
		["Esc / P", "Pause, open Instant replay or resume. Esc closes panels first."],
		["F12 / 9 / F10", "Session menu / timing / controls"],
		[", / .", "Fuel mix down (richer) / up (leaner). F4 shows fuel and range."],
		["F8", "Call a test caution during a race"],
		["F7", "Toggle 8× fast forward during AI qualifying runs. Normal speed resumes for your turn."],
		["J / K · U / I", "Indy anti-roll bars. Front / rear softer or stiffer, 5% per press (50–150%). Pit setup Apply saves the settings."],
	],
}

@export var broadcast_style := false
var practice: Node
var shell: Control
var wheel_host: MarginContainer
var wheel_panel: PanelContainer
var menu_wheel: CanvasLayer
var differential_fields: Array[SpinBox] = []

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	if broadcast_style:
		_build_broadcast_layout()
		call_deferred("_embed_wheel_setup")
		return
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.025,.04,.06,.72)
	style.set_content_margin_all(18)
	add_theme_stylebox_override("panel",style)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var layout := HBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation",24)
	scroll.add_child(layout)
	var help := VBoxContainer.new()
	help.custom_minimum_size.x = 360
	layout.add_child(help)
	var title := Label.new()
	title.text = "DRIVING & CAMERA"
	title.add_theme_font_size_override("font_size",18)
	help.add_child(title)
	if is_instance_valid(practice) and practice.player.physics_ready:
		_add_rear_differential(help)
	if is_instance_valid(practice) and practice.player.physics_ready:
		_add_driving_assists(help)
	var guide := Label.new()
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.text = "W / S\nThrottle / brake\n\nA / D\nSteer\n\nQ / E\nShift down / up\n\nM\nAutomatic / manual\n\nV / N\nReverse / neutral\n\nR\nReset to pit box or grid\n\n1–4\nExterior cameras\n\nRight arrow / 5\nCockpit camera\n\n6 / 7 (outside cockpit)\nPrevious / next opponent\n\nLeft arrow\nTV trackside camera\n\nPage Up\nCycle T-cam / nose / rear camera\n\nPage Down\nChase selected car (player or AI)\n\nNumpad + / -\nNext car ahead / behind (includes pits)\n\nCockpit: 2 / 4 / 6 / 8\nSeat down / left / right / up (hold to repeat)\n\nCockpit: [ / ] FOV\nHome resets cockpit position and FOV"
	guide.text += "\n\nEsc / P\nPause or resume. Esc closes open panels first. Choose Instant replay while paused to review the last ten minutes."
	guide.text += "\n\nF12 / 9 / F10\nSession menu / timing / controls"
	guide.text += "\n\nF1 / F2 / F3 / F4 / F5 / F6\nLap Timing / Standings / Relative / Fuel / Tyres / Loads"
	guide.text += "\n\nFuel mix (F4) in all sessions\nComma for richer, period for leaner.\nBoth can be assigned to wheel buttons."
	guide.text += "\n\nWheel screen controls\nAssign Next / Previous screen and Screen up / down\nin wheel setup. Screens wrap through F1–F6.\nUp / down scroll the Standings screen."
	guide.text += "\n\nInsert\nActivate Race Director. Manual camera shortcuts take over."
	guide.text += "\n\nF8\nCall a test caution during a race"
	guide.text += "\n\nF7 (qualifying)\nToggle 8× fast forward during AI runs.\nNormal speed resumes for your turn."
	guide.text += "\n\nIndy anti-roll bars (while driving)\nJ / K: front softer / stiffer\nU / I: rear softer / stiffer\n5% per press (50–150%); live settings on cockpit LCD.\nPit setup Apply saves the current settings."
	guide.add_theme_font_size_override("font_size",14)
	help.add_child(guide)
	wheel_host = MarginContainer.new()
	wheel_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wheel_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(wheel_host)
	call_deferred("_embed_wheel_setup")

func _build_broadcast_layout() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	add_child(layout)
	var keyboard: PanelContainer = BroadcastCard.instantiate()
	keyboard.custom_minimum_size.x = 340
	layout.add_child(keyboard)
	keyboard.get_node("Layout/Heading").text = "KEYBOARD CONTROLS"
	var guide: VBoxContainer = keyboard.get_node("Layout/Scroll/Content")
	var scroll: ScrollContainer = guide.get_parent()
	scroll.focus_mode = Control.FOCUS_ALL
	scroll.draw_focus_border = true
	scroll.gui_input.connect(func(event: InputEvent):
		var direction := int(event.is_action_pressed("ui_page_down")) - int(event.is_action_pressed("ui_page_up"))
		if scroll.has_focus() and direction != 0:
			scroll.scroll_vertical += roundi(scroll.size.y) * direction
			scroll.accept_event()
	)
	for group in KEYBOARD_GROUPS:
		var heading := Label.new()
		heading.theme_type_variation = &"BroadcastSettingsSection"
		heading.text = group
		guide.add_child(heading)
		for binding in KEYBOARD_GROUPS[group]:
			var plate := PanelContainer.new()
			plate.theme_type_variation = &"BroadcastSettingsReadout"
			guide.add_child(plate)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			plate.add_child(row)
			var key := Label.new()
			key.theme_type_variation = &"BroadcastSettingsValue"
			key.custom_minimum_size.x = 100
			key.text = binding[0]
			row.add_child(key)
			var description := Label.new()
			description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			description.add_theme_font_size_override("font_size", 14)
			description.text = binding[1]
			row.add_child(description)
	wheel_host = MarginContainer.new()
	wheel_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wheel_host.size_flags_stretch_ratio = 2.0
	layout.add_child(wheel_host)

func _add_rear_differential(parent: Control) -> void:
	var sim = practice.player.sim
	var heading := Label.new()
	heading.text = "REAR DIFFERENTIAL (SESSION)"
	parent.add_child(heading)
	for field in [["RearDiffDrive","Drive locking (%)",sim.rear_diff_drive_lock*100,100],
		["RearDiffCoast","Coast locking (%)",sim.rear_diff_coast_lock*100,100],
		["RearDiffPreload","Preload (Nm)",sim.rear_diff_preload_nm,sim.MAX_REAR_DIFF_PRELOAD_NM]]:
		var row := HBoxContainer.new()
		parent.add_child(row)
		var caption := Label.new()
		caption.text = field[1]
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(caption)
		var amount := SpinBox.new()
		amount.name = field[0]
		amount.min_value = 0
		amount.max_value = field[3]
		amount.step = 5
		amount.value = field[2]
		differential_fields.append(amount)
		amount.value_changed.connect(func(_value: float):
			sim.set_rear_differential(differential_fields[0].value/100,differential_fields[1].value/100,differential_fields[2].value)
		)
		row.add_child(amount)
	var hint := Label.new()
	hint.text = "Drive: power applied. Coast: engine braking.\nMore locking limits rear wheel-speed difference.\nAll three at 0 = open; defaults are 30 / 10 / 20."
	hint.add_theme_font_size_override("font_size",13)
	parent.add_child(hint)

func _add_driving_assists(parent: Control) -> void:
	var heading := Label.new()
	heading.text = "DRIVING ASSISTS (%)"
	parent.add_child(heading)
	var fields := {
		"assistance_strength": "Master strength",
		"steering_assistance": "Speed steering help",
		"stability_assistance": "Stability control",
		"traction_control": "Traction control",
		"anti_lock_brakes": "Anti-lock brakes",
	}
	for key in fields:
		var row := HBoxContainer.new()
		parent.add_child(row)
		var caption := Label.new()
		caption.text = fields[key]
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(caption)
		var amount := SpinBox.new()
		amount.name = key
		amount.min_value = 0
		amount.max_value = 100
		amount.step = 5
		amount.value = practice.player.sim.p[key]*100.0
		amount.value_changed.connect(func(value: float): practice.player.sim.p[key] = value/100.0)
		row.add_child(amount)
	var hint := Label.new()
	hint.text = "Changes apply this session.\nSpeed steering help: 100% reduces travel at speed.\n0% gives fixed full steering travel at all speeds.\nFor oversteer: stability and traction at 0%."
	hint.add_theme_font_size_override("font_size",13)
	parent.add_child(hint)

func _embed_wheel_setup() -> void:
	if is_instance_valid(menu_wheel):
		wheel_panel = menu_wheel.panel
	elif is_instance_valid(practice) and is_instance_valid(practice.player.wheel_input):
		wheel_panel = practice.player.wheel_input.panel
	else:
		return
	if not is_instance_valid(wheel_panel):
		return
	var old_parent := wheel_panel.get_parent()
	old_parent.remove_child(wheel_panel)
	wheel_host.add_child(wheel_panel)
	wheel_panel.position = Vector2.ZERO
	wheel_panel.custom_minimum_size = Vector2(0,0)
	wheel_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wheel_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wheel_panel.show()
