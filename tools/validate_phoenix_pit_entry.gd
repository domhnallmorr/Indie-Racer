extends SceneTree
## Green-flag pit entries from all three grooves to the first and last AI stalls.
const DT := 1.0/60.0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, scenario: String, message: String) -> void:
	if not ok:
		failures.append(scenario+": "+message)

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"phoenix","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","incident_mode":"off","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	driver.rivals.clear()
	for stall in [1,main.track_data.pit_boxes.size()-1]:
		for lane in [-1,0,1]:
			var scenario := "stall %d, lane %d" % [stall,lane]
			driver.mode = driver.Mode.RACING
			driver.index = driver.pit_entry_index+(7 if lane == 1 else 0)
			var at: int = driver.index
			var start: Vector3 = driver.race[at]
			if lane != 0:
				start = driver.racecraft.inside[at] if lane < 0 else driver.racecraft.outside[at]
			var heading: Vector3 = driver.race[(at+1)%driver.race.size()]-driver.race[at]
			car.global_transform = Transform3D(Basis.looking_at(heading.normalized()),car.track.to_global(start)+Vector3.UP*.12)
			car.reset_dynamics()
			car.speed_mps = 255.0/3.6
			car.player_state.pit_stall_state = car.player_state.StallState.NONE
			car.update_zone_state()
			driver.pit_box_pose = car.track.global_transform*main.track_data.pit_box_transform(stall)
			driver.stint_start_laps = driver._timed_laps()-driver.stint_laps
			driver._update_practice_cycle()
			check(driver.mode == driver.Mode.PIT_ENTRY,scenario,"Missed the normal practice pit trigger")
			var turn_speed := INF
			var turn_lateral := -INF
			var peak_error := 0.0
			var limiter_arrival := -1.0
			var limiter_peak := 0.0
			var stop_time := -1.0
			for tick in range(1800):
				await physics_frame
				var previous_speed: float = car.speed_mps*3.6
				driver._physics_process(DT)
				if driver.mode == driver.Mode.WAITING:
					stop_time = tick*DT
					break
				var progress: float = driver.route_distances[driver.index]
				if progress >= 140.0 and progress <= 180.0:
					turn_speed = minf(turn_speed,car.speed_mps*3.6)
					turn_lateral = maxf(turn_lateral,driver.racecraft.coordinates(driver,car).y)
				peak_error = maxf(peak_error,driver.current_line_error)
				if car.player_state.is_in_pit_speed_zone:
					if limiter_arrival < 0.0: limiter_arrival = previous_speed
					limiter_peak = maxf(limiter_peak,car.speed_mps*3.6)
			var limit: float = main.track_data.speed_limit_kph
			check(is_finite(turn_speed) and turn_speed > 230.0,scenario,"Slows too early through the Turns 3–4 transition")
			check(is_finite(turn_lateral) and turn_lateral < -5.0,scenario,"Leaves the lower groove through Turns 3–4")
			var arrival_margin := 1.0 if stall == 1 else 18.0
			check(limiter_arrival >= limit-arrival_margin and limiter_arrival <= limit+1.5,scenario,"Reaches the limiter too slowly or too fast")
			check(limiter_peak <= limit+.1,scenario,"Exceeds the speed limit in pit lane")
			check(peak_error < 2.0,scenario,"Strays from the pit-entry route")
			check(stop_time >= 0.0 and car.global_position.distance_to(driver.pit_box_pose.origin) < .1,scenario,"Fails to stop in the assigned box")
			print("PHOENIX PIT ENTRY ",scenario," turn_kph=",turn_speed," turn_lateral_m=",turn_lateral," limiter_arrival_kph=",limiter_arrival," stop_s=",stop_time," max_error_m=",peak_error)
	main.free()
	for failure in failures: push_error(failure)
	print("PHOENIX PIT ENTRY failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
