extends SceneTree

const Dashboard = preload("res://game/ui/cockpit_dashboard.gd")

var failures: Array[String] = []



func check(ok: bool, message: String) -> void:

	if not ok: failures.append(message)



func key(car: Node, code: int, echo := false, physical := false) -> void:

	var event := InputEventKey.new()

	if physical: event.physical_keycode = code

	else: event.keycode = code

	event.pressed = true

	event.echo = echo

	car._unhandled_input(event)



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

	car.driving_enabled = true

	var suspension = car.sim.suspension

	var rates = suspension.rate_model

	rates.set_icr2_setup([1,1],rates.reference_shocks,[0,0,0,0])

	car.sim.u = 75

	car.sim.v = 1.2

	car.sim.yaw_rate = .3

	car.sim.gear = 5

	suspension.roll = .012

	suspension.pitch = -.003

	suspension.heave_velocity_mps = .02

	suspension.initialized = true

	suspension.sampled = true

	suspension.compression = PackedFloat64Array([.01,.02,.03,.04])

	var prior_bars: Vector2 = rates.effective(car.sim.p,car.sim.vehicle_mass_kg).bars

	key(car,KEY_K)

	var new_bars: Vector2 = rates.effective(car.sim.p,car.sim.vehicle_mass_kg).bars

	check(is_equal_approx(rates.bar_scales[0],1.05) and rates.bar_scales[1] == 1,"Front stiffer key changes only front setting")

	check(new_bars.x > prior_bars.x and new_bars.y == prior_bars.y,"Live adjustment reaches the physical network immediately")

	check(car.sim.u == 75 and car.sim.v == 1.2 and car.sim.yaw_rate == .3 and car.sim.gear == 5,"Adjustment preserves car/driveline motion")

	check(suspension.roll == .012 and suspension.pitch == -.003 and suspension.heave_velocity_mps == .02 and suspension.initialized and suspension.sampled and suspension.compression[3] == .04,"Adjustment preserves suspension integration and road samples")

	key(car,KEY_K,true)

	check(is_equal_approx(rates.bar_scales[0],1.05),"Auto-repeat does not run the setting away")

	key(car,KEY_J)

	key(car,KEY_U)

	check(is_equal_approx(rates.bar_scales[0],1) and is_equal_approx(rates.bar_scales[1],.95),"Front/rear softer keys are independent")

	key(car,KEY_I,false,true)

	check(is_equal_approx(rates.bar_scales[1],1),"Rear stiffer key supports physical-key fallback")

	check(not FileAccess.file_exists("user://mechanical_setups.cfg"),"Live adjustment does not silently overwrite saved pit setup")

	car.player_state.session.session_type = car.player_state.session.SessionType.RACE

	key(car,KEY_I)

	check(is_equal_approx(rates.bar_scales[1],1.05),"Live controls work in a race while moving")

	car.driving_enabled = false

	key(car,KEY_K)

	check(is_equal_approx(rates.bar_scales[0],1),"Menu driving lock blocks bar controls")

	car.driving_enabled = true

	car.human_controlled = false

	check(not car.adjust_live_bar(0,1),"AI cannot use player adjustment")

	car.human_controlled = true

	suspension.wheel_travel_enabled = false

	check(not car.adjust_live_bar(0,1),"Comparison mode blocks live bars")

	suspension.wheel_travel_enabled = true

	check(not car.adjust_live_bar(-1,1) and not car.adjust_live_bar(0,2),"Invalid commands are rejected")

	for i in range(30): car.adjust_live_bar(0,1)

	check(rates.bar_scales[0] == 1.5,"Stiffer endpoint clamps at 150%")

	for i in range(30): car.adjust_live_bar(1,-1)

	check(rates.bar_scales[1] == .5 and rates.effective(car.sim.p,car.sim.vehicle_mass_kg).bars.y > 0,"Softer endpoint clamps at 50% without disconnecting bar")

	check(rates.normalize_saved_bars([0,2]) == PackedFloat64Array([.5,1.5]),"Old wide-range saves clamp to new endpoints")

	check(rates.normalize_saved_bars([1.01,.99]) == PackedFloat64Array([1,1]),"Old fine-step saves round to nearest click")


	check(not rates.valid_bar_settings([1.01,1]),"Off-grid new setup settings are rejected")

	var dashboard = car.get_node("Cockpit").dashboard_view.get_child(0)

	var data: Dictionary = dashboard.sample_readouts()

	check(data.bars_active and data.front_bar == 1.5 and data.rear_bar == .5,"LCD samples actual live settings")

	check(Dashboard.bar_fill_width(.5) == 0 and Dashboard.bar_fill_width(1) == 80 and Dashboard.bar_fill_width(1.5) == 160,"LCD empty/reference/full lengths agree with 50/100/150%")

	check(Dashboard.bar_fill_width(1.05) > Dashboard.bar_fill_width(1),"Each stiffer step lengthens LCD bar")

	suspension.enabled = false

	check(not dashboard.sample_readouts().bars_active,"Inactive model hides unsupported LCD readings")

	suspension.enabled = true

	car.reset_dynamics()

	check(rates.bar_scales[0] == 1.5 and rates.bar_scales[1] == .5,"Car reset retains session adjustments")

	rates.set_icr2_setup([.5,1],rates.shock_settings,rates.camber_deg)

	for i in range(20): car.adjust_live_bar(0,1)

	check(is_equal_approx(rates.bar_scales[0],1.5),"Exactly twenty clicks span the whole adjustment range")

	# Pit Apply persists the live tune; subsequent profile loads recover it.

	car.player_state.session.session_type = car.player_state.session.SessionType.PRIVATE_TESTING

	car.player_state.pit_stall_state = car.player_state.StallState.STOPPED
	check(car.save_suspension_enabled(true,true,1,1,{"bars":[.45,1]}) == ERR_INVALID_PARAMETER,"Out-of-range pit setting is rejected")

	rates.set_icr2_setup([1.05,.95],rates.shock_settings,rates.camber_deg)

	var monitor = main.get_node("PitMonitor")

	monitor.open()

	monitor._open_roll()

	check(monitor.roll.front_bar.value == 105 and monitor.roll.rear_bar.value == 95,"Pit controls retain live click positions")

	monitor.roll._apply()

	car.load_suspension_setup(main.track_session_file)

	check(is_equal_approx(rates.bar_scales[0],1.05) and is_equal_approx(rates.bar_scales[1],.95),"Saved live click positions reload")
	var other_track := "indianapolis" if track_id == "texas" else "texas"
	car.load_suspension_setup("res://content/tracks/"+other_track+"/session.json")
	check(rates.bar_scales == PackedFloat64Array([1,1]) and dashboard.sample_readouts().bars_active,"Other supported track starts with its own default bars")
	car.load_suspension_setup(main.track_session_file)
	check(is_equal_approx(rates.bar_scales[0],1.05) and is_equal_approx(rates.bar_scales[1],.95),"Track-specific saved bars survive switching supported tracks")

	car.load_suspension_setup("res://content/tracks/michigan/session.json")

	check(car.adjust_live_bar(0,1) and dashboard.sample_readouts().bars_active,"Michigan supports live bars and their cockpit display")

	# Optional rendered LCD for visual review when run with a graphics driver.

	if DisplayServer.get_name() != "headless":

		car.load_suspension_setup(main.track_session_file)

		rates.set_icr2_setup([.75,1.25],rates.reference_shocks,[0,0,0,0])

		dashboard.readouts = dashboard.sample_readouts()

		dashboard.readouts.speed = 330

		dashboard.readouts.gear = "6"

		dashboard.readouts.current = "0:38.450"

		dashboard.readouts.last = "0:38.610"

		dashboard.readouts.best = "0:38.450"

		dashboard.queue_redraw()

		car.get_node("Cockpit").dashboard_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS

		await RenderingServer.frame_post_draw

		DirAccess.make_dir_recursive_absolute("res://tmp/live_bar_review")

		car.get_node("Cockpit").dashboard_view.get_texture().get_image().save_png("res://tmp/live_bar_review/lcd.png")

	for failure in failures: push_error(failure)

	if failures.is_empty(): print("LIVE ANTI-ROLL BARS PASSED: input, race adjustment, motion continuity, bounds, persistence and LCD.")

	quit(0 if failures.is_empty() else 1)

