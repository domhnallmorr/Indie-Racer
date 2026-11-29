extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("validate")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func validate() -> void:
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8
	var fixture = load("res://tools/validate_racecraft.gd").new()
	for track_id in ["pikes_peak","phoenix","homestead","indianapolis"]:
		root.set_meta("roster_selection",{"track_id":track_id,"file":"res://content/rosters/icr2_test/manifest.json","session_mode":"practice","incident_mode":"off","player_telemetry":false,"ai_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		main.process_mode = Node.PROCESS_MODE_DISABLED
		var car = main.ai_cars[0]
		var driver = car.get_node("Driver")
		var craft = driver.racecraft
		var blocker = main.ai_cars[1]
		var entry := -1
		for i in range(craft.corner_regions.size()):
			if not craft.corner_regions[i].is_empty():
				entry = i+20
				break
		check(entry >= 0,track_id+": corner fixture available")
		if entry < 0:
			main.free()
			continue
		for side in [-1.0,1.0]:
			for planner_mode in ["active","off"]:
				driver.set_profile_planner_mode(planner_mode)
				fixture.place(car,driver.race_distances[entry],side,75)
				driver.car_ghost = false
				driver.rivals.assign([car])
				craft.launch_weight = 0
				craft.green_launch_lane_hold_remaining_s = 0
				craft.cooldown_s = 0
				craft.opponent = null
				craft._reset_corner_commitment()
				craft.projection_cache.clear()
				if planner_mode == "active":
					driver.profile_planner.last_decision = {"valid":true,"chosen_lane":side,"reason":"lowest_predicted_time"}
				craft.update(driver,1.0/60)
				var label: String = track_id+" "+planner_mode+" "+str(side)
				check(craft.target_lane == 0.0 and absf(craft.lane) < 1.0,label+": solo return starts inside corner")
				check(absf(craft.lane-side) < .05,label+": return blends gradually")
				if planner_mode == "active":
					check(driver.profile_planner.last_decision.is_empty(),label+": old attack choice discarded during return")
				# An overlapping car on RACE must keep the passing lane occupied.
				fixture.place(car,driver.race_distances[entry],side,75)
				fixture.place(blocker,driver.race_distances[entry],0,75)
				driver.rivals.assign([car,blocker])
				craft._reset_corner_commitment()
				craft.projection_cache.clear()
				craft.update(driver,1.0/60)
				check(craft.target_lane == side and craft.lane == side,label+": overlap blocks return")
				# A fast car behind must block the full predicted merge as well.
				fixture.place(car,driver.race_distances[entry],side,75)
				fixture.place(blocker,driver.race_distances[entry]-30,0,95)
				craft._reset_corner_commitment()
				craft.projection_cache.clear()
				craft.update(driver,1.0/60)
				check(craft.lane == side,label+": closing rear car blocks return")
				driver.rivals.assign([car])
				for i in range(60): craft.update(driver,1.0/60)
				check(craft.target_lane == 0.0 and absf(craft.lane) < .99,label+": return resumes when clear")
		# Keep track collision enabled while only the selected car drives.
		for vehicle in main.ai_cars: vehicle.process_mode = Node.PROCESS_MODE_DISABLED
		main.player.process_mode = Node.PROCESS_MODE_DISABLED
		main.process_mode = Node.PROCESS_MODE_INHERIT
		main.set_process(false)
		main.set_physics_process(false)
		for i in range(3): await physics_frame
		# Drive the actual car through the return, including steering and support.
		for side in [-1.0,1.0]:
			driver.set_profile_planner_mode("active")
			driver.practice_cycle = false
			driver.rivals.assign([car])
			car.player_state.request_departure()
			car.reset_dynamics()
			fixture.place(car,driver.race_distances[entry],side,75)
			craft.opponent = null
			craft.cooldown_s = 0
			craft._reset_corner_commitment()
			craft.projection_cache.clear()
			car.process_mode = Node.PROCESS_MODE_ALWAYS
			var max_error := 0.0
			var unsupported := 0
			var contacts := 0
			for tick in range(300):
				await physics_frame
				max_error = maxf(max_error,driver.current_line_error)
				# The fixture teleports 10 cm above the road; allow it to land.
				if tick >= 6 and not car.has_road_support(): unsupported += 1
				# Floor contacts are expected on the banked collision mesh.
				if car.swept_movement_active:
					contacts += car.swept_contact_count
				else:
					for j in range(car.get_slide_collision_count()):
						var hit = car.get_slide_collision(j)
						if hit.get_collider() is CharacterBody3D or hit.get_normal().y < .65: contacts += 1
			car.process_mode = Node.PROCESS_MODE_DISABLED
			var label: String = track_id+" driven "+str(side)
			check(absf(craft.lane) < .01 and craft.target_lane == 0.0,label+": finishes return")
			check(max_error < 3.0,label+": tracks smooth return, error="+str(max_error))
			check(unsupported == 0 and contacts == 0,label+": road support and no contacts")
			print("DRIVEN RETURN ",label," error=",max_error," unsupported=",unsupported," contacts=",contacts)
		print("CLEAR RETURN CHECKED ",track_id)
		main.free()
	fixture.free()
	for failure in failures: push_error(failure)
	print("CLEAR RETURN VALIDATION: ","PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
