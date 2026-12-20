extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280,720)
	# Start from known defaults even when the local player has saved a weekend.
	root.set_meta("roster_selection",preload("res://game/main/weekend_preferences.gd").DEFAULTS.duplicate())
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu._on_race_weekend_pressed()
	for frame in range(5):
		await process_frame
	var panel: Control = menu.get_node("Center/WeekendSetup/Panel")
	var fits := Rect2(Vector2.ZERO,Vector2(root.size)).encloses(panel.get_global_rect())
	var defaults := is_equal_approx(menu.fuel_select.value,35.0)
	defaults = defaults and is_equal_approx(menu.strength_select.value,100.0)
	defaults = defaults and menu.incident_select.selected == 2
	defaults = defaults and not menu.incident_scale.button_pressed
	for i in range(menu.track_select.item_count):
		if menu.track_select.get_item_metadata(i) == "indianapolis":
			menu.track_select.select(i)
	menu.laps_select.value = 100
	menu.incident_scale.button_pressed = true
	var scaling: bool = "50%" in menu.incident_scale.text
	menu.incident_select.select(1)
	menu.strength_select.value = 120
	var strength_label: bool = menu.strength_label.text == "AI STRENGTH: 120"
	menu.fuel_select.value = 3
	menu._on_setup_continue_pressed()
	var summary: bool = "3 gal tank" in menu.race_summary.text
	summary = summary and "AI strength: 120" in menu.race_summary.text
	summary = summary and "Punctures, spins and debris: 50%" in menu.race_summary.text
	var saved: bool = root.get_meta("roster_selection").ai_strength == 120
	saved = saved and root.get_meta("roster_selection").incident_mode == "ai_only"
	saved = saved and root.get_meta("roster_selection").scale_incidents_with_race_length
	# Launch stores laps too; avoid changing scenes in this UI-only check.
	var selection: Dictionary = root.get_meta("roster_selection")
	selection["race_laps"] = 100
	print("SETUP bounds=",panel.get_global_rect()," fits=",fits," default=",defaults," summary=",summary," scaling=",scaling)
	menu.free()
	root.set_meta("return_to_weekend",true)
	menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	var restored: bool = menu.strength_select.value == 120 and "AI strength: 120" in menu.race_summary.text
	restored = restored and menu.incident_select.selected == 1
	restored = restored and menu.incident_scale.button_pressed and "50%" in menu.incident_scale.text
	menu.free()
	print("STRENGTH label=",strength_label," saved=",saved," restored=",restored)
	quit(0 if fits and defaults and summary and strength_label and saved and restored and scaling else 1)
