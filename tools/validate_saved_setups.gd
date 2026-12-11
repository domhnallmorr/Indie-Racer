extends SceneTree
const Setups = preload("res://game/vehicle/saved_setups.gd")
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Run with an isolated APPDATA, as this exercises real persisted setup files.
	root.size = Vector2i(1280,720)
	root.set_meta("roster_selection",{"track_id":"michigan","session_mode":"private_testing","seed":123})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var car = main.player
	car.set_physics_process(false)
	var key: String = main.track_session_file
	check(car.can_adjust_aero(),"Parked car can use setup library")
	var monitor = main.get_node("PitMonitor")
	car.get_node("Cockpit").activate()
	monitor.open()
	monitor.setup_button.pressed.emit()
	monitor.saved_button.pressed.emit()
	var page = monitor.saved_setups
	check(monitor.saved_page.visible and monitor.saved_button.button_pressed,"Saved Setups opens from the tab bar")
	page.title_edit.text = "Qualifying"
	car.save_aero_setup("speedway",5,6)
	car.player_state.set_selected_fuel(-30)
	page._save()
	var qualifying := Setups.read(key,"Qualifying")
	check(not qualifying.is_empty() and qualifying.front_wing_deg == 5,"Save through pit UI")
	car.save_aero_setup("speedway",9,10)
	car.save_gearing_setup(3.5,[3.0,2.4,1.9,1.5,1.2,.9])
	car.save_roll_setup(.55)
	car.save_suspension_enabled(true,true,1.25,1.5,{"bars":[1.1,.9],"shocks":[50,55,60,65],"cambers":[1,-1,2,-2]})
	car.player_state.set_selected_fuel(30)
	page.title_edit.text = "Race"
	page._save()
	var race := Setups.read(key,"Race")
	check(race != qualifying and Setups.names(key).size() == 2,"Separate named snapshots")
	check(Setups.names("another-track").is_empty(),"Track isolation")
	page.title_edit.text = "Race"
	page._save()
	check(page.overwrite.visible,"Overwrite requires confirmation")
	page.overwrite.hide()
	monitor.refresh_editors()
	monitor.wings_button.pressed.emit()
	monitor.aero.front.value = 11
	monitor.gearing_button.pressed.emit()
	monitor.wings_button.pressed.emit()
	check(monitor.aero.front.value == 11 and monitor.has_pending_edits(),"Switching tabs preserves unapplied edits")
	monitor._process(0)
	check(monitor.depart.disabled and monitor.wings_button.text == "Aero *","Pending edits are flagged before leaving the pits")
	monitor.saved_button.pressed.emit()
	page.choices.select(0)
	page.choices.item_selected.emit(0)
	check(page.comparison_values[3].text == "5.00°","Saved tab previews selected setup before loading")
	page.load_button.pressed.emit()
	check(page.load_confirm.visible and Setups.capture(car) == race,"Loading warns before replacing unapplied edits")
	page.load_confirm.hide()
	page.load_confirm.confirmed.emit()
	check(Setups.capture(car) == qualifying,"Complete qualifying snapshot restored")
	check(monitor.aero.front.value == 5 and not monitor.has_pending_edits(),"Loading refreshes tab controls and clears pending edits")
	page.choices.select(1)
	page.choices.item_selected.emit(1)
	page.load_button.pressed.emit()
	check(Setups.capture(car) == race,"Complete race snapshot restored")
	car.player_state.fuel_capacity_gal = 3
	check(Setups.apply(car,race) == OK and car.player_state.fuel_gal == 3,"Saved fuel respects reduced race tank capacity")
	car.player_state.fuel_capacity_gal = 35
	Setups.apply(car,race)
	var legacy := race.duplicate(true)
	legacy.dynamic_roll_pitch = false
	legacy.wheel_travel = false
	check(Setups.save(key,"Legacy",legacy) == OK,"Old comparison snapshot remains readable")
	check(Setups.load_in_pits(car,key,"Legacy") == OK and car._suspension_owns_support(),"Old snapshot loads tuning with current suspension enabled")
	check(Setups.capture(car) == race,"Legacy flags preserve the remaining setup")
	var bad := race.duplicate(true)
	bad.forward_ratios = [1,2]
	check(Setups.apply(car,bad) == ERR_INVALID_DATA and Setups.capture(car) == race,"Bad snapshot has no partial effects")
	check(Setups.save(key,"",race) == ERR_INVALID_PARAMETER,"Blank name rejected")
	car.sim.u = 10
	check(Setups.load_in_pits(car,key,"Qualifying") == ERR_UNAVAILABLE,"Moving load blocked")
	car.sim.u = 0
	car.player_state.session.session_type = car.player_state.session.SessionType.RACE
	check(Setups.load_in_pits(car,key,"Qualifying") == ERR_UNAVAILABLE,"Live race load blocked")
	for i in range(3): await process_frame
	check(monitor.panel.get_global_rect().size.y <= 720,"Saved setup monitor fits screen")
	main.free()
	root.set_meta("return_to_weekend",true)
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	menu._on_race_pressed()
	await process_frame
	await process_frame
	var race_main = current_scene
	var race_monitor = race_main.get_node("PitMonitor")
	var race_player = race_main.player
	var race_state = race_main.player_state
	var driver = race_main.ai_cars[0].get_node("Driver")
	for i in range(30): await physics_frame
	check(race_main.session.is_pre_race() and race_state.inside_stall() and race_monitor.focused,
		"Race loads in the pit stall with the monitor open")
	check(not race_state.engine_running and race_main.pace_car.phase == race_main.pace_car.Phase.PARKED and driver.simulation_tick == 0,
		"Player, pace car and AI wait for Start Race")
	check(race_monitor.depart.text.begins_with("Start Race"),"Monitor offers Start Race")
	check(race_monitor.panel.get_global_rect().end.y <= root.size.y,"Start Race fits on the pit monitor")
	race_monitor.close_button.pressed.emit()
	check(not race_monitor.focused and race_monitor.available(),"Monitor can be closed and reopened before the race")
	race_monitor.open()
	race_monitor.setup_button.pressed.emit()
	race_monitor.saved_button.pressed.emit()
	var race_page = race_monitor.saved_setups
	for i in range(race_page.choices.item_count):
		if race_page.choices.get_item_text(i) == "Race": race_page.choices.select(i)
	race_page.choices.item_selected.emit(race_page.choices.selected)
	race_page.load_button.pressed.emit()
	check(Setups.capture(race_player) == race,"Saved setup loads in the pre-race monitor")
	race_monitor.fuel_button.pressed.emit()
	race_monitor.fuel_minus.pressed.emit()
	var start_fuel: float = race_state.fuel_gal
	check(start_fuel < race.fuel_gal,"Pre-race fuel can be adjusted")
	race_monitor.wings_button.pressed.emit()
	race_monitor.aero.front.value = 11
	race_monitor._process(0)
	check(race_monitor.depart.disabled,"Unapplied setup edits disable Start Race")
	race_monitor.depart.pressed.emit()
	check(race_main.session.is_pre_race(),"Unapplied edits prevent launch")
	race_monitor.refresh_editors()
	race_monitor._process(0)
	race_monitor.depart.pressed.emit()
	check(race_main.session.status == race_main.session.Status.FORMATION and not race_monitor.focused and not race_monitor.available(),
		"Start Race closes the monitor and begins formation")
	var grid_pose: Transform3D = race_main.track_data.grid_transform(race_main.player_grid_slot)
	check(race_main.get_node("MileOval").to_local(race_player.global_position).is_equal_approx(grid_pose.origin),
		"Player joins the assigned grid slot")
	check(race_state.engine_running and race_state.pit_stall_state == race_state.StallState.NONE, "Player can drive from the grid")
	check(race_main.rolling_start != null and race_main.rolling_start.cars[race_main.player_grid_slot] == race_player,
		"Rolling start uses the assigned grid order")
	var expected_setup := race.duplicate(true)
	expected_setup.fuel_gal = start_fuel
	check(Setups.capture(race_player) == expected_setup,"Formation uses the setup and fuel from the stall")
	check(race_main.player.save_aero_setup("speedway",4,4) == ERR_UNAVAILABLE,"Setup adjustment stays blocked during race")
	for i in range(30): await physics_frame
	check(driver.simulation_tick > 0 and race_main.pace_car.progress > 0.0, "AI and pace car move after Start Race")
	race_main.free()
	# A fresh session still loads the latest applied track setup from disk.
	root.set_meta("roster_selection",{"track_id":"michigan","session_mode":"private_testing","seed":123})
	main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.player.set_physics_process(false)
	check(Setups.capture(main.player) == race,"Loaded setup persists across sessions")
	main.free()
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("SAVED SETUPS PASSED: full snapshots, persistence, pit UI, overwrite, validation, restrictions and pre-race launch.")
	quit(0 if failures.is_empty() else 1)
