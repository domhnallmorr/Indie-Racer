extends SceneTree
## Controlled race-mode measurement using the real AI, vehicle and timing gates.
const IDS := ["Hornish","Lazier","Sharpe","GregRay","Castroneves","DeFerran","Cheever","JaquesLazier","Buhl","MichaelAndretti"]
var laps := 50
var seed_value := 42
var output := "res://builds/indy_clean_air_50_laps.json"
var main
var report := {}
var recorded := {}
var active: Array = []
var maximum_line_error := 0.0
var tyre_wear_enabled := false

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--tyre-wear": tyre_wear_enabled = true
		if arg.begins_with("--laps="): laps = maxi(6,int(arg.get_slice("=",1)))
		if arg.begins_with("--seed="): seed_value = int(arg.get_slice("=",1))
		if arg.begins_with("--output="): output = arg.get_slice("=",1)
	call_deferred("measure")

func record_lap(entry: Dictionary, seconds: float) -> void:
	var identity: String = entry.car.get_meta("roster_entry").id
	if not recorded.has(identity) or recorded[identity].size() >= laps:
		return
	var driver = entry.car.get_node("Driver")
	if tyre_wear_enabled and entry.car.player_state.tyre_condition >= 0.999:
		push_error("Tyre wear did not advance on track: "+identity)
		quit(1)
		return
	var model = driver.performance
	var fraction: float = driver.performance_race_fraction()
	recorded[identity].append({"lap":recorded[identity].size()+1,"lap_s":seconds,
		"elapsed_s":main.lap_timing.clock,"target_s_at_finish":driver.target_lap_s(),
		"weekend_offset":model.weekend,"track_offset":model.track_offset,
		"stint_offset":model.stint,"race_form_offset":model.race_form,
		"trend_offset":model.trend_offset(fraction),"performance_offset":model.offset(false,fraction),
		"race_fraction":fraction,"tyre_set":entry.car.player_state.tyre_set_id,
		"tyre_condition":entry.car.player_state.tyre_condition,
		"tyre_temperature_fraction":entry.car.player_state.tyre_temperature_fraction(),
		"tyre_pace_penalty_s":entry.car.player_state.tyre_pace_penalty_s(),
		"effective_tyre_pace_penalty_s":driver.tyre_pace_penalty_s(),
		"tyre_curve_kind":model.tyre_curve_kind,
		"tyre_curve_offset":model.tyre_curve_offset(entry.car.player_state.tyre_condition),
		"fuel_gal":entry.car.player_state.fuel_gal})
	if recorded[identity].size() == laps/2:
		entry.car.player_state.replace_tyres()
		entry.car.player_state.tyre_warmup_laps = entry.car.player_state.TYRE_WARMUP_LAPS

func save_report(complete: bool) -> void:
	report["complete"] = complete
	report["maximum_line_error_m"] = maximum_line_error
	report["simulation_seconds"] = main.lap_timing.clock
	for car in active:
		var identity: String = car.get_meta("roster_entry").id
		report.drivers[identity]["laps"] = recorded[identity]
	var file = FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()

func measure() -> void:
	root.set_meta("roster_selection",{"file":"res://content/rosters/irl_2001/manifest.json","track_id":"indianapolis","seed":seed_value,"session_mode":"practice","ai_telemetry":false,"player_telemetry":false,"incident_mode":"off","ai_strength":100})
	main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	# Keep production driving/timing/performance active, skip UI and the normal
	# winner-triggered finish so all ten cars can complete the full measurement.
	main.set_process(false)
	main.set_physics_process(false)
	main.get_node("HUD").process_mode = Node.PROCESS_MODE_DISABLED
	main.incidents.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.collision_layer = 0
	main.player.slipstream_enabled = false
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var inactive: Array = []
	report = {"track":"indianapolis","seed":seed_value,"race_laps":laps,"strength":100,
		"tyre_wear_enabled":tyre_wear_enabled,
		"conditions":"Actual race-mode timed laps; ghost cars; traffic, drafting, failures, cautions and pits disabled. Fixed 20-gallon fuel and fully warm tyres. Tyre wear %s. New tyre set at halfway without pit-lane travel. Normal seeded weekend, stint, form and race-distance trends enabled." % ("enabled with each driver's normal seeded wear rate" if tyre_wear_enabled else "disabled; condition held fresh"),
		"physics_hz":Engine.physics_ticks_per_second,"drivers":{}}
	for car in main.ai_cars:
		car.collision_layer = 0
		car.collision_mask = 1
		car.slipstream_enabled = false
		car.dirty_air_enabled = false
		var driver = car.get_node("Driver")
		driver.rivals.clear()
		var entry: Dictionary = car.get_meta("roster_entry")
		if entry.id not in IDS:
			inactive.append(car)
			continue
		assert(driver.profile_ready,driver.profile_error)
		driver.practice_cycle = false
		driver.race_pit_cycle = false
		fixture.place(car,100.0,0.0,100.0)
		# Teleporting out of the practice stall must also release its parked
		# state; otherwise production distance consumption intentionally pauses.
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		car.player_state.stopped_seconds = 0.0
		car.player_state.fuel_gal = 20.0
		car.player_state.tyre_condition = 1.0
		car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
		active.append(car)
		recorded[entry.id] = []
		report.drivers[entry.id] = {"name":entry.driver_name,"race_shape":driver.performance.RACE_SHAPE_NAMES[driver.performance.race_shape],"weekend_offset":driver.performance.weekend,"base_lap_target_s":driver.base_lap_target_s,"tyre_wear_rate":car.player_state.tyre_wear_rate,"tyre_life_m":car.player_state.tyre_life_m}
	# Remove unused opponents from both physical simulation and timing scans.
	main.ai_cars.assign(active)
	main.lap_timing.entries = main.lap_timing.entries.filter(func(e): return e.car in active)
	main.lap_timing.ai_entries = main.lap_timing.entries.duplicate()
	main.lap_timing.player_entries.clear()
	# Keep dormant bodies alive: the production contact filter caches their RIDs.
	for car in inactive: car.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.start_race(laps)
	main.session.incident_mode = "off"
	main.session.show_green()
	main.lap_timing.reset_for_race()
	main.lap_timing.lap_completed.connect(record_lap)
	var last_progress := 0
	var started := Time.get_ticks_msec()
	for tick in range((laps+5)*50*Engine.physics_ticks_per_second):
		var minimum := laps
		for car in active:
			car.player_state.fuel_gal = 20.0
			if not tyre_wear_enabled:
				car.player_state.tyre_condition = 1.0
			car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
			var driver = car.get_node("Driver")
			maximum_line_error = maxf(maximum_line_error,driver.current_line_error)
			minimum = mini(minimum,recorded[car.get_meta("roster_entry").id].size())
		if minimum/5 > last_progress/5:
			last_progress = minimum
			save_report(false)
			print("INDY CLEAN AIR: ",minimum,"/",laps," laps for all ten; simulation=",snappedf(main.lap_timing.clock,0.1),"s wall=",(Time.get_ticks_msec()-started)/1000.0,"s")
		if minimum >= laps:
			main.session.finish_race()
			save_report(true)
			print("INDY CLEAN AIR COMPLETE: ",output)
			fixture.free()
			main.free()
			quit()
			return
		await physics_frame
	save_report(false)
	push_error("Clean-air run timed out before all drivers completed")
	quit(1)
