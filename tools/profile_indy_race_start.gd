extends Node
## Natural formation and green-flag launch. No forced green or field placement.
## Use --no-telemetry in every run. Rendered FPS requires no --fixed-fps flag.
const Instrument = preload("res://tools/profile_texas_start.gd")
const NativeAi = preload("res://game/ai/native_ai.gd")
var main: Node
var pilot: Node
var initial_tick := 0
var green_tick := -1
var instrumented := false
var verify := false
var checkpoints := []
var support_losses := 0
var wall_impacts := 0
var car_contacts := 0
var formation_costs := {}
var cost_start_tick := 0

func _ready() -> void:
	call_deferred("profile")

func swap_script(node: Object, script: Script) -> void:
	var saved := {}
	for property in node.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: saved[property.name] = node.get(property.name)
	node.set_script(script)
	for property in node.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and saved.has(property.name): node.set(property.name,saved[property.name])

func reset_costs() -> void:
	cost_start_tick = Engine.get_physics_frames()
	for car in main.ai_cars:
		for node in [car,car.get_node("Driver"),car.get_node("Driver").racecraft]:
			for key in node.costs: node.costs[key] = 0

func costs() -> Dictionary:
	var result := {}
	var ticks := maxi(1,Engine.get_physics_frames()-cost_start_tick)
	for car in main.ai_cars:
		for node in [car,car.get_node("Driver"),car.get_node("Driver").racecraft]:
			for key in node.costs:
				if key != "ticks": result[key] = result.get(key,0.0)+node.costs[key]/float(ticks)/1000.0
	return result

func capture_tick() -> void:
	var tick := Engine.get_physics_frames()-initial_tick
	if main.session.status == main.session.Status.RUNNING and green_tick < 0:
		green_tick = tick
		if instrumented:
			formation_costs = costs()
			# This inherited total timer only covers RUNNING, not formation.
			formation_costs.erase("total")
			reset_costs()
		print("INDY START GREEN simulation_seconds=",tick/120.0)
	if not verify: return
	for car in main.ai_cars:
		if tick > 120 and not car.has_road_support(): support_losses += 1
		if car.car_contact_this_step: car_contacts += 1
		if not car.wall_impact_this_step.is_empty(): wall_impacts += 1
	if tick%120 != 0: return
	var poses := []
	for car in [main.player]+main.ai_cars:
		var driver = car.get_node("Driver")
		var p: Vector3 = car.global_position
		poses.append([p.x,p.y,p.z,car.rotation.y,car.speed_mps,int(driver.mode),driver.index,driver.racecraft.lane,driver.racecraft.target_lane,int(driver.car_ghost)])
	checkpoints.append({"tick":tick,"poses":poses})

func summarize(frames: Array, physics: Array, draws: Array) -> Dictionary:
	if frames.is_empty(): return {}
	var elapsed := 0.0
	var over33 := 0
	var over50 := 0
	for ms: float in frames:
		elapsed += ms
		if ms > 33.333: over33 += 1
		if ms > 50: over50 += 1
	frames.sort()
	physics.sort()
	draws.sort()
	return {"frames":frames.size(),"wall_seconds":elapsed/1000,"fps":frames.size()*1000.0/elapsed,"p95_ms":frames[int(frames.size()*.95)],"p99_ms":frames[int(frames.size()*.99)],"worst_ms":frames[-1],"over33":over33,"over50":over50,"physics_monitor_ms":physics[physics.size()/2],"draw_calls":draws[draws.size()/2]}

func profile() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds := 30.0
	var output := "res://builds/indy_pack_performance/start.json"
	for argument in args:
		if argument.begins_with("--seconds="): seconds = float(argument.trim_prefix("--seconds="))
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	if not "--no-telemetry" in args:
		push_error("This fixture requires --no-telemetry")
		get_tree().quit(1)
		return
	instrumented = "--instrument" in args
	verify = "--verify" in args
	Engine.physics_ticks_per_second = 120
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	get_tree().root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":1180272082,"session_mode":"race","race_laps":20,"incident_mode":"off","ai_telemetry":false})
	main = load("res://game/main/main.tscn").instantiate()
	get_tree().root.add_child(main)
	for car in main.ai_cars:
		if car.get_node("Driver").diagnostic != null:
			push_error("AI telemetry must be disabled")
			get_tree().quit(1)
			return
	if main.ai_cars.size() != 32 or main.player.telemetry.is_recording():
		push_error("Fixture requires 33 cars and disabled player telemetry")
		get_tree().quit(1)
		return
	main.player.set_physics_process(false)
	pilot = load("res://game/ai/oval_driver.gd").new()
	pilot.name = "Driver"
	main.player.add_child(pilot)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/race_line.json"))
	data.racing_corridor = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/racing_corridor.json"))
	pilot.configure(main.player,data,0)
	pilot.rivals.assign(main.ai_cars)
	pilot.start_formation(pilot.racecraft.coordinates(pilot,main.player).y,main.track_data.pace_speed_kph,main.player_grid_slot/2)
	main.session.green_flag.connect(pilot.release_to_race)
	if instrumented:
		for car in main.ai_cars:
			swap_script(car,Instrument.TimedCar)
			swap_script(car.get_node("Driver"),Instrument.TimedDriver)
			swap_script(car.get_node("Driver").racecraft,Instrument.TimedRacecraft)
	initial_tick = Engine.get_physics_frames()
	if instrumented: reset_costs()
	get_tree().physics_frame.connect(capture_tick)
	var phase_data := {"formation":{"frames":[],"physics":[],"draws":[]},"green":{"frames":[],"physics":[],"draws":[]}}
	var last := Time.get_ticks_usec()
	var start := last
	while (green_tick < 0 or Engine.get_physics_frames()-initial_tick-green_tick < roundi(seconds*120)) and Engine.get_physics_frames()-initial_tick < 36000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if Engine.get_physics_frames()-initial_tick > 120:
			var phase: Dictionary = phase_data.green if green_tick >= 0 else phase_data.formation
			phase.frames.append((now-last)/1000.0)
			phase.physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000)
			phase.draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		last = now
		if now-start > 600000000: break
	get_tree().physics_frame.disconnect(capture_tick)
	var sampled_ticks := Engine.get_physics_frames()-initial_tick-green_tick if green_tick >= 0 else 0
	var completed := green_tick >= 0 and sampled_ticks >= roundi(seconds*120)
	var result := {"cars":33,"ai_telemetry":false,"player_telemetry":false,"hz":120,"completed":completed,"green_at_sim_seconds":green_tick/120.0,"green_sample_seconds":sampled_ticks/120.0,"rendered":DisplayServer.get_name() != "headless","instrumented":instrumented,"verify":verify,"window_size":str(DisplayServer.window_get_size()),"seed":1180272082,"note":"Natural formation/green, autopiloted player physics, normal mirrors/shadows/audio. Headless timing is throughput. Costs are nested, monitors are periodic snapshots."}
	for phase in phase_data: result[phase] = summarize(phase_data[phase].frames,phase_data[phase].physics,phase_data[phase].draws)
	result.ai_kernels = NativeAi.report()
	result.ai_update_hz = preload("res://game/ai/update_clock.gd").physics_hz()
	result.ai_updates = []
	result.ai_simulated_seconds = []
	for car in main.ai_cars:
		result.ai_updates.append(car.get_node("Driver").simulation_tick)
		result.ai_simulated_seconds.append(car.get_node("Driver").simulated_seconds)
	result.player_updates = pilot.simulation_tick
	result.player_simulated_seconds = pilot.simulated_seconds
	result.cost_unit = "milliseconds per 120 Hz engine physics tick, summed across AI; nested timers"
	result.slipstream_sample_hz = preload("res://game/vehicle/slipstream_sampler.gd").sample_hz
	result.slipstream_samples = []
	for car in [main.player]+main.ai_cars: result.slipstream_samples.append(car.slipstream_sampler.sample_count)
	if instrumented:
		result.formation_costs = formation_costs
		result.green_costs = costs()
	if verify:
		result.checkpoints = checkpoints
		result.support_losses = support_losses
		result.wall_impacts = wall_impacts
		result.car_contacts = car_contacts
	var poses := []
	for car in main.ai_cars: poses.append({"grounded":car.has_road_support(),"speed":car.speed_mps,"position":str(car.global_position),"ghost":car.get_meta("pit_ghost",false),"lookup_fast":car.road_lookup_fast_ticks,"lookup_fallback":car.road_lookup_fallback_ticks})
	result.poses = poses
	var output_path := ProjectSettings.globalize_path(output)
	DirAccess.make_dir_recursive_absolute(output_path.get_base_dir())
	var file := FileAccess.open(output_path,FileAccess.WRITE)
	if file == null:
		push_error("Cannot save "+output)
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(result,"  "))
	file.close()
	print("INDY START RESULT ",JSON.stringify({"formation":result.formation,"green":result.green,"green_at":result.green_at_sim_seconds,"instrumented":instrumented,"verify":verify}))
	main.free()
	get_tree().quit(0 if completed and NativeAi.failures == 0 else 1)
