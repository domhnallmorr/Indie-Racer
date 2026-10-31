extends SceneTree
## Isolated flying-start duel using production AI, movement, tow and contacts.
## --headless --fixed-fps 120 --script tools/record_indy_duel.gd -- --laps=3
const HZ := 120
const SAMPLE_EVERY := 12
const NativeAi = preload("res://game/ai/native_ai.gd")
var frames: Array = []
var events: Array = []
var active: Array = []
var previous: Array = []
var progress: Array = []
var signatures: Array = []
var contacts: Array = []
var walls: Array = []
var contact_events: Array = []

func _initialize() -> void:
	call_deferred("record")

func option(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"+key+"="):
			return arg.substr(key.length()+3)
	return fallback

func rounded(value: float) -> float:
	return snappedf(value,.001)

func record() -> void:
	Engine.physics_ticks_per_second = HZ
	var laps := clampi(int(option("laps","3")),1,20)
	var car_count := clampi(int(option("cars","2")),2,3)
	var output := option("output","res://builds/indy_duel/trace.json" if car_count == 2 else "res://builds/indy_three/trace.json")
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
	active = [main.get_node("AI_Dare"),main.get_node("AI_Fisher")]
	if car_count == 3:
		active.append(main.get_node("AI_Boat"))
	for car in main.ai_cars:
		if car not in active:
			car.process_mode = Node.PROCESS_MODE_DISABLED
			car.collision_layer = 0
			car.slipstream_enabled = false
	# Align t=0 with the pre-update signal so each later sample follows a full step.
	await physics_frame
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var first = active[0].get_node("Driver")
	var length: float = first.race_length_m
	var start: float = first.race_distances[1620]
	var drivers: Array = []
	for i in range(active.size()):
		contacts.append(0)
		walls.append(0)
		var car = active[i]
		var driver = car.get_node("Driver")
		driver.practice_cycle = false
		driver.race_pit_cycle = false
		driver.race_plan.failure_progress = INF
		driver.rivals.assign(active)
		driver.groove_speed.attack_forecast_enabled = "--no-attack-forecast" not in OS.get_cmdline_user_args()
		driver.groove_speed.tow_run_enabled = "--no-tow-run" not in OS.get_cmdline_user_args()
		driver.pace_scale = [1.02,.99,.98][i]
		car.player_state.request_departure()
		car.player_state.is_in_pit_lane = false
		car.player_state.is_in_pit_speed_zone = false
		car.player_state.fuel_gal = 20.0
		car.player_state.tyre_condition = 1.0
		car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
		fixture.place(car,start+45.0*i,0,94-i)
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		var position: Vector2 = driver.racecraft.coordinates(driver,car)
		previous.append(position.x)
		progress.append(position.x-start)
		signatures.append("")
		drivers.append({"id":str(car.name),"name":str(car.get_meta("driver_name",car.name)),"pace_scale":driver.pace_scale})
		car.wall_impact.connect(func(_impact: Dictionary): walls[i] += 1)
	main.session.start_practice()
	var finished := false
	var last_time := 0.0
	for tick in range(laps*90*HZ+1):
		# physics_frame resumes before node updates: tick N observes N completed steps.
		if tick > 0:
			await physics_frame
		var time_s := float(tick)/HZ
		last_time = time_s
		var samples: Array = []
		for i in range(active.size()):
			var car = active[i]
			var driver = car.get_node("Driver")
			var craft = driver.racecraft
			var pos: Vector2 = craft.coordinates(driver,car)
			progress[i] += fposmod(pos.x-float(previous[i])+length*.5,length)-length*.5
			previous[i] = pos.x
			if car.car_contact_this_step:
				contacts[i] += 1
				contact_events.append({"t":rounded(time_s),"car":i,"speed_kph":rounded(car.speed_mps*3.6),"lateral_m":rounded(pos.y)})
			var signature := str([craft.state,craft.target_lane,craft.lane_change_blocked,craft.traffic_target_name(),driver.traffic_reason,craft.attempts,craft.passes,craft.aborted,craft.passing_wait_reason])
			if signature != signatures[i]:
				events.append({"t":rounded(time_s),"car":i,"state":craft.state,"lane":craft.target_lane,"blocked":craft.lane_change_blocked,"target":craft.traffic_target_name(),"reason":driver.traffic_reason,"attempts":craft.attempts,"passes":craft.passes,"aborts":craft.aborted,"pass_wait":craft.passing_wait_reason,"gap_m":rounded(fposmod(craft.coordinates(driver,craft.opponent).x-pos.x+length*.5,length)-length*.5) if is_instance_valid(craft.opponent) else 0.0,"closing_mps":rounded(car.speed_mps-craft.opponent.speed_mps) if is_instance_valid(craft.opponent) else 0.0})
				signatures[i] = signature
			if tick % SAMPLE_EVERY == 0:
				var p: Vector3 = car.track.to_local(car.global_position)
				samples.append([rounded(progress[i]),rounded(pos.y),rounded(p.x),rounded(p.z),rounded(car.speed_mps*3.6),rounded(craft.lane),rounded(craft.target_lane),rounded(craft.lane_lateral(driver,craft.target_lane,0)),craft.state,driver.traffic_reason,craft.corner_id,int(craft.lane_change_blocked),rounded(car.slipstream_strength),rounded(driver.requested_speed*3.6),craft.attempts,craft.passes,craft.aborted,craft.traffic_target_name(),rounded(car.player_state.fuel_gal)])
				samples[-1].append(rounded(driver.profile_speed*3.6))
		if samples.size() == active.size():
			frames.append([rounded(time_s),samples])
		if tick % (30*HZ) == 0:
			print("INDY EXPERIMENT t=",time_s," progress_m=",progress)
		if tick % SAMPLE_EVERY == 0 and float(progress.min()) >= laps*length:
			finished = true
			break
	var track: Array = []
	for j in range(0,first.race.size(),8):
		var low: Vector3 = first.racecraft.inner[j]
		var high: Vector3 = first.racecraft.outer[j]
		track.append([rounded(low.x),rounded(low.z),rounded(high.x),rounded(high.z),rounded(first.race_distances[j])])
	var result := {"schema":1,"seed":42,"laps":laps,"physics_hz":HZ,"sample_hz":10,"length_m":length,"start_distance_m":start,"drivers":drivers,"track":track,"columns":["progress_m","lateral_m","x_m","z_m","speed_kph","lane","target_lane","target_lateral_m","state","traffic_reason","corner","blocked","tow","requested_kph","attempts","passes","aborts","target","fuel_gal"],"frames":frames,"events":events,"summary":{"finished":finished,"duration_s":last_time,"contact_steps":contacts,"wall_events":walls,"progress_m":progress},"setup":"Flying start near T4 exit; Fisher starts 45 m ahead; Dare pace 1.02, Fisher 0.99. Production AI/movement/tow/contact logic, seed 42, warm tyres and 20 gal initial fuel. Pit cycles and incidents disabled. Distance measured from the experiment start, not the scoring line."}
	if car_count == 3:
		result.setup = "Flying start near T4 exit: Dare at 0 m (pace 1.02), Fisher 45 m ahead (0.99), Boat 90 m ahead (0.98). Production AI/movement/tow/contact logic, seed 42, warm tyres and 20 gal initial fuel. Pit cycles and incidents disabled. Distance measured from the experiment start, not the scoring line."
	result["attack_forecast_enabled"] = "--no-attack-forecast" not in OS.get_cmdline_user_args()
	result["tow_run_enabled"] = "--no-tow-run" not in OS.get_cmdline_user_args()
	result.columns.append("pace_before_traffic_kph")
	result["groove_speed_config"] = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/groove_speed.json"))
	result["contact_events"] = contact_events
	result["ai_kernels"] = NativeAi.report()
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file == null:
		push_error("Cannot write "+output)
		quit(1)
		return
	file.store_string(JSON.stringify(result))
	file.close()
	print("INDY DUEL RESULT ",JSON.stringify(result.summary)," events=",events.size()," frames=",frames.size())
	fixture.free()
	main.free()
	quit(0 if finished and NativeAi.failures == 0 else 1)
