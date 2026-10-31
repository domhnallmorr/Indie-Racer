extends SceneTree
## Six live cars, matched clean-air profiles; no scripted passing requests.
const HZ := 120
var frames: Array = []
var diagnostics: Array = []
var cars: Array = []
var previous: Array[float] = []
var progress: Array[float] = []
var contacts: Array[int] = []
var walls: Array[int] = []
var completed: Dictionary = {}

func _initialize() -> void: call_deferred("record")
func option(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"+key+"="): return arg.substr(key.length()+3)
	return fallback

func diagnose(driver) -> Dictionary:
	var craft = driver.racecraft
	var nearest: Dictionary = {}
	for other in craft.nearby:
		if other.gap > 0 and absf(other.lateral-craft.own.y) < 5 and (nearest.is_empty() or other.gap < nearest.gap): nearest = other
	var result := {"car":str(driver.car.name),"speed_mps":driver.car.speed_mps,"profile_mps":driver.profile_speed,
		"requested_mps":driver.requested_speed,"reason":driver.traffic_reason,"lane":craft.lane,"target_lane":craft.target_lane,
		"state":craft.state,"wait":craft.passing_wait_reason,"tow":driver.car.slipstream_strength,
		"building_run":is_instance_valid(craft.tow_run_car),"actions":[]}
	if nearest.is_empty(): return result
	result["leader"] = str(nearest.car.name)
	result["gap_m"] = nearest.gap
	result["closing_mps"] = driver.car.speed_mps-nearest.car.speed_mps
	driver.groove_speed.begin_planning()
	for candidate in [-1.0,1.0]:
		for hold in [0.0,.5,1.0,1.5,2.0,2.5]:
			var forecast: Dictionary = driver.groove_speed.attack_forecast(driver,candidate,nearest.car,nearest.gap,hold)
			result.actions.append({"lane":candidate,"hold_s":hold,"clear":craft.lane_clear(driver,candidate,nearest.car),
				"fits":craft._lane_change_fits_before_corner(driver,candidate,hold),"forecast":forecast})
	driver.groove_speed.end_planning()
	return result

func record() -> void:
	Engine.physics_ticks_per_second = HZ
	var scenario := option("scenario","equal")
	var mode := option("planner-mode","active")
	var draft_scale := float(option("draft-scale","1.5"))
	var seconds := clampf(float(option("seconds","60")),5,300)
	var output := option("output","res://builds/indy_run/"+scenario+".json")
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
	for identity in ["Castroneves","Dismore","GregRay","Sharpe","DeFerran","Hornish"]: cars.append(main.get_node("AI_"+identity))
	for car in main.ai_cars:
		if car not in cars:
			car.process_mode = Node.PROCESS_MODE_DISABLED
			car.collision_layer = 0
			car.slipstream_enabled = false
	await physics_frame
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	var first = cars[0].get_node("Driver")
	var length: float = first.race_length_m
	var start: float = first.race_distances[1720]
	for i in range(cars.size()):
		var car = cars[i]
		var driver = car.get_node("Driver")
		resetter.reset(car)
		car.ai_draft_scale = draft_scale
		driver.practice_cycle = false
		driver.race_pit_cycle = false
		driver.race_plan.failure_progress = INF
		driver.rivals.assign(cars)
		driver.performance.enabled = false
		driver.pace_scale = 1.015 if (scenario == "faster_second" and i == 1) or (scenario == "faster_third" and i == 2) else 1.0
		driver.base_lap_target_s = driver.reference_lap_s
		driver.baseline_speed_scale = 1
		driver.strength_speed_scale = 1
		car.high_speed_acceleration_scale = 1
		car.player_state.request_departure()
		car.player_state.is_in_pit_lane = false
		car.player_state.is_in_pit_speed_zone = false
		car.player_state.fuel_gal = 20
		car.player_state.tyre_condition = 1
		car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
		fixture.place(car,start-22.0*i,0,100)
		driver.car_ghost = false
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		driver.requested_speed = 100
		contacts.append(0)
		walls.append(0)
		previous.append(driver.racecraft.coordinates(driver,car).x)
		progress.append(-22.0*i)
		if not driver.set_profile_planner_mode(mode,output.get_base_dir().path_join(scenario+"_logs")):
			push_error("Cannot configure requested planner mode")
			quit(1)
			return
		car.wall_impact.connect(func(_impact: Dictionary): walls[i] += 1)
	main.session.start_practice()
	for tick in range(int(seconds*HZ)+1):
		if tick>0: await physics_frame
		var samples: Array = []
		for i in range(cars.size()):
			var car = cars[i]
			var driver = car.get_node("Driver")
			var craft = driver.racecraft
			var position: Vector2 = craft.coordinates(driver,car)
			progress[i] += fposmod(position.x-previous[i]+length*.5,length)-length*.5
			previous[i] = position.x
			if car.car_contact_this_step: contacts[i]+=1
			if tick%12 == 0:
				samples.append({"progress_m":progress[i],"lateral_m":position.y,"speed_mps":car.speed_mps,"profile_mps":driver.profile_speed,
					"requested_mps":driver.requested_speed,"tow":car.slipstream_strength,"lane":craft.lane,"target_lane":craft.target_lane,
					"state":craft.state,"reason":driver.traffic_reason,"wait":craft.passing_wait_reason,"passes":craft.passes,"attempts":craft.attempts,
					"aborts":craft.aborted,"blocked":craft.lane_change_blocked})
			for j in range(i):
				var pair := str(i)+">"+str(j)
				if progress[i]>progress[j]+7 and not completed.has(pair): completed[pair] = float(tick)/HZ
		if tick%12 == 0: frames.append({"time_s":float(tick)/HZ,"cars":samples})
		if tick%HZ == 0:
			var snapshot: Array = []
			for car in cars: snapshot.append(diagnose(car.get_node("Driver")))
			diagnostics.append({"time_s":float(tick)/HZ,"cars":snapshot})
		if tick%(30*HZ) == 0: print("TRAIN ",scenario," t=",float(tick)/HZ," progress=",progress)
	var summary := {"scenario":scenario,"planner_mode":mode,"ai_draft_scale":draft_scale,"draft_line_seeking_enabled":cars[0].get_node("Driver").racecraft.draft_line_seeking_enabled,"run_actions_enabled":mode == "active" and "--indy-run-actions" in OS.get_cmdline_user_args(),"duration_s":seconds,"contact_steps":contacts,"wall_events":walls,"progress_m":progress,"completed_pair_passes":completed}
	var result := {"schema_version":1,"setup":"Six cars 22 m apart; identical warm tyres/fuel/clean-air calibration except +1.5% nominated follower pace. Live production physics/tow/contact/planning, seed 42. Completed-pair times mark first 7 m of longitudinal clearance, not a completed merge.","ids":cars.map(func(car): return str(car.name)),"summary":summary,"frames":frames,"diagnostics":diagnostics}
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file == null: quit(1);return
	file.store_string(JSON.stringify(result))
	file.close()
	print("TRAIN RESULT ",JSON.stringify(summary))
	fixture.free()
	resetter.free()
	main.free()
	quit(0)
