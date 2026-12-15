extends SceneTree
## Recorded weak launch, earned momentum, forecast purity and safe following.
var failures: Array[String] = []
const NativeAi = preload("res://game/ai/native_ai.gd")

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var follower = main.get_node("AI_Fisher")
	var leader = main.get_node("AI_Boat")
	var driver = follower.get_node("Driver")
	var rival = leader.get_node("Driver")
	var craft = driver.racecraft
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	for car in [follower,leader]:
		resetter.reset(car)
		car.player_state.request_departure()
		car.player_state.is_in_pit_lane = false
		car.player_state.is_in_pit_speed_zone = false
		car.player_state.fuel_gal = 19.43
		car.player_state.tyre_condition = 1
		car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
		car.get_node("Driver").rivals.assign([follower,leader])
		car.get_node("Driver").performance.enabled = false
	driver.pace_scale = .99
	rival.pace_scale = .98
	# Snapshot values are embedded so this runs without a generated trace.
	var start: float = driver.race_distances[1620]
	var own_progress := 2338.474
	var lead_progress := 2355.668
	fixture.place(follower,fposmod(start+own_progress,driver.race_length_m),0,361.665/3.6)
	fixture.place(leader,fposmod(start+lead_progress,driver.race_length_m),0,357.699/3.6)
	follower.slipstream_strength = .943
	follower.slipstream_drag_reduction = .943*.09
	follower.slipstream_speed_fraction = pow(1.0-follower.slipstream_drag_reduction,-1.0/3.0)-1.0
	driver.desired_speed_kph = 400 # Requested pace must not invent momentum.
	craft.own = craft.coordinates(driver,follower)
	var gap := lead_progress-own_progress
	var original := [follower.speed_mps,follower.slipstream_strength,follower.slipstream_speed_fraction,follower.global_transform]
	var weak_inside: Dictionary = driver.groove_speed.attack_forecast(driver,-1,leader,gap)
	var weak_outside: Dictionary = driver.groove_speed.attack_forecast(driver,1,leader,gap)
	check(not weak_inside.viable and not weak_outside.viable,"Recorded Fisher approach must reject both weak attacks")
	check(original == [follower.speed_mps,follower.slipstream_strength,follower.slipstream_speed_fraction,follower.global_transform],"Forecast must not mutate live car state")
	driver.groove_speed.tow_run_enabled = false
	craft.update(driver,1.0/60)
	check(craft.opponent == null and craft.draft_leader == leader and craft.target_lane == 0 and craft.passing_wait_reason == "waiting_for_run","An unpromising pull-out must retain safe tow following")
	var protected: float = craft.traffic_speed(driver,115)
	check(protected < 115 and driver.traffic_reason.begins_with("collision_guard_"),"Waiting for momentum must retain the collision guard")
	# The same recorded approach becomes viable after a safe period in the tow.
	driver.groove_speed.tow_run_enabled = true
	rival.requested_speed = leader.speed_mps+2
	var prepared: Dictionary = driver.groove_speed.attack_forecast(driver,-1,leader,gap,2.5)
	var too_late: Dictionary = driver.groove_speed.attack_forecast(driver,-1,leader,gap,3.0)
	check(prepared.viable and not too_late.viable,"Forecast must accept a useful build time and reject a dangerously late pull-out")
	craft.update(driver,1.0/60)
	check(craft.opponent == null and craft.tow_run_car == leader and craft.passing_wait_reason == "building_run","A prospective run must prepare in the tow before committing")
	var build_cap: float = craft.traffic_speed(driver,115)
	check(build_cap > protected+1 and build_cap < 115,"A checked future pull-out must release suppressed closure with a finite cap")
	var blocked_lane: float = craft.lane_lateral(driver,craft.tow_run_lane,0)
	var neighbour = main.get_node("AI_Dare")
	neighbour.speed_mps = follower.speed_mps
	craft.nearby.append({"car":neighbour,"gap":-1.0,"lateral":blocked_lane})
	check(not craft._tow_run_guard_allowed(driver,{"car":leader,"gap":gap,"lateral":craft.coordinates(driver,leader).y}),"An occupied escape must immediately cancel the permissive guard")
	craft.nearby.pop_back()
	rival.requested_speed = leader.speed_mps-2
	check(not craft._tow_run_guard_allowed(driver,{"car":leader,"gap":gap,"lateral":craft.coordinates(driver,leader).y}),"A braking leader must restore the strict guard")
	var original_speed: float = leader.speed_mps
	leader.speed_mps = 0
	check(craft.traffic_speed(driver,115) <= protected,"A stopped leader must retain the emergency speed limit")
	leader.speed_mps = original_speed
	rival.requested_speed = leader.speed_mps+2
	var next_entry: int = craft.next_corner_indices[driver.index]
	fixture.place(follower,driver.race_distances[next_entry]-180,0,100)
	craft.own = craft.coordinates(driver,follower)
	check(not craft._lane_change_fits_before_corner(driver,-1,2.5),"A tow build plus pull-out must fit before the corner")
	# A sustained clean-air pace advantage and actual momentum must still pass.
	resetter.reset(follower)
	driver.pace_scale = 1.06
	rival.pace_scale = .90
	fixture.place(follower,fposmod(start+own_progress,driver.race_length_m),0,105)
	fixture.place(leader,fposmod(start+own_progress+22,driver.race_length_m),0,94)
	follower.slipstream_drag_reduction = 0
	follower.slipstream_speed_fraction = 0
	craft.own = craft.coordinates(driver,follower)
	var strong: Dictionary = driver.groove_speed.attack_forecast(driver,-1,leader,22)
	check(strong.viable,"An earned run against a persistently slower leader must reach overlap")
	craft.update(driver,1.0/60)
	check(craft.opponent == leader,"A credible attack must still be selected")
	# Existing overlap is governed by lane/safety commitment, not a fresh forecast.
	check(driver.passing_lane_viable(-1,leader,2),"Existing overlap must not be vetoed by the launch forecast")
	var acceleration: float = follower.available_acceleration(100)
	check(is_equal_approx(acceleration,follower.available_acceleration(100,follower.slipstream_drag_reduction)),"Optional forecast acceleration input must preserve live acceleration")
	check(not driver.groove_speed.planning_active and driver.groove_speed.forecast_contexts.is_empty() and not craft.planning_cache_active and craft.lane_clear_cache.is_empty(),"Planning caches must end before live safety queries")
	# Cross-check straight/corner/seam forecasts, fractional lanes and hold times.
	# --verify-ai-kernels compares every native result with the retained oracle.
	var cases := 0
	for at in [50,800,1000,1300,1990]:
		for speed in [90.0,100.0,110.0]:
			fixture.place(follower,driver.race_distances[at],0,speed)
			fixture.place(leader,fposmod(driver.race_distances[at]+17.2,driver.race_length_m),0,speed-2)
			craft.own = craft.coordinates(driver,follower)
			for candidate in [-1.0,-.5,0.0,.5,1.0]:
				for hold_s in [0.0,.5,2.5]:
					driver.groove_speed.attack_forecast(driver,candidate,leader,17.2,hold_s)
					cases += 1
	driver.groove_speed.begin_planning()
	var cached: Dictionary = driver.groove_speed.attack_forecast(driver,-1,leader,17.2)
	check(cached == driver.groove_speed.attack_forecast(driver,-1,leader,17.2),"Identical queries in one planning update must agree")
	driver.groove_speed.end_planning()
	check(driver.groove_speed.forecast_contexts.is_empty(),"Completed decisions must release cached snapshots")
	await _check_player_attack(driver,main.player,leader,fixture,resetter)
	check(NativeAi.failures == 0,"Native forecast must match the numerical oracle")
	print("ATTACK NATIVE ",JSON.stringify({"cases":cases,"kernels":NativeAi.report()}))
	print("INDY ATTACK FORECAST ",JSON.stringify({"weak_inside":weak_inside,"weak_outside":weak_outside,"prepared":prepared,"too_late":too_late,"strict_cap_mps":protected,"build_cap_mps":build_cap,"strong":strong}))
	for failure in failures: push_error(failure)
	fixture.free()
	resetter.free()
	main.free()
	quit(0 if failures.is_empty() else 1)

func _check_player_attack(driver, player, blocker, fixture, resetter) -> void:
	var craft = driver.racecraft
	var follower = driver.car
	resetter.reset(follower)
	driver.car_ghost = false
	driver.profile_planner.control_elapsed = 1.0
	driver.rivals.assign([follower,player])
	player.player_state.request_departure()
	player.player_state.is_in_pit_lane = false
	player.player_state.is_in_pit_speed_zone = false
	player.set_meta("pit_ghost",false)
	check(not player.has_node("Driver") and driver.groove_speed.forecast_ready,"Use the real player and Indy forecast")
	fixture.place(follower,driver.race_distances[1000],0,105)
	craft.own = craft.coordinates(driver,follower)
	driver.requested_speed = 105
	driver.desired_speed_kph = 105*3.6
	player.speed_mps = 100
	check(driver.passing_lane_viable(-1,player,22),"Observed closure can earn inside overlap by early corner")
	check(not driver.passing_lane_viable(1,player,22),"Player forecast must retain the high-line corner cost")
	fixture.place(follower,driver.race_distances[800],0,105)
	player.global_position = follower.track.to_global(driver._ahead(22))
	craft.own = craft.coordinates(driver,follower)
	player.speed_mps = 104
	check(not driver.passing_lane_viable(-1,player,22),"Weak closure on the player must wait")
	player.speed_mps = 94
	fixture.place(blocker,driver.race_distances[800]-2,-1,105)
	driver.rivals.append(blocker)
	craft.update(driver,1.0/15)
	check(craft.opponent == null and is_zero_approx(craft.target_lane),"A player attack must respect occupied passing space")
	driver.rivals.erase(blocker)
	driver.profile_planner.control_elapsed = 1.0
	craft.update(driver,1.0/15)
	check(craft.opponent == player and craft.target_lane < 0 and craft.lane < 0,"AI should pull inside to pass a slower player on a clear straight")
	# Keep the player on the racing line at constant speed. Let the AI drive
	# the entire pass using its usual steering, speed and traffic clocks.
	Engine.physics_ticks_per_second = 120
	for body in root.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	driver.race_pit_cycle = false
	driver.practice_cycle = false
	var start: float = driver.race_distances[800]+22.0
	var passes: int = craft.passes
	var contacts := 0
	for tick in range(1200):
		await physics_frame
		var distance: float = start+player.speed_mps*tick/120.0
		var point: Vector3 = driver._sample_path(driver.race,driver.race_distances,distance)
		var ahead: Vector3 = driver._sample_path(driver.race,driver.race_distances,distance+2)
		player.global_position = follower.track.to_global(point+Vector3.UP*.1)
		player.look_at(follower.track.to_global(ahead+Vector3.UP*.1))
		player.velocity = -player.global_basis.z*player.speed_mps
		driver._physics_process(1.0/120.0)
		if follower.car_contact_this_step: contacts += 1
	var lead: float = craft.coordinates(driver,follower).x-craft.coordinates(driver,player).x
	print("INDY PLAYER PASS lead_m=",lead," passes=",craft.passes-passes," contacts=",contacts)
	check(craft.passes == passes+1 and lead > 0.0 and contacts == 0,"AI must complete the pass on the player without contact")
