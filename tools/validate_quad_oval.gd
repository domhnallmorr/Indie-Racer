extends SceneTree
## Default Atlanta, --texas for Texas. Use --closing for two live drivers.
var failures: Array[String] = []

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok and message not in failures:
		failures.append(message)

func run():
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8
	var track := "texas" if "--texas" in OS.get_cmdline_user_args() else "atlanta"
	root.set_meta("roster_selection",{"track_id":track,"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	if "--closing" in OS.get_cmdline_user_args():
		await closing_run(main,track)
		main.free()
		print(track," closing run ",failures)
		quit(0 if failures.is_empty() else 1)
		return
	var car = main.ai_cars[0]
	var d = car.get_node("Driver")
	var craft = d.racecraft
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.ai_cars[1].process_mode = Node.PROCESS_MODE_DISABLED
	d.practice_cycle = false
	d.mode = d.Mode.RACING
	d.race_plan.failure_progress = INF
	var n: int = d.race.size()
	# Measure heading over 20 m chords. The old centreline peaked at
	# 3.5 rad/km and went dead straight between the bends.
	for i in range(-120,121):
		var before: Vector3 = d.race[posmod(i,n)]-d.race[posmod(i-10,n)]
		var after: Vector3 = d.race[posmod(i+10,n)]-d.race[posmod(i,n)]
		var turn := Vector2(before.x,before.z).angle_to(Vector2(after.x,after.z))
		check(turn < -.004 and turn > -.05,"Continuous gentle left arc across the finish line")
	check(craft.authored_corners and d.groove_speed.forecast_ready,"Valid quad-oval markers and forecast")
	check_blocked_lane(d,main.player,main.ai_cars[1])
	for scenario in [[],[main.player],[main.ai_cars[1]],[main.player,main.ai_cars[1]]]:
		var rival = scenario.front() if not scenario.is_empty() else null
		for side in ([0] if rival == null else [-1,1]):
			var three_wide: bool = scenario.size() == 2
			d.rivals.clear()
			if three_wide:
				d.rivals.append(main.ai_cars[1])
				main.ai_cars[1].set_meta("pit_ghost",false)
			if rival != null:
				d.rivals.append(rival)
				rival.set_meta("pit_ghost",false)
			d.index = n-145
			craft.lane = 0
			craft.target_lane = 0
			craft.nearby.clear()
			car.global_position = car.track.to_global(craft.track_lane_point(d,0,0) if three_wide else d.race[d.index])+Vector3.UP*.025
			var heading: Vector3 = d.race[d.index+1]-d.race[d.index]
			if three_wide:
				heading = craft.track_lane_point(d,2,0)-craft.track_lane_point(d,0,0)
			car.rotation.y = atan2(-heading.x,-heading.z)
			car.reset_dynamics()
			car.speed_mps = 100
			car.update_zone_state()
			check(not craft.passing_path_has_room(d,-1),"Do not initiate a pass into the narrowing low groove")
			check(craft.passing_path_has_room(d,1),"High path remains open")
			var closest := INF
			var apexes := [INF,INF]
			for tick in range(500):
				if rival != null:
					rival.global_position = car.track.to_global(craft.track_lane_point(d,0,side*(4.4 if track=="texas" else 3.8)))+Vector3.UP*.025
					rival.speed_mps = car.speed_mps
				if three_wide:
					var other = main.ai_cars[1]
					other.global_position = car.track.to_global(craft.track_lane_point(d,0,-side*3.8))+Vector3.UP*.025
					other.speed_mps = car.speed_mps
				await physics_frame
				var at: int = d.index-n if d.index > n/2 else d.index
				var lateral: float = craft.coordinates(d,car).y
				var half: float = craft.lateral_half_width(craft.inner[d.index],craft.outer[d.index])
				check(absf(lateral) < half+.3,"AI stays on the road")
				if abs(abs(at)-(74 if track=="atlanta" else 65)) < 6:
					var k := 0 if at < 0 else 1
					apexes[k] = minf(apexes[k],half+(1.7 if track=="atlanta" else 1.5)+lateral)
				if rival != null:
					closest = minf(closest,side*(craft.coordinates(d,rival).y-lateral))
				if three_wide:
					closest = minf(closest,side*(lateral-craft.coordinates(d,main.ai_cars[1]).y))
				if at >= 140: break
			check(d.index >= 140 and d.index < 160,"Completed quad-oval at speed")
			if rival == null:
				check(apexes.max() < (3.5 if track=="atlanta" else 6.0),"Clip both apexes in clear air")
			else:
				check(closest > 2.6,"Maintain lateral order and space alongside "+str(rival.name))
			print(track," three_wide=",three_wide," neighbour=",rival.name if rival != null else "none"," side=",side," minimum spacing=",closest," apexes=",apexes)
	main.free()
	print(track," QUAD-OVAL ", failures)
	quit(0 if failures.is_empty() else 1)

func check_blocked_lane(d, player, blocker):
	# A slower player ahead and another car at the outside shoulder must
	# prevent a pull-out even when the outside route is geometrically open.
	var craft = d.racecraft
	d.index = 0
	d.car.speed_mps = 100
	player.speed_mps = 90
	blocker.speed_mps = 100
	craft.own = Vector2(0,craft.lane_lateral(d,0,0))
	craft.nearby.assign([
		{"car":player,"gap":15.0,"lateral":craft.lane_lateral(d,0,15)},
		{"car":blocker,"gap":0.0,"lateral":craft.lane_lateral(d,1,0)}
	])
	check(not craft.lane_clear(d,1,player),"Outside shoulder is occupied")
	check(craft.traffic_speed(d,100) < 100 and d.traffic_reason.begins_with("collision_guard_"),"Brake for slower player when boxed in")
	craft.nearby.clear()
	player.speed_mps = 0
	blocker.speed_mps = 0

func closing_run(main, track: String):
	# --long reproduces the original Atlanta approach about 40 m behind
	# at Turn 4 exit. A later pull-out can run into the banked complex.
	var long_run := "--long" in OS.get_cmdline_user_args()
	var leader = main.ai_cars[0]
	var car = main.ai_cars[1]
	var d = car.get_node("Driver")
	var craft = d.racecraft
	var n: int = d.race.size()
	for vehicle in [leader,car]:
		var driver = vehicle.get_node("Driver")
		driver.practice_cycle = false
		driver.mode = driver.Mode.RACING
		driver.race_plan.failure_progress = INF
		driver.index = n-(180 if long_run else 145)
		if vehicle == leader:
			driver.index += 20 if long_run else 13
		vehicle.set_meta("pit_ghost",false)
		vehicle.global_position = vehicle.track.to_global(driver.race[driver.index])+Vector3.UP*.025
		var h: Vector3 = driver.race[driver.index+1]-driver.race[driver.index]
		vehicle.rotation.y = atan2(-h.x,-h.z)
		vehicle.reset_dynamics()
		vehicle.speed_mps = (100 if vehicle == leader else 109) if track == "texas" else (96 if vehicle == leader else 102)
		vehicle.update_zone_state()
		vehicle.player_state.tyre_warmup_laps = vehicle.player_state.TYRE_WARMUP_LAPS
	var high := false
	var overlap := false
	var min_gap := INF
	for tick in range(850 if long_run else 650):
		await physics_frame
		# Compare both live projections, including before the first planner tick.
		var own: Vector2 = craft.coordinates(d,car)
		var other: Vector2 = craft.coordinates(d,leader)
		var gap: float = fposmod(other.x-own.x+d.race_length_m*.5,d.race_length_m)-d.race_length_m*.5
		min_gap = minf(min_gap,gap)
		check(not car.car_contact_this_step and not leader.car_contact_this_step,"No contact during pass")
		if d.index < (150 if long_run else 50) and craft.lane > .9:
			high = true
		if absf(gap) < 4.5:
			overlap = true
			check(own.y-other.y > 2.5,"Maintain passing room")
		if gap < -8: break
	print(track," outside=",high," overlap=",overlap," minimum gap=",min_gap)
	check(high and overlap and min_gap < 0,"Make an outside pass through the quad-oval or into Turn 1")
