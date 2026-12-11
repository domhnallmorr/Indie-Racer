extends SceneTree
## Reproduce the Homestead green restart with Erwin withdrawing ahead of the tail.

const RollingStart = preload("res://game/race/rolling_start.gd")
const IncidentRules = preload("res://game/race/incident_rules.gd")
const PACE_SPEED_KPH := 100.0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func place(car: Node3D, x: float, speed_kph: float) -> void:
	var driver = car.get_node("Driver")
	var point := Vector3(x, .8, -214.0)
	var nearest := 0
	for i in range(1, driver.race.size()):
		if driver.race[i].distance_squared_to(point) < driver.race[nearest].distance_squared_to(point):
			nearest = i
	var forward: Vector3 = driver.race[nearest+1]-driver.race[nearest]
	forward.y = 0.0
	var pose := Transform3D(Basis.looking_at(forward), driver.race[nearest]+Vector3.UP*.025)
	car.global_transform = car.track.global_transform*pose
	car.speed_mps = speed_kph/3.6
	car.player_state.speed_mps = car.speed_mps
	car.velocity = -car.global_basis.z*car.speed_mps
	driver.index = nearest
	driver.racecraft.lane = 0.0
	driver.racecraft.target_lane = 0.0
	driver.race_plan.failure_progress = INF
	car.player_state.fuel_gal = 15.0
	car.update_zone_state()

func launched_restart(main: Node, cars: Array) -> RollingStart:
	var launch := RollingStart.new()
	launch.configure(main, cars, true)
	launch.launched = true
	launch.green_shown = true
	launch._release(0)
	return launch

func check_stalled_reaction(main: Node, cars: Array) -> void:
	for car in cars:
		car.speed_mps = PACE_SPEED_KPH/3.6
		car.get_node("Driver").start_formation(0.0, PACE_SPEED_KPH)
	var launch := launched_restart(main, cars)
	launch.step(.5)
	check(launch.released == [true, false, false], "Waiting drivers give the car ahead time to accelerate")
	launch.step(.6)
	check(launch.released == [true, false, false], "The green fallback keeps the driver's reaction delay")
	launch.step(.31)
	check(launch.released == [true, true, false], "The first follower can race behind a car held at pace speed")
	launch.step(1.01)
	launch.step(.31)
	check(launch.complete and launch.released == [true, true, true], "A non-accelerating car cannot stall the restart indefinitely")

func arm_restart(main: Node, leader: Node3D, follower: Node3D) -> RollingStart:
	var control = main.race_control
	control.phase = control.Phase.RESTART
	control.queue.assign([leader])
	control.pit_pending.clear()
	control.merging.clear()
	for entry in main.lap_timing.entries:
		entry.retired = entry.car != leader and entry.car != follower
	var launch := RollingStart.new()
	launch.configure(main, [leader], true)
	launch.launch_at = launch.zone_start
	launch.green_requested.connect(control._restart.bind(false))
	control.restart_launch = launch
	main.pace_car.clear_of_track = true
	var at := (launch.zone_start+launch.zone_end)*.5
	for car in [leader, follower]:
		if car == null: continue
		var offset := at if car == leader else at-25.0
		car.global_position = car.track.to_global(launch.circuit.sample_baked(fposmod(offset,launch.circuit.get_baked_length())))
		car.speed_mps = PACE_SPEED_KPH/3.6
		car.get_node("Driver").start_formation(0.0, PACE_SPEED_KPH)
		control.last_position[car] = control.position_of(car)
		control.progress[car] = control.position_of(leader) if car == leader else control.progress[leader]-25.0
	return launch

func check_restart_membership(main: Node, leader: Node3D, returning: Node3D) -> void:
	var control = main.race_control
	var lead_driver = leader.get_node("Driver")
	var return_driver = returning.get_node("Driver")
	var launch := arm_restart(main, leader, null)
	control._update_caution(.03)
	check(launch.launched and not launch.complete and control.active(), "A lone car at pace speed still waits for green")
	leader.speed_mps += 2.0
	control._update_caution(.03)
	check(launch.complete and control.phase == control.Phase.GREEN, "The lone survivor takes green after accelerating")

	launch = arm_restart(main, leader, returning)
	return_driver.mode = return_driver.Mode.PIT_EXIT
	control._update_caution(.03)
	check(launch.launched and launch.cars == [leader], "The car still on pit exit is outside the release order")
	return_driver.mode = return_driver.Mode.RACING
	control._update_caution(.03)
	check(launch.cars == [leader, returning], "A car rejoining after the leader launches joins the release order")
	leader.speed_mps += 2.0
	control._update_caution(.03)
	check(control.phase == control.Phase.GREEN and return_driver.mode == return_driver.Mode.FORMATION, "The late arrival waits for its reaction under green")
	control._physics_process(.32)
	check(launch.complete and return_driver.mode == return_driver.Mode.RACING, "The late arrival leaves formation after its reaction")

	launch = arm_restart(main, leader, returning)
	control._update_caution(.03)
	# The original leader launches, but has yet to accelerate enough for green.
	check(launch.launched and control.active(), "The original leader launches before showing green")
	lead_driver.mode = lead_driver.Mode.PIT_ENTRY
	var outside := launch.zone_start-30.0
	returning.global_position = returning.track.to_global(launch.circuit.sample_baked(fposmod(outside,launch.circuit.get_baked_length())))
	control._update_caution(.03)
	check(launch.cars == [returning] and not launch.launched and control.active(), "A replacement leader outside the launch zone holds yellow")
	returning.global_position = returning.track.to_global(launch.circuit.sample_baked((launch.zone_start+launch.zone_end)*.5))
	returning.speed_mps += 2.0
	control._update_caution(.03)
	check(control.phase == control.Phase.GREEN and lead_driver.mode == lead_driver.Mode.PIT_ENTRY, "The replacement leader takes green while the original leader stays in pit entry")

func run() -> void:
	root.set_meta("roster_selection", {
		"track_id":"homestead", "session_mode":"race", "race_laps":200, "seed":1095296650,
		"file":"res://content/rosters/irl_2001_homestead/manifest.json",
		"incident_mode":"off", "player_telemetry":false, "ai_telemetry":false,
	})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	# Stage a race already under green without applying initial-grid launch limits.
	main.session.status = main.session.Status.RUNNING
	main.rolling_start.complete = true
	main.pace_car.phase = main.pace_car.Phase.PARKED
	main.pace_car.clear_of_track = true
	main.pace_car.global_transform = main.get_node("MileOval").global_transform*main.track_data.pace_car_box
	main.player.set_physics_process(false)
	main.player.global_position = Vector3(0, 100, 0)

	var fisher = main.get_node("AI_Fisher")
	var erwin = main.get_node("AI_Erwin")
	var mcgehee = main.get_node("AI_McGehee")
	var buhl = main.get_node("AI_Buhl")
	var hornish = main.get_node("AI_Hornish")
	var cars := [fisher, erwin, mcgehee, buhl, hornish]
	for car in main.ai_cars:
		if car not in cars:
			car.process_mode = Node.PROCESS_MODE_DISABLED
			car.collision_layer = 0
			car.collision_mask = 0
	place(fisher, -110.0, PACE_SPEED_KPH)
	place(erwin, -27.0, PACE_SPEED_KPH)
	place(mcgehee, 50.0, PACE_SPEED_KPH)
	place(buhl, 75.0, PACE_SPEED_KPH)
	place(hornish, 224.0, 320.0)
	for car in cars:
		var driver = car.get_node("Driver")
		driver.rivals.assign(cars)
		if car == hornish:
			driver.mode = driver.Mode.RACING
		else:
			driver.start_formation(0.0, PACE_SPEED_KPH)

	var launch := launched_restart(main, [fisher, erwin, mcgehee, buhl])
	launch._release(1)
	var control = main.race_control
	control.restart_launch = launch
	var erwin_driver = erwin.get_node("Driver")
	erwin_driver.race_plan.fail(erwin_driver, IncidentRules.Kind.ELECTRONICS)
	check(erwin_driver.race_plan.returning and erwin.get_meta("withdrawing", false), "Erwin begins his mechanical return")
	var hornish_min_kph := INF
	for tick in range(960):
		await physics_frame
		hornish_min_kph = minf(hornish_min_kph, hornish.speed_mps*3.6)
	var mcgehee_driver = mcgehee.get_node("Driver")
	var buhl_driver = buhl.get_node("Driver")
	check(not control.active() and erwin_driver.race_plan.returning, "Erwin keeps limping under green")
	check(launch.cars == [fisher, mcgehee, buhl] and launch.complete and control.restart_launch == null,
		"The restart removes Erwin and completes the remaining release sequence")
	check(mcgehee_driver.mode == mcgehee_driver.Mode.RACING and buhl_driver.mode == buhl_driver.Mode.RACING,
		"McGehee and Buhl both leave formation")
	check(mcgehee.speed_mps*3.6 > 180.0 and buhl.speed_mps*3.6 > 180.0, "Both followers accelerate away from pace speed")
	check(hornish_min_kph > 180.0, "Hornish avoids the pace-speed bottleneck")
	print("ERWIN RESTART: McGehee %.1f km/h, Buhl %.1f km/h, Hornish minimum %.1f km/h" %
		[mcgehee.speed_mps*3.6, buhl.speed_mps*3.6, hornish_min_kph])
	check_stalled_reaction(main, [fisher, mcgehee, buhl])
	check_restart_membership(main, fisher, mcgehee)
	main.free()
	print("RESTART WITHDRAWAL: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
