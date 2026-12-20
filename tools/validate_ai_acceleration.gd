extends SceneTree
## Reference AI envelope and the five-second launch/restart handover.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"texas","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"session_mode":"race"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.telemetry.stop()
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	var craft = driver.racecraft
	driver.rivals.clear()
	driver.mode = 2
	var previous := INF
	for kph in range(0,451):
		var acceleration: float = car.available_acceleration(kph/3.6)
		check(acceleration > 0 and acceleration <= previous,"Envelope must remain positive and decrease with speed")
		previous = acceleration
	check(absf(car.available_acceleration(280.0/3.6,0.0)-3.466) < .01,"Fifth-gear acceleration exceeds player reference envelope")
	check(car.available_acceleration(320.0/3.6,0.0) < 2.0,"High-speed acceleration has not tapered")
	# Repeat begin_green_launch as race control does on a later restart, with
	# different tick rates. Compare the actual capped speed increment on either
	# side of expiry, rather than just checking the authored curve points.
	for hz in [60,120]:
		var dt: float = 1.0/hz
		for initial_kph in [100.0,180.0]:
			car.speed_mps = initial_kph/3.6
			craft.begin_green_launch(0.0,NAN,0,car.speed_mps)
			var before := 0.0
			var after := 0.0
			for tick in range(hz*6):
				craft.update(driver,dt)
				var request := 400.0/3.6
				if craft.green_launch_acceleration_remaining_s > 0:
					request = minf(request,craft.green_launch_speed_cap_mps)
				var speed: float = car.speed_mps
				car.speed_mps = move_toward(speed,request,car.available_acceleration(speed)*dt)
				var acceleration: float = (car.speed_mps-speed)/dt
				if tick == hz*5-2: before = acceleration
				if tick == hz*5: after = acceleration
			check(absf(after-before) < .15,"Launch expiry causes an acceleration step")
			print("ACCELERATION handover hz=",hz," initial_kph=",initial_kph," before=",before," after=",after)
	main.free()
	# Atlanta race telemetry: player 240 to 300 km/h in 4.28 s, AI median 3.62 s.
	root.set_meta("roster_selection",{"track_id":"atlanta","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"session_mode":"race","ai_telemetry":false,"player_telemetry":false,"incident_mode":"off"})
	main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	car = main.ai_cars[0]
	check(car.get_node("Driver").racecraft.green_launch_acceleration_mps2 == 8.0,"Atlanta must launch without the old 5 m/s^2 cap")
	var speed_mps := 240.0/3.6
	var ticks := 0
	while speed_mps < 300.0/3.6 and ticks < 600:
		speed_mps += car.available_acceleration(speed_mps,0.0)/120.0
		ticks += 1
	print("ATLANTA 240-300 km/h seconds=",ticks/120.0)
	check(ticks/120.0 > 4.0 and ticks/120.0 < 4.5,"Atlanta fifth gear must stay near player pace")
	check(car.available_acceleration(320.0/3.6,0.0) < 2.0,"Atlanta sixth gear taper missing")
	main.free()
	# Indianapolis retains driver variation around the shared curve.
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"session_mode":"practice","ai_telemetry":false,"incident_mode":"off"})
	main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var lowest := INF
	var highest := 0.0
	for opponent in main.ai_cars:
		lowest = minf(lowest,opponent.high_speed_acceleration_scale)
		highest = maxf(highest,opponent.high_speed_acceleration_scale)
		var expected := 2.7*lerpf(1.0,opponent.high_speed_acceleration_scale,smoothstep(240.0,330.0,320.0))
		check(absf(opponent.available_acceleration(320.0/3.6,0.0)-expected) < .00001,"Indy must share the fifth/sixth gear taper")
		var clean: float = opponent.available_acceleration(380.0/3.6)
		opponent.slipstream_drag_reduction = .09
		check(opponent.available_acceleration(380.0/3.6) > clean+.2,"Tow must increase actual acceleration even below an unreachable speed target")
		opponent.slipstream_drag_reduction = 0
		opponent.slipstream_speed_fraction = .02
		var scale_before: float = opponent.high_speed_acceleration_scale
		opponent.reset_dynamics()
		check(opponent.slipstream_drag_reduction == 0 and opponent.slipstream_speed_fraction == 0 and is_equal_approx(opponent.high_speed_acceleration_scale,scale_before),"Reset clears tow but retains driver straight-line performance")
	check(highest <= .68*1.12 and lowest >= .68*.88 and highest-lowest > .05,"Indy must reduce high-speed acceleration and retain a useful driver spread")
	print("INDY ACCELERATION scale_range=",lowest,"..",highest)
	main.free()
	for failure in failures:
		push_error(failure)
	print("AI ACCELERATION PASSED" if failures.is_empty() else "AI ACCELERATION FAILED")
	quit(0 if failures.is_empty() else 1)
