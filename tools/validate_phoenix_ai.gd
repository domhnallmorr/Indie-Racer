extends SceneTree
## Real pit departures, traffic, ordered laps, formation and a complete pit cycle.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message): failures.append(message)

func validate() -> void:
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8
	var args := OS.get_cmdline_user_args()
	var field := "--field" in args
	var clean := "--clean" in args
	var start_only := "--start-only" in args
	var pit_check := "--pit-check" in args
	var mode := "race" if "--race" in args else ("qualifying" if "--qualifying" in args else "practice")
	root.set_meta("roster_selection",{"track_id":"phoenix","file":"res://content/rosters/irl_2001/manifest.json" if field else "res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":mode,"race_laps":30,"incident_mode":"off","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	# The human car has no pilot in this fixture. Park it before formation can
	# come around to the grid again, otherwise the leader hits a stopped car.
	if mode == "race":
		main.player.global_transform = main.player.track.global_transform*main.track_data.pit_box_transform(0)
		main.player.reset_dynamics()
		main.player.player_state.pit_stall_state = main.player.player_state.StallState.STOPPED
		# Match parked AI stalls: exclude this static fixture car from the
		# generic rival-following guard as well as pit-lane spacing.
		main.player.set_meta("pit_ghost",true)
	check(main.session_mode == mode,"Selected session starts")
	check(main.ai_cars.size() == (27 if field else 2),"Expected AI field size")
	if main.ai_cars.is_empty():
		print(failures)
		main.free()
		quit(1)
		return
	var joined := {}
	var max_pit_error := 0.0
	var max_race_error := 0.0
	var min_road_clearance := INF
	var contacts := 0
	var contact_events := []
	var limiter_ticks := 0
	var unsupported := 0
	var min_join_kph := INF
	var trace := FileAccess.open("res://builds/phoenix_ai_clean.csv",FileAccess.WRITE) if clean else null
	if trace != null: trace.store_line("tick,name,index,speed_kph,profile_kph,target_kph,lap_target_s,line_error_m,reason")
	for i in range(main.ai_cars.size()):
		var car = main.ai_cars[i]
		var driver = car.get_node("Driver")
		check(driver.profile_ready and (driver.racecraft.enabled or mode == "qualifying"),"Valid AI profile and corridor")
		driver.race_plan.failure_progress = INF
		if mode == "practice":
			driver.practice_cycle = not clean
			driver.stint_laps = 100
			driver.release_delay = i*3.0
		if clean:
			driver.rivals.clear()
			car.slipstream_enabled = false
			car.dirty_air_enabled = false
			driver.racecraft.enabled = false
			car.set_meta("pit_ghost",true)
			driver.mode = driver.Mode.RACING
			driver.index = i*400
			car.global_position = car.track.to_global(driver.race[driver.index])+Vector3.UP*.025
			var heading: Vector3 = driver.race[(driver.index+1)%driver.race.size()]-driver.race[driver.index]
			car.rotation.y = atan2(-heading.x,-heading.z)
			car.reset_dynamics()
			car.speed_mps = 65
			car.update_zone_state()
	var total_ticks := 18000 if field or mode == "qualifying" else 10800
	if start_only or pit_check: total_ticks = 7200
	if pit_check: total_ticks = 4200
	for tick in range(total_ticks):
		await physics_frame
		if mode == "qualifying":
			var control = main.qualifying_control
			if not control.active_entry.is_empty() and control.active_entry.car == main.player:
				control.end_attempt("Unattended validation player")
			if control.active_entry.is_empty() and control.next_index >= control.queue.size(): break
		# Move the unattended player away from the racing grid after green.
		if mode == "race" and main.session.status == main.session.Status.RUNNING:
			main.player.global_transform = main.player.track.global_transform*main.track_data.pit_box_transform(0)
			main.player.reset_dynamics()
			# The unattended car occupies a stall, not the moving pit lane.
			# NONE makes pit_follow_speed stop the adjacent AI eight metres back.
			main.player.player_state.pit_stall_state = main.player.player_state.StallState.STOPPED
		for car in main.ai_cars:
			if car.process_mode == Node.PROCESS_MODE_DISABLED: continue
			var driver = car.get_node("Driver")
			if clean:
				car.player_state.fuel_gal = 31.0
				car.player_state.tyre_condition = 1.0
				car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
				if tick%6 == 0: trace.store_csv_line([tick,car.name,driver.index,car.speed_mps*3.6,driver.profile_speed*3.6,driver.requested_speed*3.6,driver.target_lap_s(),driver.current_line_error,driver.traffic_reason])
			if car.player_state.is_in_pit_speed_zone and not clean:
				limiter_ticks += 1
				check(car.speed_mps*3.6 <= car.track_data.speed_limit_kph+.1,"Pit limiter compliance")
			if driver.mode == driver.Mode.PIT_EXIT:
				max_pit_error = maxf(max_pit_error,driver.current_line_error)
			if driver.mode == driver.Mode.RACING:
				if not joined.has(car.name):
					joined[car.name] = (tick+1)/60.0
					min_join_kph = minf(min_join_kph,car.speed_mps*3.6)
				max_race_error = maxf(max_race_error,driver.current_line_error)
				if not clean:
					var at: Vector2 = driver.racecraft.coordinates(driver,car)
					var half_width: float = driver.racecraft.lateral_half_width(driver.racecraft.inner[driver.index],driver.racecraft.outer[driver.index])+1.7
					min_road_clearance = minf(min_road_clearance,half_width-absf(at.y))
			if tick%60 == 0 and driver.mode != driver.Mode.WAITING:
				var ray := PhysicsRayQueryParameters3D.create(car.global_position+Vector3.UP,car.global_position-Vector3.UP*2,1)
				if root.world_3d.direct_space_state.intersect_ray(ray).is_empty(): unsupported += 1
			for j in range(car.get_slide_collision_count()):
				var other = car.get_slide_collision(j).get_collider()
				if other is CharacterBody3D:
					contacts += 1
					if contact_events.size() < 20:
						var event := {"seconds":(tick+1)/60.0,"car":car.name,"other":other.name,"mode":driver.mode,"position":str(car.global_position)}
						contact_events.append(event)
						print("PHOENIX CONTACT ",JSON.stringify(event))
		if tick%3600 == 3599:
			print("PHOENIX AI seconds=",(tick+1)/60," joined=",joined.size()," contacts=",contacts," pit_error=",max_pit_error," race_error=",max_race_error," edge_clearance=",min_road_clearance)
	var results := []
	for i in range(main.ai_cars.size()):
		var entry: Dictionary = main.lap_timing.entries[i+1]
		if not start_only and not pit_check:
			check(entry.laps >= 3,"Repeated timed laps: "+entry.name)
			check(entry.best > 21.0 and entry.best < 28.0,"Reference pace: "+entry.name)
		var driver = main.ai_cars[i].get_node("Driver")
		if clean: check(absf(entry.best-driver.target_lap_s()) < .6,"Clean-air measured pace follows target")
		if mode == "qualifying": check(entry.qualifying_total > 0.0,"Two timed qualifying laps: "+entry.name)
		results.append({"name":entry.name,"laps":entry.laps,"best_s":entry.best,"last_s":entry.last,"target_s":driver.target_lap_s(),"fuel_gal":main.ai_cars[i].player_state.fuel_gal,"warmup_laps":main.ai_cars[i].player_state.tyre_warmup_laps})
	check(joined.size() == main.ai_cars.size(),"All cars join")
	check(contacts == 0,"No vehicle contacts")
	check(unsupported == 0,"Road support throughout")
	check(max_pit_error < 3.0,"Pit route tracking")
	check(max_race_error < (9.0 if field else 4.0),"Racing path tracking")
	if not clean: check(min_road_clearance > 1.0,"Car body stays within racing surface")
	if mode != "race" and not clean: check(limiter_ticks > 0 and min_join_kph > 190,"Pit departure and merge pace")
	var pit_rejoined = null
	if mode == "race":
		check(main.session.status == main.session.Status.RUNNING,"Formation reaches green")
	if mode == "race" and not start_only:
		var driver = main.ai_cars[0].get_node("Driver")
		# Commit at the real entry trigger. An arbitrary race position can
		# create a connector almost a full lap long as the pace profile changes.
		var reached_entry := false
		for tick in range(1800):
			await physics_frame
			if driver.mode == driver.Mode.RACING and posmod(driver.index-driver.pit_entry_index,driver.race.size()) < 8:
				reached_entry = true
				driver._begin_pit_entry()
				break
		check(reached_entry,"Forced stop reaches normal pit entry")
		var served := false
		var rejoined := false
		for tick in range(10800):
			await physics_frame
			served = served or driver.completed_fuel_stops > 0
			if served and driver.mode == driver.Mode.RACING:
				rejoined = true
				break
		check(rejoined,"Pit entry, service and rejoin")
		if not rejoined:
			print("PHOENIX PIT TIMEOUT mode=",driver.mode," index=",driver.index," served=",served," position=",main.ai_cars[0].global_position," speed=",main.ai_cars[0].speed_mps)
		pit_rejoined = rejoined
	var report := {"mode":mode,"field":field,"results":results,"joined":joined,"contacts":contacts,"contact_events":contact_events,"unsupported_samples":unsupported,"max_pit_error_m":max_pit_error,"max_race_error_m":max_race_error,"min_road_clearance_m":min_road_clearance if not clean else null,"min_join_kph":min_join_kph,"pit_rejoined":pit_rejoined,"errors":failures}
	var file := FileAccess.open("res://builds/phoenix_ai_"+mode+("_field" if field else "")+("_clean" if clean else "")+("_pit_check" if pit_check else "")+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	main.free()
	quit(0 if failures.is_empty() else 1)
