extends SceneTree
## Paired flying-field / isolated-car experiment. No production tuning changes.
const HZ := 120
var frames: Array = []
func _initialize() -> void: call_deferred("run")
func option(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"+key+"="): return arg.substr(key.length()+3)
	return fallback

func run() -> void:
	Engine.physics_ticks_per_second = HZ
	var variant := option("variant","pack")
	var seed_value := int(option("seed","42"))
	var seconds := float(option("seconds","240"))
	var output := option("output","res://builds/indy_spread_diagnosis/"+variant+".json")
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":seed_value,"session_mode":"practice","ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	main.set_physics_process(false)
	main.get_node("HUD").process_mode = Node.PROCESS_MODE_DISABLED
	main.incidents.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.collision_layer = 0
	main.player.slipstream_enabled = false
	await physics_frame
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	var cars: Array = main.ai_cars.duplicate()
	# Indianapolis historical grid order, followed by a single-file flying start.
	cars.sort_custom(func(a,b): return int(a.get_meta("roster_entry").get("indy_500_2001",{}).get("starting_position",99)) < int(b.get_meta("roster_entry").get("indy_500_2001",{}).get("starting_position",99)))
	var first = cars[0].get_node("Driver")
	var length: float = first.race_length_m
	var start: float = first.race_distances[1720]
	var progress: Array = []
	var previous: Array = []
	var metadata: Array = []
	var contacts: Array = []
	var walls: Array = []
	var edge_steps: Array = []
	var max_offsets: Array = []
	var support_losses: Array = []
	var contact_updates: Array = []
	var wall_updates: Array = []
	var last_update: Array = []
	for i in range(cars.size()):
		var car = cars[i]
		var driver = car.get_node("Driver")
		resetter.reset(car)
		driver.practice_cycle = false
		driver.race_pit_cycle = false
		driver.race_plan.failure_progress = INF
		driver.performance.enabled = false
		driver.rivals.assign(cars if variant != "clean" else [])
		car.ai_draft_scale = 1.5
		if variant == "no_groove": driver.groove_speed.enabled = false
		if variant == "clean":
			car.slipstream_enabled = false
			car.dirty_air_enabled = false
			car.collision_layer = 0
			car.collision_mask = 1
		car.player_state.request_departure()
		fixture.place(car,start-22.0*i,0,100)
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		car.player_state.is_in_pit_lane = false
		car.player_state.is_in_pit_speed_zone = false
		driver.car_ghost = variant == "clean"
		driver.set_profile_planner_mode(option("planner","off"))
		progress.append(start-22.0*i)
		previous.append(driver.racecraft.coordinates(driver,car).x)
		contacts.append(0)
		walls.append(0)
		edge_steps.append(0)
		max_offsets.append(0.0)
		support_losses.append(0)
		contact_updates.append(0)
		wall_updates.append(0)
		last_update.append(driver.simulation_tick)
		metadata.append({"id":str(car.name),"base_target_s":driver.base_lap_target_s,"pace_scale":driver.pace_scale,"acceleration_scale":car.high_speed_acceleration_scale})
	main.session.start_practice()
	for tick in range(int(seconds*HZ)+1):
		if tick > 0: await physics_frame
		var samples: Array = []
		for i in range(cars.size()):
			var car = cars[i]
			var driver = car.get_node("Driver")
			var craft = driver.racecraft
			car.player_state.fuel_gal = 20
			car.player_state.tyre_condition = 1
			car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
			var pos: Vector2 = craft.coordinates(driver,car)
			progress[i] += fposmod(pos.x-float(previous[i])+length*.5,length)-length*.5
			previous[i] = pos.x
			if car.car_contact_this_step: contacts[i] += 1
			if not car.wall_impact_this_step.is_empty(): walls[i] += 1
			max_offsets[i] = maxf(float(max_offsets[i]),absf(pos.y))
			if absf(pos.y)>9.0: edge_steps[i] += 1
			if not car.has_road_support(): support_losses[i] += 1
			if driver.simulation_tick != last_update[i]:
				if car.car_contact_this_step: contact_updates[i] += 1
				if not car.wall_impact_this_step.is_empty(): wall_updates[i] += 1
				last_update[i] = driver.simulation_tick
			if tick%12 != 0: continue
			var segment: Vector3 = driver.race[(driver.index+1)%driver.race.size()]-driver.race[driver.index]
			var local: Vector3 = car.track.to_local(car.global_position)
			var fraction := clampf((local-driver.race[driver.index]).dot(segment)/maxf(segment.length_squared(),.001),0,1)
			var unimpeded: float = driver.native_speed_profile.planned_speed(driver.index,fraction,segment.length(),driver.pace_scale,driver.base_lap_target_s,driver.target_lap_s(),1.0,false,true,car.slipstream_speed_fraction,car.dirty_air_speed_loss(),car.speed_mps,car.braking_limit,driver.braking_margin_m)
			samples.append([progress[i],pos.y,driver.index,car.speed_mps,driver.profile_speed,driver.requested_speed,unimpeded,car.slipstream_strength,car.dirty_air_strength,craft.lane,craft.target_lane,craft.state,driver.traffic_reason,craft.passing_wait_reason,craft.attempts,craft.passes,craft.aborted,craft.traffic_target_name()])
		if tick%12 == 0: frames.append({"t":float(tick)/HZ,"cars":samples})
		if tick%(30*HZ) == 0: print("SPREAD ",variant," seed=",seed_value," t=",float(tick)/HZ)
	var result := {"variant":variant,"seed":seed_value,"seconds":seconds,"physics_hz":HZ,"draft_scale":1.5,"planner":option("planner","off"),"length_m":length,"corners":JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/corner_regions.json")),"setup":"32-car historical grid order, 22 m single-file spacing, 100 m/s flying start. Fixed warm fresh tyres and 20 gal fuel; form variation, pits, incidents disabled. Production driver profiles, straight traits, traffic and movement. clean disables traffic/wakes/contact; no_groove disables groove speed and its attack forecasts. Not an actual formation-start replay.","drivers":metadata,"columns":["progress_m","lateral_m","index","speed_mps","profile_mps","requested_mps","normal_lane_wake_target_mps","tow","dirty","lane","target_lane","state","reason","wait","attempts","passes","aborts","opponent"],"contact_steps":contacts,"wall_steps":walls,"frames":frames}
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	result["ai_update_hz"] = preload("res://game/ai/update_clock.gd").physics_hz()
	result["speed_plan_updates"] = cars.map(func(car): return car.get_node("Driver").speed_plan_updates)
	result["steering_plan_updates"] = cars.map(func(car): return car.get_node("Driver").steering_plan_updates)
	result["planning_full_rate_safety"] = cars[0].get_node("Driver").planning_full_rate_safety
	result["speed_plan_hz"] = cars[0].get_node("Driver").speed_plan_hz
	result["steering_plan_hz"] = cars[0].get_node("Driver").steering_plan_hz
	result["ai_update_counts"] = cars.map(func(car): return car.get_node("Driver").simulation_tick)
	result["edge_steps"] = edge_steps
	result["max_offsets_m"] = max_offsets
	result["support_loss_steps"] = support_losses
	result["contact_ai_updates"] = contact_updates
	result["wall_ai_updates"] = wall_updates
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(result))
	file.close()
	print("SPREAD DONE ",variant," contacts=",contacts," walls=",walls)
	fixture.free()
	resetter.free()
	main.free()
	quit()
