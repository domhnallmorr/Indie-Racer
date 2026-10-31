extends SceneTree
## Deterministic 32-car planning stress snapshots; CPU time, not rendered FPS.
class TimedGroove extends "res://game/ai/groove_speed.gd":
	var forecast_us := 0
	var forecast_calls := 0
	func attack_forecast(driver, candidate: float, leader: Node3D, gap: float, hold_s: float = 0.0) -> Dictionary:
		var start := Time.get_ticks_usec()
		var result := super.attack_forecast(driver,candidate,leader,gap,hold_s)
		forecast_us += Time.get_ticks_usec()-start
		forecast_calls += 1
		return result

func _initialize() -> void:
	call_deferred("profile")

func option(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"+key+"="): return arg.substr(key.length()+3)
	return fallback

func profile() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var drivers: Array = []
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		var saved := {}
		for property in driver.groove_speed.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: saved[property.name] = driver.groove_speed.get(property.name)
		driver.groove_speed.set_script(TimedGroove)
		for property in driver.groove_speed.get_property_list():
			if saved.has(property.name): driver.groove_speed.set(property.name,saved[property.name])
		driver.groove_speed.attack_forecast_enabled = "--without-forecasts" not in OS.get_cmdline_user_args()
		driver.rivals.assign(main.ai_cars)
		drivers.append(driver)
	var results: Array = []
	for layout in ["queue","two_wide","spread"]:
		var times: Array[float] = []
		for i in range(drivers.size()):
			var driver = drivers[i]
			var start: float = driver.race_distances[760]
			var distance: float = start+i*12.0
			var lane := 0.0
			if layout == "two_wide":
				distance = start+(i/2)*14.0
				lane = -.6 if i%2 == 0 else .6
			elif layout == "spread": distance = fposmod(start+i*driver.race_length_m/drivers.size(),driver.race_length_m)
			driver.car.player_state.request_departure()
			driver.car.player_state.is_in_pit_lane = false
			driver.car.player_state.is_in_pit_speed_zone = false
			fixture.place(driver.car,distance,lane,100-i*.3)
			driver.requested_speed = driver.car.speed_mps+2
			driver.desired_speed_kph = 390
			driver.car.slipstream_strength = .9
			driver.car.slipstream_drag_reduction = .081
			driver.car.slipstream_speed_fraction = .025
			driver.groove_speed.forecast_us = 0
			driver.groove_speed.forecast_calls = 0
		for tick in range(12):
			var start := Time.get_ticks_usec()
			for driver in drivers:
				driver.racecraft.opponent = null
				driver.racecraft.cooldown_s = 0
				driver.simulation_tick += 4
				driver.simulated_seconds += 1.0/15.0
				driver.racecraft.update(driver,1.0/15.0)
			times.append((Time.get_ticks_usec()-start)/1000.0)
		var forecast_us := 0
		var calls := 0
		for driver in drivers:
			forecast_us += driver.groove_speed.forecast_us
			calls += driver.groove_speed.forecast_calls
		times.sort()
		var report := {"layout":layout,"cars":drivers.size(),"ticks":times.size(),"field_median_ms":times[times.size()/2],"field_max_ms":times[-1],"forecast_total_ms":forecast_us/1000.0,"forecast_calls":calls}
		results.append(report)
		print("ATTACK CPU ",JSON.stringify(report))
	var output := option("output","res://builds/attack_forecast_cpu.json")
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"  "))
	fixture.free()
	main.free()
	quit()
