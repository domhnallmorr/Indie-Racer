extends SceneTree
## Compare isolated Indianapolis stops from Turn 4 commitment to race-line rejoin.
const DT := 1.0/60.0

func _initialize() -> void:
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/icr2_test/manifest.json","seed":123,"session_mode":"race","race_laps":80,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	call_deferred("measure")

func measure() -> void:
	var compare_track := "--compare-track" in OS.get_cmdline_user_args()
	var target_distance := 0.0
	var pit_total := 0.0
	var limits := [96.56064,96.56064] if compare_track else [80.0,96.56064]
	for run in range(limits.size()):
		var limit: float = limits[run]
		var stay_out: bool = compare_track and run == 1
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		for body in main.find_children("*","CollisionObject3D",true,false):
			body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		main.process_mode = Node.PROCESS_MODE_DISABLED
		main.track_data.speed_limit_kph = limit
		main.session.show_green()
		var car = main.ai_cars[0]
		var driver = car.get_node("Driver")
		driver.rivals.clear()
		driver.release_delay = INF
		driver.race_plan.failure_progress = INF
		car.player_state.fuel_gal = driver.pit_fuel_trigger_gal*.5
		driver.mode = driver.Mode.RACING
		driver.index = driver.pit_entry_index
		driver.pit_box_pose = car.track.global_transform*main.track_data.pit_box_transform(1)
		var at: int = driver.index
		var heading: Vector3 = driver.race[(at+1)%driver.race.size()]-driver.race[at]
		car.global_transform = Transform3D(Basis.looking_at(heading.normalized()),car.track.to_global(driver.race[at])+Vector3.UP*.16)
		car.reset_dynamics()
		car.speed_mps = 350.0/3.6
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		car.update_zone_state()
		var start_s: float = driver.racecraft.coordinates(driver,car).x
		if stay_out:
			driver.race_pit_cycle = false
			driver.practice_cycle = false
			# Enough fuel to cover this section without a starvation retirement.
			car.player_state.fuel_gal = 2.0
		else:
			driver._update_race_pits()
			assert(driver.mode == driver.Mode.PIT_ENTRY)
		var arrival := -1.0
		var departure := -1.0
		var limiter_exit := -1.0
		var finish := -1.0
		for tick in range(9000):
			await physics_frame
			driver._physics_process(DT)
			var time := (tick+1)*DT
			if arrival < 0.0 and driver.mode == driver.Mode.WAITING:
				arrival = time
				# Hold identical service duration in both runs.
				driver.service_duration_seconds = 11.5
				car.player_state.service_duration_seconds = 11.5
			if departure < 0.0 and driver.mode == driver.Mode.PIT_EXIT: departure = time
			if departure >= 0.0 and limiter_exit < 0.0 and not car.player_state.is_in_pit_speed_zone: limiter_exit = time
			var distance: float = fposmod(driver.racecraft.coordinates(driver,car).x-start_s,driver.race_length_m)
			if (stay_out and distance >= target_distance) or (not stay_out and driver.mode == driver.Mode.RACING):
				finish = time
				if not stay_out: target_distance = distance
				break
		assert(finish > 0.0,"Stop must complete and rejoin")
		if stay_out:
			print("GREEN FLAG COMPARISON distance_m=",target_distance," stay_out_s=",finish," pit_total_s=",pit_total," net_loss_s=",pit_total-finish)
		else:
			pit_total = finish
			print("PITSTOP limit_kph=",limit," entry_s=",arrival," service_s=",departure-arrival," exit_s=",finish-departure," to_limiter_exit_s=",limiter_exit," total_s=",finish)
		main.free()
	quit()
