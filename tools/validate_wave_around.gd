extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)
func run() -> void:
	var multi := "--multi" in OS.get_cmdline_user_args()
	var pit_cycle := "--pit-cycle" in OS.get_cmdline_user_args()
	var track_id := "mile_oval"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--track="): track_id = arg.trim_prefix("--track=")
	root.set_meta("race_event_directory","res://tmp/wave_test_events")
	root.set_meta("roster_selection",{"track_id":track_id,"session_mode":"race","race_laps":80,"file":"res://content/rosters/icr2_full/manifest.json" if multi else "res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	main.session.show_green()
	var control = main.race_control
	var leader = main.ai_cars[0]
	var lapper = main.ai_cars[1]
	var fixture = load("res://tools/validate_racecraft.gd").new()
	main.player.set_meta("retired",true)
	main.lap_timing.entries[0]["retired"] = true
	var cars: Array = [lapper,leader]
	if multi: cars.insert(1,main.ai_cars[2])
	for entry in main.lap_timing.entries:
		if entry.car in cars: continue
		entry["retired"] = true
		entry.car.set_meta("retired",true)
		entry.car.collision_layer = 0
		entry.car.collision_mask = 0
		entry.car.global_position += Vector3.UP*1000.0
		var unused_driver = entry.car.get_node_or_null("Driver")
		if unused_driver != null: unused_driver.race_plan.retired = true
	for i in range(cars.size()):
		var car = cars[i]
		var d = car.get_node("Driver")
		d.race_plan.failure_progress = INF
		d.visual_smoothing = null
		car.player_state.fuel_gal = 35
		car.player_state.set_engine_running(true)
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		# Prime the production ordered gates at the starting position.
		var entry: Dictionary = {}
		for candidate in main.lap_timing.entries:
			if candidate.car == car: entry = candidate
		var base: float = d.race_length_m*.6-i*25.0
		for step in range(int((d.race_length_m+base)/10.0)):
			fixture.place(car,fposmod(step*10.0,d.race_length_m),0,80.0/3.6)
			main.lap_timing.sample(entry,car.track.to_local(car.global_position),step*.1,(step+1)*.1)
		fixture.place(car,base,0,80.0/3.6)
		entry.previous = car.track.to_local(car.global_position)
		entry.laps = 5 if car == leader else 4
		entry.started = -100.0
		d.start_formation(0,80)
	control.queue.assign(cars)
	for i in range(cars.size()):
		var car = cars[i]
		control.last_position[car] = control.position_of(car)
		control.progress[car] = control.position_of(lapper)-i*25.0
	var saved_progress: Dictionary = control.progress.duplicate()
	control.phase = control.Phase.OPEN
	control.caution_count = 1
	var pace = main.pace_car
	pace.caution_circuit = control.circuit
	pace.phase = pace.Phase.CAUTION
	pace.caution_picked_up = true
	pace.caution_at = fposmod(control.position_of(lapper)+25.0,control.length)
	pace.speed_mps = 80.0/3.6
	pace._place_on(control.circuit,pace.caution_at,true)
	control.caution_strategy_leader = leader
	var leader_driver = leader.get_node("Driver")
	var lapper_driver = lapper.get_node("Driver")
	leader.player_state.fuel_gal = 1
	lapper.player_state.fuel_gal = 5
	var short_plans := 0
	for seed_value in range(100):
		lapper_driver.ratings.variation_seed = seed_value
		control.caution_pit_decisions[leader] = true
		control.caution_pit_decisions[lapper] = true
		control._plan_wave_strategy(70)
		if control.caution_service_targets.has(lapper):
			short_plans += 1
			var plan: Dictionary = control.caution_service_targets[lapper]
			check(plan.fuel < lapper.player_state.fuel_capacity_gal and not plan.tyres,"Wave tactic selects a fuel-only short-fill")
	check(short_plans > 20 and short_plans < 80,"Seeded short-fill strategy creates a mixed field: "+str(short_plans))
	lapper.player_state.punctured = true
	control._plan_wave_strategy(70)
	check(not control.caution_service_targets.has(lapper),"Punctured car cannot gamble on fuel-only service")
	lapper.player_state.punctured = false
	control.caution_pit_decisions.clear()
	control.caution_service_targets.clear()
	leader.player_state.fuel_gal = 35
	lapper.player_state.fuel_gal = 35
	# The shared blend line can put a stopped/refilled car ahead of the leader.
	control.queue.assign([leader])
	control._blend_insert(lapper)
	check(control.queue == [lapper,leader],"Pit return beating leader at blend line becomes wave eligible")
	control.pit_pending[leader] = true
	check(not control._begin_wave_around(),"Leader must finish pit exit before eligibility is settled")
	control.pit_pending.erase(leader)
	control.merging.erase(lapper)
	# Player and AI use the same eligibility, including multi-car wave groups.
	main.player.set_meta("retired",false)
	main.player.player_state.is_in_pit_lane = false
	main.player.player_state.pit_stall_state = main.player.player_state.StallState.NONE
	main.lap_timing.entries[0]["retired"] = false
	control.queue.assign([main.player,lapper,leader])
	control.progress[main.player] = control.progress[lapper]+25.0
	check(control._begin_wave_around() and control.wave_pending.size() == 2,"Every car ahead of leader receives wave, including player")
	check(control.player_instruction().contains("PASS PACE CAR"),"Player receives pass and catch-up instructions")
	control._update_wave_arrivals()
	check(control.wave_pending.size() == 2,"Following another wave car cannot count as reaching the original train")
	control.wave_pending.clear()
	control.wave_processed = false
	control.phase = control.Phase.OPEN
	main.player.set_meta("retired",true)
	main.lap_timing.entries[0]["retired"] = true
	control.queue.assign(cars)
	for car in cars: control.progress[car] = saved_progress[car]
	var before_laps: int = main.lap_timing.entries[2].laps
	if pit_cycle:
		leader.player_state.fuel_gal = 1
		lapper.player_state.fuel_gal = 5
		control.caution_pit_decisions[leader] = true
		control.caution_pit_decisions[lapper] = true
		control.caution_service_targets[lapper] = {"fuel":10.0,"tyres":false}
	else:
		check(control._begin_wave_around(),"Lapped car ahead of scored leader receives wave-around")
		check(control.queue[0] == leader and control.queue.slice(1) == cars.slice(0,cars.size()-1),"Wave cars target tail behind the scored leader")
		check(main.lap_timing.entries[2].laps == before_laps,"Grant never changes scored laps")
		check(not control.pits_open() and not control._gathered(),"Wave phase closes pits and blocks restart")
		check(not control._begin_wave_around(),"Only one wave round per caution")
	var complete := false
	var saw_wave := not pit_cycle
	for tick in range(60*800):
		if tick%60 == 0: await physics_frame
		control._physics_process(1.0/60.0)
		pace._physics_process(1.0/60.0)
		for car in cars: car.get_node("Driver")._physics_process(1.0/60.0)
		main.lap_timing._physics_process(1.0/60.0)
		if tick%1800 == 0:
			print("WAVE sim_s=",tick/60.0," pending=",control.wave_pending.size()," gap=",control.progress[leader]-control.progress[lapper])
			for car in cars:
				var d = car.get_node("Driver")
				print(car.name," speed=",car.speed_mps*3.6," mode=",d.mode," target=",d.formation_speed_kph," traffic=",d.traffic_reason," pos=",car.global_position," lane=",d.formation_lane_m," progress=",control.progress[car])
		if control.phase == control.Phase.WAVE_AROUND:
			saw_wave = true
		if saw_wave and control.phase == control.Phase.OPEN:
			complete = true
			break
	check(complete,"Production AI physically completes wave-around and gathers")
	if pit_cycle:
		check(leader_driver.completed_fuel_stops == 1 and lapper_driver.completed_fuel_stops == 1,"Short-filled car earns wave after both cars complete real pit cycles")
	var scored_gap: float = (main.lap_timing._track_progress(main.lap_timing.entries[1])-main.lap_timing._track_progress(main.lap_timing.entries[2]))/main.lap_timing.gates.size()
	check(scored_gap >= 0 and scored_gap < .25,"Normal gate scoring recovers exactly one lap relative to leader: "+str(scored_gap))
	check(control.wave_pending.is_empty() and control.pits_open(),"Pits reopen after wave completion")
	check(control.caution_status().contains("Wave-around complete"),"Explain the short post-wave pause")
	check(not control._begin_wave_around(),"Reopened pits cannot grant another lap")
	var restarted := false
	var announced := false
	for tick in range(60*500):
		if tick%60 == 0: await physics_frame
		control._physics_process(1.0/60.0)
		pace._physics_process(1.0/60.0)
		for car in cars: car.get_node("Driver")._physics_process(1.0/60.0)
		main.lap_timing._physics_process(1.0/60.0)
		if control.phase == control.Phase.ONE_TO_GREEN and not announced:
			announced = true
			check(tick < 60*10,"One to green follows the radio call without another mandatory lap")
			check(control.caution_status().contains("pulling off"),"Show the pace car departure countdown")
			check(control.pull_away_at-pace.caution_distance < control.length,"Pace car scheduled to leave within one lap")
		if control.phase == control.Phase.GREEN:
			restarted = true
			break
	check(announced and restarted,"Wave procedure proceeds through one-to-green and a real restart")
	check(not control.wave_processed and control.wave_pending.is_empty(),"Restart resets wave state for next caution")
	fixture.free()
	main.free()
	print("WAVE AROUND ","PASSED" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
