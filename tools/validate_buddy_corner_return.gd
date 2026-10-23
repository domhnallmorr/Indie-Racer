extends SceneTree
## Buddy/Buhl final-lap regression, reconstructed from the 19:37 race telemetry.
const DT := 1.0/60.0
var failures: Array[String] = []
var fixture = preload("res://tools/validate_racecraft.gd").new()
var resetter = preload("res://tools/validate_corner_commitment.gd").new()
var buddy
var buhl
var rear
var driver
var craft

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func setup(at: int, choice: float, gap_m: float, leader_choice: float = -1.0) -> void:
	for car in [buddy,buhl,rear]:
		resetter.reset(car)
		car.slipstream_enabled = false
		car.slipstream_strength = 0
		car.slipstream_speed_fraction = 0
		car.player_state.request_departure()
		car.player_state.is_in_pit_lane = false
		car.player_state.is_in_pit_speed_zone = false
		car.player_state.fuel_gal = 0
		car.player_state.tyre_condition = 1
	fixture.place(buddy,driver.race_distances[at],choice,101)
	fixture.place(buhl,driver.race_distances[at]+gap_m,leader_choice,100.8)
	fixture.place(rear,driver.race_distances[at]-150,0,101)
	driver.desired_speed_kph = 102*3.6

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":1234,"ai_strength":100,"ai_telemetry":false,"incident_mode":"off"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	buddy = main.get_node("AI_Lazier")
	buhl = main.get_node("AI_Buhl")
	rear = main.get_node("AI_Dismore")
	driver = buddy.get_node("Driver")
	craft = driver.racecraft
	driver.rivals.assign([buddy,buhl,rear])
	# 148.97 s: Buddy leaves T4 inside, Buhl about 10 m ahead inside.
	setup(1670,-1,12)
	craft.update(driver,DT)
	check(craft.target_lane == 0,"Buddy should use clear RACE instead of crossing to the outside behind inside-running Buhl")
	# RACE itself should remain the preferred passing path past an inside car.
	setup(1800,0,25)
	craft.update(driver,DT)
	check(craft.target_lane == 0,"An inside leader must not displace Buddy from RACE")
	# 153.05 s: historical failed attempt already outside, ~10 m behind.
	setup(1871,1,10)
	craft.opponent = buhl
	craft.committed_s = 4
	craft.update(driver,DT)
	check(craft.opponent == null and craft.target_lane == 0,"Reassess the early outside attempt before T1, without waiting for gap loss")
	# Advance along the recorded approach, preserving production lane decisions.
	var s: float = driver.race_distances[1871]
	var entered := false
	for tick in range(500):
		s = fposmod(s+101*DT,driver.race_length_m)
		var chosen: float = craft.target_lane
		fixture.place(buddy,s,craft.lane,101)
		craft.target_lane = chosen
		fixture.place(buhl,fposmod(s+10,driver.race_length_m),-1,100.8)
		fixture.place(rear,fposmod(s-150,driver.race_length_m),0,101)
		craft.update(driver,DT)
		if craft.corner_id == "turn_1":
			entered = true
			check(is_zero_approx(craft.lane) and craft.target_lane == 0,"Buddy must enter T1 on RACE without overlap")
			check(driver.groove_speed.effective_choice(driver) < .01,"Returned Buddy must avoid the high-groove speed penalty")
			break
	check(entered,"Approach fixture must reach T1 across the lap seam")
	# Genuine overlap holds the high line; once clear it may return safely.
	setup(145,1,0,0)
	craft.opponent = buhl
	craft.committed_s = 4
	craft.update(driver,DT)
	check(craft.target_lane == 1,"An actually alongside car must retain room in T1")
	fixture.place(buhl,driver.race_distances[145]+35,0,101)
	craft.update(driver,DT)
	check(craft.target_lane == 0,"After overlap ends, a clear RACE should release the high corner groove")
	# Returning is still prohibited when it cuts across fast rear traffic.
	setup(1871,1,10)
	fixture.place(rear,driver.race_distances[1871]-9,0,113)
	craft.opponent = buhl
	craft.committed_s = 4
	craft.update(driver,DT)
	check(craft.opponent == null and craft.target_lane == 1,"Abort the attack but hold safely when the return path is blocked")
	fixture.place(rear,driver.race_distances[1871]-150,0,101)
	craft.update(driver,DT)
	check(craft.target_lane == 0,"Return as soon as rear clearance permits")
	if "--live" in OS.get_cmdline_user_args():
		for body in main.find_children("*","CollisionObject3D",true,false):
			body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		setup(1871,1,10)
		craft.opponent = buhl
		craft.committed_s = 4
		var rival = buhl.get_node("Driver")
		rival.rivals.assign([buddy,buhl])
		driver.rivals.assign([buddy,buhl])
		for car in [buddy,buhl]:
			var pilot = car.get_node("Driver")
			pilot.practice_cycle = false
			pilot.race_pit_cycle = false
			pilot.driving_plan_mode = -1
			car.contact_drift = Vector3.ZERO
			car._bind_road_lookup()
		var contacts := 0
		var corner_ticks := 0
		var high_ticks := 0
		var minimum_kph := INF
		for tick in range(800):
			await physics_frame
			driver.simulation_tick += 1
			rival.simulation_tick += 1
			driver._drive_step(DT)
			rival._drive_step(DT)
			if buddy.car_contact_this_step or buhl.car_contact_this_step:
				contacts += 1
			if craft.corner_id == "turn_1":
				corner_ticks += 1
				minimum_kph = minf(minimum_kph,buddy.speed_mps*3.6)
				if craft.target_lane > .01 and not craft._alongside_for_corner():
					high_ticks += 1
			elif corner_ticks > 0:
				break
		check(corner_ticks > 100 and high_ticks == 0 and contacts == 0,"Moving Buddy must complete T1 without a solo high line or contact")
		print("BUDDY LIVE ",JSON.stringify({"corner_ticks":corner_ticks,"solo_high_ticks":high_ticks,"contacts":contacts,"minimum_corner_kph":minimum_kph,"index":driver.index,"mode":driver.mode,"speed":buddy.speed_mps,"target":driver.cached_profile_speed,"position":str(buddy.global_position)}))
	fixture.free()
	resetter.free()
	main.free()
	for failure in failures:
		push_error(failure)
	print("BUDDY CORNER RETURN PASSED" if failures.is_empty() else "BUDDY CORNER RETURN FAILED")
	quit(0 if failures.is_empty() else 1)
