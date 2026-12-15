extends SceneTree

const PlayerState = preload("res://game/vehicle/player_state.gd")
const Dashboard = preload("res://game/ui/cockpit_dashboard.gd")
const Fault = PlayerState.PitFault
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	var sample := PlayerState.new()
	sample.fuel_gal = 0.0
	sample.pit_fault_rng.seed = 1234
	var counts := [0,0,0,0,0]
	var limits := [0.0,2.0,6.0,15.0,30.0]
	var seeds := {}
	var samples := 200000
	for i in range(samples):
		var rng_state := sample.pit_fault_rng.state
		sample.start_refuelling(11.5,35.0,true,true)
		var delay := sample.service_fault_seconds
		var band := 0
		while band < limits.size()-1 and delay > limits[band]:
			band += 1
		counts[band] += 1
		if band == 4:
			check(sample.service_fault == Fault.RESTART and delay <= 30.0,"Severe incidents are restart delays capped at 30 seconds")
		if band in [1,4] and not seeds.has(sample.service_fault):
			seeds[sample.service_fault] = rng_state
	var odds := [.95,.04,.008,.0015,.0005]
	for band in range(odds.size()):
		var expected: float = samples*odds[band]
		var tolerance: float = 5.0*sqrt(expected*(1.0-odds[band]))
		check(absf(counts[band]-expected) <= tolerance,"Sampled frequency matches incident band %d" % band)
	sample.free()

	# Keep the finish-fuel calculation from shortening the player's full-tank stop.
	root.set_meta("roster_selection",{"session_mode":"race","race_laps":80,"file":"res://content/rosters/icr2_test/manifest.json","seed":1234,"player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.get_node("SpotterAudio").enabled = false
	root.add_child(main)
	main.session.show_green()
	var player = main.player_state
	var dashboard := Dashboard.new()
	dashboard.player = main.player
	player.fuel_gal = 0.0
	player.pit_fault_rng.state = seeds[Fault.TYRES]
	player.start_refuelling(11.5,35.0,true,true)
	check(is_equal_approx(player.service_duration_seconds,11.5),"A minor tyre delay fits inside a long refill")
	player._physics_process(player.TYRE_SERVICE_SECONDS+.1)
	check(dashboard.sample_readouts().pit_service_call == "TYRES, STAND BY","Cockpit reports a tyre delay during the tyre work")

	player.fuel_gal = 0.0
	player.pit_fault_rng.state = seeds[Fault.FUEL_CONNECT]
	player.start_refuelling(11.5,35.0,true,true)
	player._physics_process(.1)
	check(player.fuel_gal == 0.0 and dashboard.sample_readouts().pit_service_call == "FUEL PROBE, STAND BY","A slow connection delays initial fuel flow")

	player.fuel_gal = 0.0
	player.pit_fault_rng.state = seeds[Fault.FUEL_DISCONNECT]
	player.start_refuelling(11.5,35.0,true,true)
	player._physics_process(11.6)
	check(player.fuel_gal == 35.0 and player.service_remaining > 0.0 and player.pit_service_call == "FUEL PROBE, STAND BY","A slow disconnect holds the car after fuel delivery")

	player.fuel_gal = 0.0
	player.pit_fault_rng.state = seeds[Fault.RESTART]
	main.player.global_transform = player.stall_pose
	main.player.reset_dynamics()
	player.pit_stall_state = player.StallState.NONE
	player._physics_process(.36)
	var ai = main.ai_cars[0].player_state
	var driver = main.ai_cars[0].get_node("Driver")
	ai.fuel_gal = 0.0
	ai.pit_fault_rng.state = seeds[Fault.RESTART]
	ai.set_engine_running(false)
	# Match the player's sampled clean time before comparing identical incident rolls.
	var clean_time: float = player.service_duration_seconds-player.service_fault_seconds
	ai.start_refuelling(clean_time,35.0,true,true)
	driver.mode = driver.Mode.WAITING
	driver.service_duration_seconds = ai.service_duration_seconds
	driver.service_started = driver.elapsed
	check(player.service_fault == Fault.RESTART and is_equal_approx(player.service_duration_seconds,ai.service_duration_seconds),"Player and AI get identical restart delays for the same roll")
	var tyre_set: int = player.tyre_set_id
	player._physics_process(clean_time+.1)
	driver.elapsed += clean_time+.1
	check(driver._update_race_service() and not ai.engine_running and ai.fuel_gal == 35.0,"AI remains stopped with full fuel during restart")
	check(not player.engine_running and player.fuel_gal == 35.0 and player.tyre_set_id == tyre_set+1,"Player remains stopped after fuel and tyres finish")
	check(dashboard.sample_readouts().pit_service_call == "ENGINE STALLED, RESTARTING","Cockpit reports the stall during the restart")
	driver.elapsed += ai.service_remaining+.01
	player._physics_process(player.service_remaining+.01)
	var blocking_car = main.ai_cars[1]
	var blocker_driver = blocking_car.get_node("Driver")
	blocking_car.global_position = driver.car.global_position + driver.car.global_basis * Vector3(5,0,10)
	blocker_driver.mode = blocker_driver.Mode.PIT_ENTRY
	check(not driver._departure_clear(),"Pit-lane traffic occupies the pull-out")
	check(not driver._update_race_service() and driver.completed_fuel_stops == 1,"AI completes the stop after restart")
	check(driver.mode == driver.Mode.PIT_EXIT and ai.pit_stall_state == ai.StallState.RELEASING and ai.engine_running,"AI releases on service completion with traffic in the pit lane")
	check(player.pit_stall_state == player.StallState.RELEASING and player.engine_running and player.tyre_set_id == tyre_set+1,"Player resumes with one tyre change")
	check(dashboard.sample_readouts().pit_service_call.is_empty(),"Cockpit call clears at release")
	dashboard.free()
	main.free()
	for failure in failures:
		push_error(failure)
	print("PIT FAULTS ", "PASSED" if failures.is_empty() else "FAILED", ": ", counts)
	quit(0 if failures.is_empty() else 1)
