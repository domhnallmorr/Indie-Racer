extends Node
## Session-only field A/B switches for profile selection and AI draft strength.
var badge: Label
var refresh_elapsed := 0.0

func _ready() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 90
	add_child(canvas)
	badge = Label.new()
	badge.position = Vector2(16,90)
	badge.add_theme_font_size_override("font_size",18)
	badge.add_theme_color_override("font_shadow_color",Color.BLACK)
	badge.add_theme_constant_override("shadow_offset_x",2)
	badge.add_theme_constant_override("shadow_offset_y",2)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(badge)
	_refresh()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		var drivers := get_tree().get_nodes_in_group("indy_profile_drivers")
		if drivers.is_empty(): return
		if event.ctrl_pressed:
			var boosted := false
			for driver in drivers:
				if driver.car.ai_draft_scale > 1.0: boosted = true
			for driver in drivers:
				driver.car.ai_draft_scale = 1.0 if boosted else 1.5
			_refresh()
			get_viewport().set_input_as_handled()
			return
		var active := false
		for driver in drivers:
			if driver.get_profile_planner_status().mode == "active": active = true
		for driver in drivers:
			driver.set_profile_planner_mode("off" if active else "active")
		_refresh()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	refresh_elapsed += delta
	if refresh_elapsed >= .5:
		refresh_elapsed = 0.0
		_refresh()

func _refresh() -> void:
	var drivers := get_tree().get_nodes_in_group("indy_profile_drivers")
	badge.visible = not drivers.is_empty()
	var active := 0
	var boosted := 0
	for driver in drivers:
		if driver.get_profile_planner_status().mode == "active": active += 1
		if driver.car.ai_draft_scale > 1.0: boosted += 1
	badge.text = "AI: Existing | F9: profile planner" if active == 0 else "AI: Profile planner (%d/%d) | F9: existing AI" % [active,drivers.size()]
	badge.text += "\nAI draft: +50% | Ctrl+F9: normal draft" if boosted > 0 else "\nAI draft: normal | Ctrl+F9: +50% draft"
	badge.modulate = Color.WHITE if active == 0 else Color(1,.85,.3)
