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
	var mode := "race" if "--race" in args else ("qualifying" if "--qualifying" in args else "practice")
	root.set_meta("roster_selection",{"track_id":"atlanta","file":"res://content/rosters/irl_2001/manifest.json" if field else "res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":mode,"race_laps":30,"incident_mode":"off","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	# The human car has no pilot in this fixture. Park it before formation can
	# come around to the grid again, otherwise the leader hits a stopped car.
	if mode == "race":
		main.player.global_transform = main.player.track.global_transform*main.track_data.pit_box_transform(0)
		main.player.reset_dynamics()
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
	var trace := FileAccess.open("res://builds/atlanta_ai_clean.csv",FileAccess.WRITE) if clean else null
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
	var total_ticks := 18000 if field or mode in ["qualifying","race"] else 10800
	if start_only: total_ticks = 10800 if field else 7200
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
						print("ATLANTA CONTACT ",JSON.stringify(event))
		if tick%3600 == 3599:
			print("ATLANTA AI seconds=",(tick+1)/60," joined=",joined.size()," contacts=",contacts," pit_error=",max_pit_error," race_error=",max_race_error," edge_clearance=",min_road_clearance)
			if field and mode == "practice":
				var waiting := []
				for car in main.ai_cars:
					if not joined.has(car.name) and waiting.size()<4:
						var d = car.get_node("Driver")
						waiting.append({"name":car.name,"mode":d.mode,"index":d.index,"speed":car.speed_mps,"blocker":d.merge_blocker,"reason":d.traffic_reason,"position":str(car.global_position)})
				print("ATLANTA WAITING ",JSON.stringify(waiting))

	var results := []
	for i in range(main.ai_cars.size()):
		var entry: Dictionary = main.lap_timing.entries[i+1]
		if not start_only:
			check(entry.laps >= 3,"Repeated timed laps: "+entry.name)
			check(entry.best > 23.0 and entry.best < 31.0,"Reference pace: "+entry.name)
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
	if mode != "race" and not clean:
		check(limiter_ticks > 0,"Pit departure uses the limiter")
		if mode == "qualifying":
			# Qualifying releases one car at a time for an unobstructed pit exit.
			check(min_join_kph > 250,"Clear pit exits reach player-like merge pace")
		else:
			# Practice cars may have only 115 m to accelerate from the hold point.
			check(min_join_kph > 145,"Cars regain speed after yielding at the merge")
	var pit_rejoined = null
	if mode == "race":
		check(main.session.status == main.session.Status.RUNNING,"Formation reaches green")
	if mode == "race" and not start_only:
		var driver = main.ai_cars[0].get_node("Driver")
		# Request a real fuel stop so this exercises the decision point as
		# well as the generated route and its backstretch connector.
		var requested := false
		var on_apron := false
		var reached_turn_four := false
		var reached_limiter := false
		var served := false
		var rejoined := false
		for tick in range(10800):
			await physics_frame
			if not requested and driver.mode == driver.Mode.RACING and posmod(driver.pit_entry_index-driver.index,driver.race.size()) < 30:
				driver.car.player_state.fuel_gal = driver.pit_fuel_trigger_gal*.9
				requested = true
			if driver.mode == driver.Mode.PIT_ENTRY and not reached_limiter:
				var pos: Vector3 = driver.car.global_position
				var probe := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*2,pos-Vector3.UP,1)
				probe.exclude = [driver.car.get_rid()]
				var hit := root.world_3d.direct_space_state.intersect_ray(probe)
				var surface := "" if hit.is_empty() else str(hit.collider.get_parent().name)
				if not on_apron and surface == "Apron":
					var local: Vector3 = driver.car.track.to_local(pos)
					check(local.z < -240 and local.x > -150,"Cross onto the apron before Turn 3")
					on_apron = true
				if on_apron:
					check(surface in ["Apron","Turn4Apron","FrontstretchApron","PitRoad"],"Stay off the racing surface through pit entry")
					check(driver.car.has_road_support(),"Continuous support on the apron")
				if surface == "Turn4Apron":
					reached_turn_four = true
				if driver.car.player_state.is_in_pit_speed_zone:
					reached_limiter = true
					check(driver.car.speed_mps*3.6 <= main.track_data.speed_limit_kph+.1,"Reach pit speed at the limiter")
			if tick%3600 == 3599:
				print("ATLANTA PIT seconds=",(tick+1)/60," mode=",driver.mode," index=",driver.index," stops=",driver.completed_fuel_stops," speed=",driver.car.speed_mps," position=",driver.car.global_position," target=",driver.route[-1])
			served = served or driver.completed_fuel_stops > 0
			if served and driver.mode == driver.Mode.RACING:
				rejoined = true
				break
		check(on_apron and reached_turn_four and reached_limiter,"Follow both turns of the apron to the limiter")
		check(rejoined,"Pit entry, service and rejoin")
		pit_rejoined = rejoined
	var report := {"mode":mode,"field":field,"results":results,"joined":joined,"contacts":contacts,"contact_events":contact_events,"unsupported_samples":unsupported,"max_pit_error_m":max_pit_error,"max_race_error_m":max_race_error,"min_road_clearance_m":min_road_clearance if not clean else null,"min_join_kph":min_join_kph,"pit_rejoined":pit_rejoined,"errors":failures}
	var file := FileAccess.open("res://builds/atlanta_ai_"+mode+("_field" if field else "")+("_clean" if clean else "")+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	main.free()
	quit(0 if failures.is_empty() else 1)
