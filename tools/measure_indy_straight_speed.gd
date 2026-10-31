extends SceneTree
## Real steering/movement, equal fuel/tyres, no rivals. Compare --baseline and
## --force-tow to isolate the acceleration tune from normal race variation.
const IDS := ["Hornish","Castroneves","DeFerran","Boat","McGehee","Hattori","Herb","Witherill"]
var output := "res://builds/indy_straight_speed.json"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.get_slice("=",1)
	call_deferred("measure")

func measure() -> void:
	var baseline := "--baseline" in OS.get_cmdline_user_args()
	var forced_tow := "--force-tow" in OS.get_cmdline_user_args()
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"session_mode":"practice","ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	main.set_physics_process(false)
	main.get_node("HUD").process_mode = Node.PROCESS_MODE_DISABLED
	main.incidents.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.collision_layer = 0
	main.player.slipstream_enabled = false
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var active: Array = []
	var stats := {}
	for car in main.ai_cars:
		var identity: String = car.get_meta("roster_entry").id
		car.slipstream_enabled = false
		car.dirty_air_enabled = false
		car.collision_layer = 0
		car.collision_mask = 1
		var driver = car.get_node("Driver")
		driver.rivals.clear()
		if identity not in IDS and "--all-drivers" not in OS.get_cmdline_user_args():
			car.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		driver.practice_cycle = false
		driver.race_pit_cycle = false
		driver.performance.enabled = false
		if baseline: car.high_speed_acceleration_scale = 1.0
		fixture.place(car,100,0,100)
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		active.append(car)
		stats[identity] = {"peak_kph":0.0,"minimum_kph":1000.0,"max_line_error_m":0.0,"samples":0,"speed_sum":0.0,"acceleration_scale":car.high_speed_acceleration_scale,"straight_trait":car.straight_trait}
		stats[identity]["lap_times_s"] = []
		stats[identity]["previous_index"] = driver.index
		stats[identity]["last_crossing_s"] = -1.0
	main.session.start_practice()
	for tick in range(220*Engine.physics_ticks_per_second):
		for car in active:
			var lap_data: Dictionary = stats[car.get_meta("roster_entry").id]
			var driver = car.get_node("Driver")
			var seconds := float(tick)/Engine.physics_ticks_per_second
			if driver.index < driver.race.size()/4 and lap_data.previous_index > driver.race.size()*3/4:
				if lap_data.last_crossing_s >= 80.0: lap_data.lap_times_s.append(seconds-lap_data.last_crossing_s)
				lap_data.last_crossing_s = seconds
			lap_data.previous_index = driver.index
			car.player_state.fuel_gal = 20.0
			car.player_state.tyre_condition = 1.0
			car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
			if forced_tow:
				# A maximum-wake diagnostic, not a claim about a normal following
				# gap. Production smoothing/steering/planning still run each tick.
				car.slipstream_strength = 1.0
				car.slipstream_speed_fraction = pow(.91,-1.0/3.0)-1.0
			if tick < 80*Engine.physics_ticks_per_second: continue
			var s: Dictionary = stats[car.get_meta("roster_entry").id]
			s.peak_kph = maxf(s.peak_kph,car.speed_mps*3.6)
			s.minimum_kph = minf(s.minimum_kph,car.speed_mps*3.6)
			s.max_line_error_m = maxf(s.max_line_error_m,car.get_node("Driver").current_line_error)
			s.speed_sum += car.speed_mps*3.6
			s.samples += 1
		if tick > 0 and tick % (60*Engine.physics_ticks_per_second) == 0:
			print("INDY STRAIGHT progress_s=",tick/Engine.physics_ticks_per_second)
		await physics_frame
	for identity in stats:
		stats[identity]["mean_kph"] = stats[identity].speed_sum/stats[identity].samples
		stats[identity].erase("speed_sum")
	var report := {"baseline_acceleration":baseline,"forced_maximum_tow":forced_tow,"strength":100,"fuel_gal":20,"warmup_s":80,"measurement_s":140,"physics_hz":Engine.physics_ticks_per_second,"drivers":stats}
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	print("INDY STRAIGHT RESULT ",JSON.stringify(report))
	fixture.free()
	main.free()
	quit()
