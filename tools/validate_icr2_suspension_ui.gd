extends SceneTree
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var track_id := "texas" if "--texas" in OS.get_cmdline_user_args() else "indianapolis"
	root.set_meta("roster_selection",{"track_id":track_id,"session_mode":"private_testing","seed":123})
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	root.add_child(main)
	await process_frame
	var car = main.player
	car.set_physics_process(false)
	var monitor = main.get_node("PitMonitor")
	monitor.open()
	monitor._open_roll()
	var ui = monitor.roll
	var rates = car.sim.suspension.rate_model
	check(ui.mechanical_controls.visible and car._suspension_owns_support(),"Independent setup replaces balance-only slider in Indy travel mode")
	check(ui.front_bar.value == 100 and ui.rear_bar.value == 100 and rates.independent_bars,"Existing tune defaults to 100% reference bars")
	var original_shocks: Array = Array(rates.reference_shocks)
	for i in range(4): check(ui.shocks[i].value == original_shocks[i] and ui.cambers[i].value == 0,"Neutral defaults retain accepted shocks and tyre grip")
	var settings := {"bars":[1.25,.5],"shocks":[95.0,55.0,75.0,65.0],"cambers":[1.5,-2.0,1.0,-1.5]}
	ui.front_bar.get_line_edit().text = "125"
	ui.rear_bar.get_line_edit().text = "50"
	for i in range(4):
		ui.shocks[i].get_line_edit().text = str(settings.shocks[i])
		ui.cambers[i].get_line_edit().text = str(settings.cambers[i])
	ui._apply()
	check(Array(rates.bar_scales) == settings.bars and Array(rates.shock_settings) == settings.shocks and Array(rates.camber_deg) == settings.cambers,"UI applies all three setup groups")
	car.load_suspension_setup(main.track_session_file)
	check(Array(rates.bar_scales) == settings.bars and Array(rates.shock_settings) == settings.shocks and Array(rates.camber_deg) == settings.cambers,"All corner settings persist")
	car._update_visual_grounding(1.0/120)
	for i in range(4):
		var expected: Basis = Basis(Vector3.BACK,deg_to_rad(settings.cambers[i])*(1.0 if i%2 == 0 else -1.0))*car.suspension_wheel_bases[i]
		check(car.suspension_wheels[i].basis.is_equal_approx(expected),"Visual camber signs and corner order match setup")
	car.save_suspension_enabled(false,false)
	car._update_visual_grounding(1.0/120)
	for i in range(4): check(car.suspension_wheels[i].basis.is_equal_approx(car.suspension_wheel_bases[i]),"Comparison restores reference wheel orientation")
	car.load_suspension_setup(main.track_session_file)
	check(car._suspension_owns_support(),"Legacy saved comparison flags cannot disable current player suspension")
	ui.refresh()
	for child in ui.get_children():
		check(not child is CheckBox,"Retired model switches are absent")
	check(Array(rates.camber_deg) == settings.cambers,"Comparison preserves camber tune")
	var bars_before: Vector2 = rates.effective(car.sim.p,car.sim.vehicle_mass_kg).bars
	car.save_roll_setup(.6)
	car.load_suspension_setup(main.track_session_file)
	check(rates.effective(car.sim.p,car.sim.vehicle_mass_kg).bars == bars_before,"Saved bar reference survives changes to comparison balance")
	car.save_roll_setup(.5)
	check(car.save_suspension_enabled(true,true,1,1,{"cambers":[6,0,0,0]}) == ERR_INVALID_PARAMETER,"Invalid corner tuning is rejected")
	var saved := ConfigFile.new()
	saved.load("user://mechanical_setups.cfg")
	check(saved.get_value(main.track_session_file,"camber_deg_fl_fr_rl_rr") == settings.cambers,"Rejected tuning cannot overwrite saved setup")
	car.sim.u = 5
	check(car.save_suspension_enabled(true,true,1,1,settings) == ERR_UNAVAILABLE,"Driving blocks pit setup edits")
	ui._process(0)
	check(not ui.front_bar.editable and not ui.shocks[0].editable and not ui.cambers[0].editable,"Pit controls disable while moving")
	car.sim.u = 0
	# Record a tuned row and verify values, not just column count.
	car.telemetry.record(car,1.0/120,Vector3.ZERO,Vector3.UP,Vector3(0,0,9.81),1,true,Vector3.ZERO)
	car.telemetry.stop()
	var file := FileAccess.open(car.telemetry.path,FileAccess.READ)
	var header := file.get_csv_line()
	var last := PackedStringArray()
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() <= 1: continue
		check(row.size() == header.size(),"Telemetry remains aligned")
		last = row
	check(float(last[header.find("front_bar_scale")]) == 1.25 and float(last[header.find("rear_bar_scale")]) == .5,"Telemetry records independent bars")
	check(float(last[header.find("fl_shock_setting")]) == 95 and float(last[header.find("fr_camber_deg")]) == -2,"Telemetry records applied corner tuning")
	saved.set_value(main.track_session_file,"bar_scales_front_rear",[-1,1])
	saved.set_value(main.track_session_file,"shock_settings_fl_fr_rl_rr",[101,50,50,50])
	saved.set_value(main.track_session_file,"camber_deg_fl_fr_rl_rr",[0,"invalid",0,0])
	saved.save("user://mechanical_setups.cfg")
	car.load_suspension_setup(main.track_session_file)
	check(rates.bar_scales == PackedFloat64Array([1,1]) and Array(rates.shock_settings) == original_shocks and rates.camber_deg == PackedFloat64Array([0,0,0,0]),"Malformed saved groups fall back to safe defaults")
	ui.refresh()
	ui._apply()
	for i in range(3): await process_frame
	check(ui.get_parent().size.x >= ui.mechanical_controls.get_combined_minimum_size().x,"Corner setup fits monitor width")
	check(ui.get_parent().get_v_scroll_bar().max_value > ui.get_parent().size.y,"All setup rows are reachable through scrolling")
	car.load_suspension_setup("res://content/tracks/michigan/session.json")
	ui.refresh()
	check(ui.mechanical_controls.visible and car._suspension_owns_support(),"Michigan exposes the current suspension controls")
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("ICR2 SETUP UI PASSED: editing, persistence, visual camber, comparison, validation, telemetry and layout.")
	quit(0 if failures.is_empty() else 1)
