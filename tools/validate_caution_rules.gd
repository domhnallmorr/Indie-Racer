extends SceneTree
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	root.set_meta("roster_selection",{"session_mode":"race","file":"res://content/rosters/icr2_full/manifest.json","seed":42,"player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	var control = main.race_control
	main.player.global_transform = main.get_node("MileOval").global_transform*main.track_data.pit_box_transform()
	main.player.update_zone_state()
	for i in range(main.ai_cars.size()):
		var car = main.ai_cars[i]
		var entry: Dictionary = main.lap_timing.entries[i+1]
		entry.retired = i >= 3
		car.set_meta("retired",i >= 3)
		if i < 3:
			car.global_position = car.track.to_global(control.circuit.sample_baked(200-i*40))
			car.update_zone_state()
			entry.previous = car.track.to_local(car.global_position)
			entry.laps = [6,4,5][i]
			entry.armed = true
			entry.expected = 1
	var lead = main.ai_cars[0]
	var lapper = main.ai_cars[1]
	var third = main.ai_cars[2]
	lead.speed_mps = 65.0
	lapper.speed_mps = 60.0
	check(control.call_caution("Rules test"),"Yellow accepted during race")
	check(control.queue == [lead,lapper,third],"Lapped car stays in physical queue position")
	check(is_equal_approx(control.target_speed(lead),65.0),"Yellow starts easing from the leader's speed at the flag")
	check(is_equal_approx(control.target_speed(lapper),60.0),"Each follower eases from its own speed at the flag")
	check(is_equal_approx(lead.get_node("Driver").formation_speed_kph,65.0*3.6),"Formation driver receives the eased yellow target")
	check_yellow_traffic_rollout(lapper,third)
	control.elapsed = 0.45
	check(is_equal_approx(control.target_speed(lead),64.55),"Yellow begins with a gentle speed reduction while drivers lift")
	var pedals: Vector2 = control.yellow_slowdown_pedals(lead,control.target_speed(lead))
	check(is_zero_approx(pedals.y),"Yellow rolls off the throttle before adding any brake")
	control.elapsed = 2.0
	check(is_equal_approx(control.target_speed(lead),58.8),"Yellow target falls progressively after the lift")
	pedals = control.yellow_slowdown_pedals(lead,control.target_speed(lead))
	check(pedals.x == 0.0 and pedals.y > 0.0 and pedals.y < .2,"Yellow applies light braking after the lift when needed")
	lead.speed_mps = 15.0
	check(control.target_speed(lapper) < 35.0,"A slow car ahead can still require stronger braking")
	check(not control.yellow_slowdown_pedals(lapper,control.target_speed(lapper)).is_finite(),"Traffic braking takes priority over the yellow slowdown")
	control.elapsed = 13.0
	check(is_equal_approx(control.target_speed(lead),main.track_data.pace_speed_kph/3.6),"Yellow settles to the regular pace target")
	lead.speed_mps = 0.0
	lapper.speed_mps = 0.0
	control.elapsed = 0.0
	check(main.lap_timing.entries[2].laps == 4,"No free lap awarded")
	check(control.committed.has(main.player) and control.may_service(main.player),"Already in pits may complete service")
	control.committed.erase(main.player)
	main.player_state._physics_process(.5)
	check(main.player_state.pit_stall_state == main.player_state.StallState.NONE,"Closed pit arrival does not begin player service")
	var player_fuel: float = main.player_state.fuel_gal
	main.player_state.fuel_gal = main.player_state.fuel_per_lap_gal*.5
	main.player_state._physics_process(.5)
	check(main.player_state.pit_stall_state == main.player_state.StallState.SERVICING,"Emergency arrival begins player refuelling")
	main.player_state.pit_stall_state = main.player_state.StallState.NONE
	main.player_state.set_engine_running(true)
	main.player_state.fuel_gal = player_fuel
	main.player_state.fuel_burn_factor = control.FUEL_FACTOR
	var black_box = main.get_node("HUD/BlackBox")
	black_box.active_page = 3
	black_box.refresh()
	check(black_box.footer.text.contains("45%") and black_box.status.text.contains("YELLOW"),"Fuel panel explains yellow consumption and green range")
	main._update_hud()
	var hud = main.get_node("HUD/Panel")
	check(hud.display.flag == "CAUTION" and hud.display.pits == "PITS CLOSED","HUD shows pit closure")
	check(hud.notes.text.contains("Rules test") and not hud.display.has("pace"),"In-pit instructions retain the caution cause without an on-track pace target")
	var tv = main.get_node("HUD/TVTiming")
	tv.set_display(true,false)
	tv._refresh()
	check(tv.caution_heading.contains("PITS CLOSED") and tv.caution_status == "Rules test","Broadcast shows the cause and pit status")
	main.lap_timing.clock = control.caution_started+76.0
	control.elapsed = 76.0
	tv._refresh()
	check(tv.caution_heading.ends_with("1:16") and tv.caution_status.to_lower().contains("pace car"),"TV clock continues as the reason changes to pickup")
	check(not control.may_service(lead),"Closed pits deny normal new service")
	var saved: float = lead.player_state.fuel_gal
	lead.player_state.fuel_gal = lead.player_state.fuel_per_lap_gal*.5
	check(control.may_service(lead) and control.should_pit(lead.get_node("Driver")),"Emergency fuel stop allowed")
	lead.player_state.fuel_gal = saved
	control.progress[lapper] = control.progress[lead]+10.0
	check(control.target_speed(lapper) <= 3.0 and not control._gathered(),"Illegal pass must yield, never catch up an extra lap")
	control.progress[lapper] = control.progress[lead]-40.0
	# A later call cancels the restart and starts a fresh open-pit lap.
	control.phase = control.Phase.ONE_TO_GREEN
	check(not control.call_caution("Additional incident"),"Additional incident does not create duplicate caution")
	check(control.phase == control.Phase.OPEN and control.caution_count == 1,"Additional incident cancels one-to-green")
	check(control.caution_status().contains("Restart cancelled") and control.caution_status().contains("Additional incident"),"Explain the restart delay")
	control.commit_pit(lapper)
	check(control.queue == [lead,third] and control.may_service(lapper),"Pit commitment removes car from running train")
	main.lap_timing.clock = 123.0
	control._restart()
	tv._refresh()
	main._update_hud()
	check(hud.display.flag == "GREEN FLAG" and not hud.display.has("pits"),"Restart clears caution rows from the driving HUD")
	check(tv.caution_heading.is_empty() and tv.caution_status.is_empty(),"Green clears the broadcast message")
	check(tv.caution_stops.is_empty() and control.caution_emergency_services.is_empty(),"Green clears that caution's emergency stop list")
	check(main.lap_timing.clock == 123.0 and main.lap_timing.entries[2].laps == 4,"Restart preserves clock and lap scores")
	check(lead.get_node("Driver").mode == 2,"Restart releases formation driver")
	check(main.player_state.fuel_burn_factor == 1.0,"Restart restores player fuel burn")
	var first: Dictionary = main.lap_timing.entries[1]
	var second: Dictionary = main.lap_timing.entries[2]
	first.laps = 7
	second.laps = 7
	first.expected = 1
	second.expected = 1
	first.previous = Vector3(100,0,125)
	second.previous = Vector3(150,0,125)
	first.order = 0
	second.order = 1
	check(main.lap_timing.standings()[0] == second,"Cars within one sector rank by actual progress, not original grid")
	# An incident can happen while every survivor is already in the pits.
	for car in [lead,lapper,third]:
		var driver = car.get_node("Driver")
		driver.mode = driver.Mode.WAITING
		car.global_transform = driver.pit_box_pose
		car.update_zone_state()
	check(control.call_caution("All survivors pitting"),"Yellow may begin with no on-track leader")
	check(control.queue.is_empty() and control.may_service(lead),"Existing pit cars remain eligible for service")
	control._restart()
	check_emergency_stops(main,lead,lapper,third)
	control._restart()
	check_parked_player_pit_spacing(main,lead)
	main.session.session_type = main.session.SessionType.PRACTICE
	check(not control.call_caution(),"Practice never deploys caution")
	main.session.session_type = main.session.SessionType.RACE
	main.session.finish_race()
	check(not control.call_caution(),"Finished race rejects caution")
	main.free()
	check_spectator_status()
	await check_homestead_rollout()
	print("CAUTION RULES ","PASSED" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)

func check_spectator_status() -> void:
	root.set_meta("roster_selection",{"track_id":"kansas","session_mode":"race","spectator":true,"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	main.get_node("HUD/RaceUI")._update_driving_panels()
	var tv = main.get_node("HUD/TVTiming")
	var control = main.race_control
	control.call_caution("Debris on track")
	check(not control._pit_cycles_active() and not control.timing_entries.has(main.player),"Spectator has no pit cycle to wait for")
	tv._refresh()
	check(tv.show_broadcast and tv.caution_status == "Debris on track" and not main.get_node("HUD/Panel").visible,"Spectators see the cause without the driver HUD")
	var pace = main.pace_car
	pace.caution_picked_up = true
	var pit_at: float = control.circuit.get_closest_offset(main.track_data.pit_path[0])
	var notice: float = main.track_data.pace_speed_kph/3.6*control.RADIO_NOTICE_SECONDS
	pace.caution_at = fposmod(pit_at-600.0,control.length)
	var remaining: float = control._next_pull_away()-pace.caution_distance
	check(remaining >= notice and remaining < 600.0,"Use the upcoming approach with radio notice")
	pace.caution_at = fposmod(pit_at-50.0,control.length)
	remaining = control._next_pull_away()-pace.caution_distance
	check(remaining > control.length*.5 and remaining < control.length,"Too late to take this pit approach, use the next one")
	control.phase = control.Phase.OPEN
	control.phase_distance = pace.caution_distance-control.length*.5
	tv._refresh()
	check(tv.caution_status.contains("50%") and tv.caution_heading.contains("PITS OPEN"),"Spectators see how much of the open lap has elapsed")
	var driver = main.ai_cars[1].get_node("Driver")
	var ai = main.ai_cars[1]
	ai.player_state.fuel_gal = ai.player_state.fuel_per_lap_gal*.5
	control.phase = control.Phase.CLOSED
	driver._begin_pit_entry()
	check(control.emergency_fuel_stops.has(ai),"Kansas AI enters for emergency fuel")
	tv._refresh()
	check(tv.caution_stops.is_empty(),"Entering closed pits alone does not count as an emergency stop")
	control.phase = control.Phase.OPEN
	tv._refresh()
	check(tv.caution_status.contains("1 still to finish"),"Live pit count takes priority over lap progress")
	ai.global_transform = driver.pit_box_pose
	ai.speed_mps = 0.0
	driver._update_race_pits()
	check(ai.player_state.pit_stall_state == ai.player_state.StallState.SERVICING and not ai.player_state.service_fuel_only and ai.player_state.service_target_fuel > 2.0*ai.player_state.fuel_per_lap_gal,"Kansas AI receives a normal stop if the pits open before reaching the box")
	tv._refresh()
	check(tv.caution_stops.is_empty(),"Normal service after pits open stays off the emergency list")
	control.phase = control.Phase.WAVE_AROUND
	control.wave_pending[main.ai_cars[0]] = true
	tv._refresh()
	check(tv.caution_heading.contains("PITS CLOSED") and tv.caution_status.contains("1 still to rejoin"),"Wave-around reports who is still catching up")
	ai.player_state.start_race_service()
	var puncture_car: Node3D = main.ai_cars[0]
	puncture_car.player_state.punctured = true
	puncture_car.player_state.start_race_service()
	tv._refresh()
	check(tv.caution_stops.size() == 2
		and tv.caution_stops[0].name.contains(ai.get_meta("driver_name")) and tv.caution_stops[0].service == "Fuel"
		and tv.caution_stops[1].name.contains(puncture_car.get_meta("driver_name")) and tv.caution_stops[1].service == "Puncture",
		"Broadcast names both drivers who received emergency service and shows the reason")
	control.phase = control.Phase.OPEN
	control.emergency_fuel_stops.clear()
	tv._refresh()
	check(tv.caution_stops.size() == 2,"Emergency stops stay visible through the rest of the caution")
	main.session.show_checkered(20.0)
	tv._refresh()
	check(tv.caution_heading.is_empty() and tv.caution_status.is_empty(),"Checkered flag also clears the message under yellow")
	check(tv.caution_stops.is_empty() and control.caution_emergency_services.is_empty(),"Checkered clears the emergency stop list")
	main.free()

func check_yellow_traffic_rollout(follower: Node3D, ahead: Node3D) -> void:
	var driver = follower.get_node("Driver")
	var saved_pose := ahead.global_transform
	var saved_speed: float = ahead.speed_mps
	var follower_speed: float = follower.speed_mps
	var saved_rivals: Array = driver.rivals.duplicate()
	var saved_ghost: bool = driver.car_ghost
	var ahead_was_ghost: bool = ahead.get_meta("pit_ghost",false)
	driver.rivals.assign([ahead])
	driver.car_ghost = false
	ahead.set_meta("pit_ghost",false)
	ahead.global_transform = follower.global_transform.translated(-follower.global_basis.z*25.0)
	ahead.speed_mps = follower.speed_mps
	check(is_equal_approx(driver._traffic_speed(60.0),60.0),"Same-speed traffic ahead leaves room for the yellow roll-off")
	ahead.speed_mps = 15.0
	check(driver._traffic_speed(60.0) < 30.0 and driver.traffic_reason.begins_with("following_"),"Fast-closing traffic still has priority over the yellow roll-off")
	ahead.global_position = follower.global_position-follower.global_basis.z*12.0
	follower.speed_mps = follower.track_data.pace_speed_kph/3.6
	ahead.speed_mps = follower.speed_mps
	check(driver._traffic_speed(60.0) < follower.speed_mps,"At pace speed the follower opens a short gap to the car ahead")
	ahead.global_transform = saved_pose
	ahead.speed_mps = saved_speed
	follower.speed_mps = follower_speed
	ahead.set_meta("pit_ghost",ahead_was_ghost)
	driver.rivals.assign(saved_rivals)
	driver.car_ghost = saved_ghost

func check_homestead_rollout() -> void:
	root.set_meta("roster_selection",{"track_id":"homestead","session_mode":"race","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.get_node("SpotterAudio").enabled = false
	root.add_child(main)
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.session.show_green()
	var car = main.player
	var control = main.race_control
	var driver = main.ai_cars[0].get_node("Driver")
	for entry in main.lap_timing.entries:
		if entry.car != car:
			entry.retired = true
			entry.car.set_meta("retired",true)
	var start_at: float = control.circuit.get_closest_offset(driver.race[275])
	var start: Vector3 = control.circuit.sample_baked(start_at)
	var forward: Vector3 = (control.circuit.sample_baked(start_at+2.0)-start).slide(Vector3.UP).normalized()
	car.reset_dynamics()
	car.global_transform = car.track.global_transform*Transform3D(Basis.looking_at(forward),start+Vector3.UP*.1)
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	car.player_state.set_engine_running(true)
	car.update_zone_state()
	await physics_frame
	await physics_frame
	var speed := 82.0
	car.speed_mps = speed
	car.velocity = -car.global_basis.z*speed
	car.sim.u = speed
	car.sim.gear = 6
	car.sim.front_omega = speed/car.sim.p.front_radius_m
	car.sim.rear_omega = speed/car.sim.p.rear_radius_m
	car.sim.engine_omega = car.sim.rear_omega*car.sim.ratio()
	car.sim.throttle = .8
	check(control.call_caution("Homestead corner rollout") and control.queue == [car],"Homestead: yellow accepted at speed in the bend")
	var dt := 1.0/Engine.physics_ticks_per_second
	var peak_slowdown := 0.0
	var sample_ticks := roundi(.2*Engine.physics_ticks_per_second)
	var sample_speed := speed
	var hit_wall := false
	for tick in range(Engine.physics_ticks_per_second*4):
		await physics_frame
		var at: float = control.position_of(car)
		var ahead: Vector3 = control.circuit.sample_baked(fposmod(at+30.0,control.length))
		var offset: Vector3 = car.to_local(car.track.to_global(ahead))
		var curvature := -2.0*offset.x/maxf(Vector2(offset.x,offset.z).length_squared(),1.0)
		var lock: float = car.sim.steering_lock_at_speed(car.speed_mps)
		var steer := clampf(atan(curvature*car.sim.p.wheelbase_m)*1.15/deg_to_rad(lock),-1.0,1.0)
		car.drive_step(dt,1.0,0.0,steer)
		if tick == int(.45/dt):
			check(car.sim.throttle > .3 and car.sim.throttle < .5,"Homestead: held throttle rolls off through the first half-second")
		if (tick+1)%sample_ticks == 0:
			peak_slowdown = maxf(peak_slowdown,(sample_speed-car.speed_mps)/(sample_ticks*dt))
			sample_speed = car.speed_mps
		hit_wall = hit_wall or not car.wall_impact_this_step.is_empty()
		control._update_caution(dt)
	check(car.speed_mps < speed-6.0 and peak_slowdown < 8.0,"Homestead: yellow sheds speed gradually through the bend")
	check(not hit_wall and car.front_wing_damage == car.FrontWingDamage.INTACT,"Homestead: corner rollout stays clear of the wall")
	print("HOMESTEAD YELLOW speed=",speed*3.6," to ",car.speed_mps*3.6," km/h, peak slowdown=",peak_slowdown," m/s², wall contact=",hit_wall)
	main.free()

func check_parked_player_pit_spacing(main, following: Node3D) -> void:
	var player: Node3D = main.player
	var state = player.player_state
	var control = main.race_control
	var driver = following.get_node("Driver")
	driver.mode = driver.Mode.PIT_ENTRY
	driver.rivals.assign([player])
	control.phase = control.Phase.OPEN
	player.global_transform = state.stall_pose
	player.speed_mps = 0.0
	state.is_in_pit_lane = true
	state.pit_stall_state = state.StallState.RELEASING
	following.global_transform = player.global_transform
	following.global_position += player.global_basis.z*7.0
	following.speed_mps = 0.0
	check(control.pit_follow_speed(following,10.0) == 10.0,"A serviced player stationary in their stall does not hold pit traffic")
	check(driver._traffic_speed(10.0) == 10.0,"AI pit entry clears a player parked in the adjacent stall")
	following.global_position = player.global_position-player.global_basis.x*4.0
	check(driver._departure_clear(),"AI departure clears a player parked in the adjacent stall")
	following.global_position = player.global_position+player.global_basis.z*7.0
	player.global_position -= player.global_basis.z*3.0
	following.global_position -= player.global_basis.z*3.0
	check(control.pit_follow_speed(following,10.0) < 1.0,"A player stopped outside their stall still holds following pit traffic")
	check(driver._traffic_speed(10.0) < 1.0,"AI pit entry yields to a stopped player in the lane")
	following.global_position = player.global_position-player.global_basis.x*4.0
	check(not driver._departure_clear(),"AI departure yields to a stopped player in the lane")
	control._restart()

func check_emergency_stops(main, lead: Node3D, lapper: Node3D, third: Node3D) -> void:
	var control = main.race_control
	var player: Node3D = main.player
	var state = player.player_state
	control.pit_pending.clear()
	control.event_states.clear()
	control.blend_previous.clear()
	control.phase = control.Phase.CLOSED
	state.fuel_gal = state.fuel_per_lap_gal*.5
	state.punctured = true
	player.front_wing_damage = player.FrontWingDamage.SEVERE
	control._observe_race()
	check(control.player_instruction().contains("EMERGENCY FUEL ONLY"),"Closed-pit entry tells the player to take fuel only and rejoin at the rear")
	control.phase = control.Phase.OPEN
	state._physics_process(.5)
	check(state.pit_stall_state == state.StallState.SERVICING and not state.service_fuel_only and state.service_change_tyres,"Opening on approach allows normal service")
	check(control.player_instruction().contains("NORMAL SERVICE") and control.player_instruction().contains("REJOIN AT REAR"),"Normal service preserves the closed-entry rear slot")
	state._physics_process(state.service_duration_seconds)
	check(not state.punctured and player.front_wing_damage != player.FrontWingDamage.SEVERE,"Player gets tyres and wing repair")

	for car in [lead,third]:
		var at: float = control.blend_at-(60.0 if car == lead else 85.0)
		car.global_position = car.track.to_global(control.circuit.sample_baked(at))
		car.get_node("Driver").mode = car.get_node("Driver").Mode.FORMATION
		control.progress[car] = at
		control.last_position[car] = control.position_of(car)
	control.queue.assign([lead,third])
	control.blend_previous[player] = control.blend_point-control.blend_heading
	player.global_position = player.track.to_global(control.blend_point+control.blend_heading)
	control._observe_race()
	check(control.player_instruction().contains("WAIT FOR THE REAR OF THE FIELD"),"The player gets a hold instruction on the exit apron")
	state.is_in_pit_lane = false
	check(control.queue == [lead,third,player] and control.target_speed(player) <= 3.0,"Player crossing ahead of the field takes the rear slot and yields")
	main._update_hud()
	var hud = main.get_node("HUD/Panel")
	check(hud.display.action == "LET THROUGH" and hud.display.ahead.number == str(third.get_meta("roster_entry").number),"HUD identifies the correct assigned car after an illegal pass")

	var driver = lapper.get_node("Driver")
	var ai_state = lapper.player_state
	control.phase = control.Phase.WAVE_AROUND
	ai_state.fuel_gal = ai_state.fuel_per_lap_gal*.5
	driver.mode = driver.Mode.FORMATION
	driver.index = driver.pit_entry_index
	lapper.global_position = lapper.track.to_global(driver.race[driver.index])
	driver._update_race_pits()
	check(driver.mode == driver.Mode.PIT_ENTRY,"AI enters the closed pits for emergency fuel during a wave-around")
	lapper.global_transform = driver.pit_box_pose
	lapper.speed_mps = 0.0
	driver._update_race_pits()
	var expected: float = 2.0*main.track_data.circuit_length_m*ai_state.fuel_per_lap_gal/ai_state.fuel_reference_lap_m
	check(ai_state.pit_stall_state == ai_state.StallState.SERVICING and not ai_state.service_change_tyres and is_equal_approx(ai_state.service_target_fuel,expected),"AI takes the same two-lap fuel-only service")
	driver.mode = driver.Mode.PIT_EXIT
	control.blend_previous[lapper] = control.blend_point-control.blend_heading
	lapper.global_position = lapper.track.to_global(control.blend_point+control.blend_heading)
	check(not driver._merge_clear() and driver.merge_blocker == "caution_tail","AI waits at a merge gate upstream of the blend timing plane")
	control._observe_race()
	check(control.queue == [lead,third,player,lapper],"An AI emergency return queues behind an earlier emergency return")
	check(not driver._merge_clear() and driver.merge_blocker == "caution_tail","AI waits on the apron while it is still ahead of its assigned predecessor")

	# A regular return can take its physical slot while the two emergency cars yield.
	control.queue.erase(third)
	control._blend_insert(third)
	check(control.queue == [lead,third,player,lapper],"A regular pit return uses the blend order ahead of cars still rejoining at the rear")
	main.lap_timing.entries[2].laps = 20
	driver.mode = driver.Mode.FORMATION
	control.phase = control.Phase.OPEN
	check(not control._begin_wave_around() and control.wave_processed and control.wave_pending.is_empty() and main.lap_timing.entries[2].laps == 20,"An emergency penalty for the scored leader grants no wave-around or scored lap change")
