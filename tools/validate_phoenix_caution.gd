extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)
func start_race(roster: String):
	root.set_meta("roster_selection",{"track_id":"phoenix","session_mode":"race","race_laps":200,"file":"res://content/rosters/"+roster+"/manifest.json","seed":1993707637,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	main.session.show_green()
	main.player.global_transform = main.player.track.global_transform*main.track_data.pit_box_transform(0)
	main.player.reset_dynamics()
	main.player.update_zone_state()
	return main

func run() -> void:
	root.set_meta("race_event_directory","user://phoenix_caution_test/events")
	var main = await start_race("icr2_test")
	var control = main.race_control
	var probe = main.ai_cars[0]
	var pilot = probe.get_node("Driver")
	var overlap := -1
	for i in range(pilot.race.size()):
		var p: Vector3 = pilot.race[i]
		# Exercise the original full-width overlap even after tapering the exit.
		var nearest: int = main.track_data.nearest_pit_index(p)
		if p.distance_to(main.track_data.pit_path[nearest]) < main.track_data.half_width:
			overlap = i
			break
	check(overlap >= 0,"Fixture covers racing-line overlap with pit exit")
	if overlap >= 0:
		probe.global_position = probe.track.to_global(pilot.race[overlap])
		probe.update_zone_state()
		for driving_mode in [pilot.Mode.RACING,pilot.Mode.FORMATION]:
			pilot.mode = driving_mode
			check(not control._in_pits(probe),"Racing and caution AI remain on track through exit overlap")
			control._observe_race()
			check(not control.pit_pending.has(probe),"Exit overlap must not create a pit return")
		pilot.mode = pilot.Mode.PIT_EXIT
		check(control._in_pits(probe),"Real pit-exit AI stays in pit traffic")
		control._observe_race()
		check(control.pit_pending.has(probe),"Real pit departure records a pending blend")
		control.pit_pending.clear()
		control.event_states.clear()
		control.blend_previous.clear()
		pilot.mode = pilot.Mode.RACING
		check_player_pickup(main,pilot.race[overlap])
	main.free()
	if "--rules-only" in OS.get_cmdline_user_args():
		print("PHOENIX CAUTION RULES ","PASSED" if failures.is_empty() else failures)
		quit(0 if failures.is_empty() else 1)
		return
	main = await start_race("irl_2001")
	control = main.race_control
	var fixture = load("res://tools/validate_racecraft.gd").new()
	for i in range(main.ai_cars.size()):
		var car = main.ai_cars[i]
		var driver = car.get_node("Driver")
		driver.race_plan.failure_progress = INF
		driver.visual_smoothing = null
		fixture.place(car,fposmod(900.0-i*35,driver.race_length_m),0,60)
		car.update_zone_state()
		main.lap_timing.entries[i+1].previous = car.track.to_local(car.global_position)
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	var restarted := false
	for tick in range(30*600):
		if tick%30 == 0: await physics_frame
		if tick == 30*30: check(control.call_caution("Phoenix regression"),"Caution deploys")
		control._physics_process(1.0/30)
		main.pace_car._physics_process(1.0/30)
		for car in main.ai_cars: car.get_node("Driver")._physics_process(1.0/30)
		main.lap_timing._physics_process(1.0/30)
		if tick < 30*30:
			for car in main.ai_cars:
				check(not control.pit_pending.has(car),"Circulating field must not accumulate false pit returns")
		if tick%1800 == 0:
			print("PHOENIX CAUTION seconds=",tick/30," phase=",control.phase," queue=",control.queue.size()," pace=",main.pace_car.phase," picked=",main.pace_car.caution_picked_up)
			for car in control.queue.slice(0,3):
				print(car.name," speed=",car.speed_mps," target=",control.target_speed(car)," at=",control.position_of(car)," reason=",car.get_node("Driver").traffic_reason)
		if tick > 30*30 and control.phase == control.Phase.GREEN:
			restarted = true
			break
	check(restarted,"Phoenix field completes caution and restart")
	fixture.free()
	main.free()
	print("PHOENIX CAUTION ","PASSED" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)

func check_player_pickup(main, overlap: Vector3) -> void:
	var control = main.race_control
	var player = main.player
	var pace = main.pace_car
	# Start with a real stop and exit. The blend reservation must be consumed
	# once, even though the exit corridor overlaps the next green-flag lap.
	player.global_transform = player.track.global_transform*main.track_data.pit_box_transform(0)
	player.update_zone_state()
	control._observe_race()
	check(control.pit_pending.has(player),"Player's actual pit stop reserves a blend")
	for offset in [-2.0,2.0]:
		player.global_position = player.track.to_global(control.blend_point+control.blend_heading*offset)
		player.update_zone_state()
		control._observe_race()
	check(not control.pit_pending.has(player),"Actual pit exit consumes the blend reservation")
	player.global_position = player.track.to_global(overlap)
	player.update_zone_state()
	control._observe_race()
	check(not player.player_state.is_in_pit_lane and not control.pit_pending.has(player),"Circulating player keeps their track status across the exit")

	# At pickup the isolated player is just ahead of the pace car, while the
	# scored leader and the tail approach it from behind.
	var pit: PackedVector3Array = main.track_data.pit_path
	var pickup: float = control.circuit.get_closest_offset(pit[-1])+120.0
	for i in range(main.lap_timing.entries.size()):
		var entry: Dictionary = main.lap_timing.entries[i]
		var car = entry.car
		var at := pickup+15.0 if car == player else pickup-25.0*i
		car.global_position = car.track.to_global(control.circuit.sample_baked(fposmod(at,control.length)))
		car.update_zone_state()
		car.speed_mps = main.track_data.pace_speed_kph/3.6
		entry.laps = 9 if car == player else 10
		entry.expected = 2 if i == 1 else 1
		entry.previous = car.track.to_local(car.global_position)
		if car != player:
			car.get_node("Driver").mode = car.get_node("Driver").Mode.RACING
	pace.phase = pace.Phase.PARKED
	pace.global_transform = player.track.global_transform*main.track_data.pace_car_box
	control._observe_race()
	check(control.call_caution("Lap-down player at Phoenix"),"Pickup regression deploys a caution")
	check(control.queue.back() == player and control.target_speed(player) > main.track_data.pace_speed_kph/3.6,"Lap-down player gets a tail slot and catch-up speed at yellow")
	pace.deployment_at = pace.deployment.get_baked_length()
	pace._advance_caution(0.1)
	pace._advance_caution(0.1)
	control._update_caution(0.1)
	check(pace.caution_picked_up and pace.leader == main.ai_cars[0],"Pace car picks up the race leader behind the player")
	check(control.queue.back() == player and is_equal_approx(control.target_speed(player)*3.6,control.CATCHUP_KPH),"Player can drive around to the tail after pickup")
	var tail = main.ai_cars.back()
	var target_at: float = fposmod(control.position_of(tail)-control.QUEUE_GAP,control.length)
	var start_at: float = control.position_of(player)
	var distance: float = fposmod(target_at-start_at,control.length)
	var steps := ceili(distance/20.0)
	for i in range(1,steps+1):
		var at := fposmod(start_at+distance*i/steps,control.length)
		player.global_position = player.track.to_global(control.circuit.sample_baked(at))
		player.update_zone_state()
		control._observe_race()
		control._update_caution(0.0)
	check(control.queue.back() == player and absf(control.target_speed(player)-tail.speed_mps)<1.0,"Player settles to queue speed behind the tail")
