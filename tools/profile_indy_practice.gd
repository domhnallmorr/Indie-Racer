extends Node
## Full-field practice fixture. Use --track=phoenix or the Indianapolis default. Render without --fixed-fps.
const Instrument = preload("res://tools/profile_texas_start.gd")
var main: Node
var pilot: Node

func _ready() -> void:
	call_deferred("profile")

func percentile(values: Array[float], fraction: float) -> float:
	values.sort()
	return values[mini(values.size()-1,int(values.size()*fraction))]

func swap_script(node: Object, script: Script) -> void:
	var saved := {}
	for property in node.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: saved[property.name] = node.get(property.name)
	node.set_script(script)
	for property in node.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and saved.has(property.name): node.set(property.name,saved[property.name])

func profile() -> void:
	var hz := 120
	var seconds := 60.0
	var warmup := 10.0
	var seed_value := 1180272082
	var layout := "spread"
	var track_id := "indianapolis"
	var output := ""
	var args := OS.get_cmdline_user_args()
	for argument in args:
		if argument.begins_with("--hz="): hz = int(argument.trim_prefix("--hz="))
		if argument.begins_with("--seconds="): seconds = float(argument.trim_prefix("--seconds="))
		if argument.begins_with("--warmup="): warmup = float(argument.trim_prefix("--warmup="))
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
		if argument.begins_with("--seed="): seed_value = int(argument.trim_prefix("--seed="))
		if argument.begins_with("--layout="): layout = argument.trim_prefix("--layout=")
		if argument.begins_with("--track="): track_id = argument.trim_prefix("--track=")
	if not ContentCatalog.tracks.get(track_id,{}).get("available",false) or not ContentCatalog.supports_session(track_id,"practice") or ("--original-road" in args and track_id != "indianapolis"):
		push_error("Unsupported track or road comparison for this practice fixture: "+track_id)
		get_tree().quit(1)
		return
	if output.is_empty():
		output = "user://telemetry/indy_practice_profile.json" if track_id == "indianapolis" else "user://telemetry/"+track_id+"_practice_profile.json"
	assert(hz in [60,120] and seconds >= 2 and warmup >= 0)
	Engine.physics_ticks_per_second = hz
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	get_tree().root.set_meta("roster_selection",{"track_id":track_id,"file":"res://content/rosters/irl_2001/manifest.json","seed":seed_value,"session_mode":"practice","incident_mode":"off"})
	main = load("res://game/main/main.tscn").instantiate()
	get_tree().root.add_child(main)
	if main.ai_cars.is_empty() or main.ai_cars.size() != main.roster.entries.size() or (track_id == "indianapolis" and main.ai_cars.size() != 32):
		push_error("Practice fixture requires the full AI field for "+track_id)
		main.free()
		get_tree().quit(1)
		return
	assert(layout in ["spread","pack"])
	if "--original-road" in args:
		var surface = main.player.track.get_node("RacingSurface")
		var shape = surface.get_child(0).get_child(0)
		shape.shape = surface.mesh.create_trimesh_shape()
	var fixture = load("res://tools/validate_racecraft.gd").new()
	for i in range(main.ai_cars.size()):
		var car = main.ai_cars[i]
		var driver = car.get_node("Driver")
		driver.practice_cycle = false
		driver.race_plan.failure_progress = INF
		var distance: float = 200+i*driver.race_length_m/main.ai_cars.size()
		var lane := 0.0
		if layout == "pack":
			distance = 200+(i/2)*14.0
			lane = -.45 if i%2 == 0 else .45
		fixture.place(car,distance,lane,95)
		driver._update_car_collisions()
	if "--moving-player" in args:
		main.player.set_physics_process(false)
		main.player_state.pit_stall_state = main.player_state.StallState.NONE
		pilot = load("res://game/ai/oval_driver.gd").new()
		pilot.name = "Driver"
		main.player.add_child(pilot)
		var ai_dir: String = main.track_session_file.get_base_dir()+"/ai/"
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ai_dir+"race_line.json"))
		data.racing_corridor = JSON.parse_string(FileAccess.get_file_as_string(ai_dir+"racing_corridor.json"))
		pilot.configure(main.player,data,0)
		pilot.rivals.assign(main.ai_cars)
		fixture.place(main.player,100,0,85)
	fixture.free()
	# Diagnostic isolation switches; regular measurements keep all rendering/audio.
	if "--no-mirror" in args:
		for mirror in main.player.get_node("Cockpit").mirror_views:
			mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if "--no-shadows" in args: main.get_node("Sun").shadow_enabled = false
	if "--no-3d" in args:
		get_tree().root.disable_3d = true
		for viewport in main.find_children("*","SubViewport",true,false): viewport.disable_3d = true
	if "--no-engine-audio" in args:
		for car in [main.player]+main.ai_cars:
			var audio_node: Node = car.get_node_or_null("EngineAudio")
			if audio_node != null:
				audio_node.set_process(false)
				audio_node.set_physics_process(false)
	if "--instrument" in args:
		for car in main.ai_cars:
			swap_script(car,Instrument.TimedCar)
			swap_script(car.get_node("Driver"),Instrument.TimedDriver)
			swap_script(car.get_node("Driver").racecraft,Instrument.TimedRacecraft)
	var warm_tick := Engine.get_physics_frames()
	while Engine.get_physics_frames()-warm_tick < roundi(warmup*hz): await get_tree().physics_frame
	if "--instrument" in args:
		for car in main.ai_cars:
			for node in [car,car.get_node("Driver"),car.get_node("Driver").racecraft]:
				for key in node.costs: node.costs[key] = 0
	var frames: Array[float] = []
	var physics: Array[float] = []
	var process: Array[float] = []
	var draw_calls: Array[float] = []
	var ticks := {}
	var window_sizes := {}
	var last_tick := Engine.get_physics_frames()
	var start_tick := last_tick
	var last := Time.get_ticks_usec()
	var start := last
	var over33 := 0
	var over50 := 0
	var windows := []
	var window_start := start
	var window_frames: Array[float] = []
	print("INDY PROFILE START hz=",hz," seconds=",seconds)
	while Engine.get_physics_frames()-start_tick < roundi(seconds*hz):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now-last)/1000.0
		frames.append(ms)
		window_frames.append(ms)
		if now-window_start >= 10000000:
			windows.append({"end_s":(now-start)/1000000.0,"fps":window_frames.size()*1000000.0/(now-window_start),"p99_ms":percentile(window_frames,.99)})
			window_start = now
			window_frames.clear()
		var size_key := str(DisplayServer.window_get_size())
		window_sizes[size_key] = window_sizes.get(size_key,0)+1
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000)
		process.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000)
		draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var tick := Engine.get_physics_frames()
		ticks[tick-last_tick] = ticks.get(tick-last_tick,0)+1
		last_tick = tick
		last = now
		if ms > 33.333: over33 += 1
		if ms > 50: over50 += 1
	var wall_seconds := (last-start)/1000000.0
	var poses := []
	for car in main.ai_cars:
		poses.append({"name":str(car.name),"position":str(car.global_position),"speed_mps":car.speed_mps,"grounded":car.has_road_support(),"laps":car.get_node("Driver").laps,"lookup_fast_ticks":car.road_lookup_fast_ticks,"lookup_fallback_ticks":car.road_lookup_fallback_ticks})
	var result := {"hz":hz,"seed":seed_value,"cars":main.ai_cars.size(),"track":track_id,"simulation_seconds":(last_tick-start_tick)/float(hz),"wall_seconds":wall_seconds,"rendered":DisplayServer.get_name() != "headless","moving_player":"--moving-player" in args,"player_speed_kph":main.player.speed_mps*3.6,"player_laps":pilot.laps if pilot != null else 0,"original_road":"--original-road" in args,"instrumented":"--instrument" in args,"window_size":str(DisplayServer.window_get_size()),"mean_frame_ms":wall_seconds*1000/frames.size(),"mean_fps":frames.size()/wall_seconds,"p95_frame_ms":percentile(frames,.95),"p99_frame_ms":percentile(frames,.99),"worst_frame_ms":frames[-1],"frames_over_33ms":over33,"frames_over_50ms":over50,"median_physics_monitor_ms":percentile(physics,.5),"ticks_per_frame":ticks,"poses":poses}
	result.physics_engine = ProjectSettings.get_setting("physics/3d/physics_engine","DEFAULT")
	result.total_cars = main.ai_cars.size()+1
	result.layout = layout
	result.note = "%d AI deployed in %s layout. World %d Hz, AI movement %d Hz. Headless FPS measures throughput. Costs are nested and monitors are periodic snapshots." % [result.cars,layout,hz,preload("res://game/ai/update_clock.gd").physics_hz()]
	result.road_lookup = main.player.track.has_meta("ai_road_lookup") and preload("res://game/vehicle/indy_road_lookup.gd").enabled()
	result.swept_movement = result.road_lookup and preload("res://game/vehicle/indy_road_lookup.gd").swept_movement_enabled()
	result.swept_ticks = 0
	result.swept_queries = 0
	result.swept_limit_ticks = 0
	for car in main.ai_cars:
		result.swept_ticks += car.swept_movement_ticks
		result.swept_queries += car.swept_movement_queries
		result.swept_limit_ticks += car.swept_movement_limit_ticks
	result.median_process_monitor_ms = percentile(process,.5)
	result.telemetry_enabled = not "--no-telemetry" in args
	result.mirror_enabled = not "--no-mirror" in args
	result.sorted_frame_times_ms = frames.duplicate()
	result.p999_frame_ms = percentile(frames,.999)
	result.median_draw_calls = percentile(draw_calls,.5)
	result.window_sizes = window_sizes
	result.ten_second_windows = windows
	result.diagnostics = {"no_3d":"--no-3d" in args,"no_shadows":"--no-shadows" in args,"no_engine_audio":"--no-engine-audio" in args}
	result.ai_visual_batches = main.ai_cars[0].has_meta("visual_batches")
	result.ai_update_hz = preload("res://game/ai/update_clock.gd").physics_hz()
	result.speed_plan_updates = main.ai_cars.map(func(car): return car.get_node("Driver").speed_plan_updates)
	result.steering_plan_updates = main.ai_cars.map(func(car): return car.get_node("Driver").steering_plan_updates)
	result.planning_full_rate_safety = main.ai_cars[0].get_node("Driver").planning_full_rate_safety
	result.speed_plan_hz = main.ai_cars[0].get_node("Driver").speed_plan_hz
	result.steering_plan_hz = main.ai_cars[0].get_node("Driver").steering_plan_hz
	result.ai_update_counts = main.ai_cars.map(func(car): return car.get_node("Driver").simulation_tick)
	result.wake_sample_hz = preload("res://game/vehicle/slipstream_sampler.gd").sample_hz
	result.profile_planner_modes = main.ai_cars.map(func(car): return car.get_node("Driver").get_profile_planner_status().mode)
	result.ai_draft_scales = main.ai_cars.map(func(car): return car.ai_draft_scale)
	if "--instrument" in args:
		var costs := {}
		for car in main.ai_cars:
			for node in [car,car.get_node("Driver"),car.get_node("Driver").racecraft]:
				for key in node.costs:
					if key != "ticks": costs[key] = costs.get(key,0.0)+node.costs[key]/float(maxi(1,car.costs.ticks))/1000
		result.field_cost_ms_per_tick = costs
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file == null:
		push_error("Cannot save Indy profile to "+output)
		main.free()
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(result,"  "))
	file.close()
	print("INDY PROFILE RESULT ",JSON.stringify(result))
	print("Indy profile saved: ",ProjectSettings.globalize_path(output))
	main.free()
	get_tree().quit()



