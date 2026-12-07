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
	menu._on_race_pressed()
	check(menu.race_setup_select.item_count == 4,"Pre-race picker lists saved setups")
	for i in range(menu.race_setup_select.item_count):
		if menu.race_setup_select.get_item_text(i) == "Race": menu.race_setup_select.select(i)
	menu._preview_race_setup(menu.race_setup_select.selected)
	check(not menu.race_setup_dialog.get_ok_button().disabled,"Valid race setup can start")
	for i in range(3): await process_frame
	print("Race picker size=",menu.race_setup_dialog.size)
	check(menu.race_setup_dialog.size.y <= 720,"Race picker fits screen")
	# Use the actual launch path, including setup metadata transfer.
	current_scene = menu
	menu._start_race_with_setup()
	await process_frame
	await process_frame
	var race_main = current_scene
	race_main.player.set_physics_process(false)
	check(Setups.capture(race_main.player) == race,"Race starts with chosen complete setup")
	check(race_main.player.save_aero_setup("speedway",4,4) == ERR_UNAVAILABLE,"Setup adjustment stays blocked during race")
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
