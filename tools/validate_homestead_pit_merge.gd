extends SceneTree
## Drive a real pit departure to a stop for an occupied backstraight merge.

const HOLD_SECONDS := 1.0
const REJOIN_TIMEOUT_SECONDS := 15.0
const FOLLOW_THROUGH_M := 150.0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.set_meta("roster_selection", {
		"track_id": "homestead", "file": "res://content/rosters/icr2_test/manifest.json",
		"session_mode": "practice", "seed": 42, "incident_mode": "off",
		"player_telemetry": false, "ai_telemetry": false,
	})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	if main.ai_cars.size() != 2:
		push_error("Homestead merge test requires two AI cars")
		main.free()
		quit(1)
		return
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	var blocker = main.ai_cars[1]
	var traffic = blocker.get_node("Driver")
	driver.release_delay = 0.0
	driver.stint_laps = 100
	traffic.practice_cycle = false
	traffic.mode = traffic.Mode.RACING
	traffic.index = driver.route_join_index
	traffic.racecraft.lane = -1.0
	traffic.racecraft.target_lane = -1.0
	traffic.racecraft.cooldown_s = 3.0
	traffic.set_physics_process(false)
	var heading: Vector3 = traffic.racecraft.inside[(traffic.index+1)%traffic.race.size()]-driver.route[-1]
	blocker.global_position = car.track.to_global(driver.route[-1])+Vector3.UP*.025
	blocker.rotation.y = atan2(-heading.x,-heading.z)
	blocker.reset_dynamics()
	blocker.update_zone_state()
	traffic._update_car_collisions()

	var hz := Engine.physics_ticks_per_second
	var stopped_ticks := 0
	var release_tick := -1
	var join_tick := -1
	var join_kph := 0.0
	var progress_m := 0.0
	var contact_ticks := 0
	var unsupported_ticks := 0
	var failure := "AI did not stop and yield for the occupied merge"
	for tick in range(60*hz):
		await physics_frame
		if car.car_contact_this_step or blocker.car_contact_this_step:
			contact_ticks += 1
		if driver.mode in [driver.Mode.PIT_EXIT,driver.Mode.RACING] and not car.has_road_support():
			unsupported_ticks += 1
		if release_tick < 0:
			if driver.mode == driver.Mode.RACING:
				failure = "AI joined while traffic still occupied the merge"
				break
			var yielding: bool = driver.mode == driver.Mode.PIT_EXIT and not driver.merge_committed and driver.merge_blocker == str(blocker.name)
			stopped_ticks = stopped_ticks+1 if yielding and car.speed_mps < .25 else 0
			if stopped_ticks >= roundi(HOLD_SECONDS*hz):
				print("HOMESTEAD MERGE stopped at %.1f m before route end, %.1f km/h" % [driver.route_distances[-1]-driver.route_distances[driver.index],car.speed_mps*3.6])
				release_tick = tick
				traffic.set_physics_process(true)
				failure = "AI did not reach racing mode after traffic pulled away"
		elif driver.mode == driver.Mode.RACING:
			if join_tick < 0:
				join_tick = tick
				join_kph = car.speed_mps*3.6
				failure = "AI did not drive clear of the merge after joining"
			progress_m = fposmod(driver.race_distances[driver.index]-driver.race_distances[driver.route_join_index],driver.race_length_m)
			if progress_m >= FOLLOW_THROUGH_M and progress_m < driver.race_length_m*.5 and not car.get_meta("pit_ghost",false):
				failure = ""
				break
		if release_tick >= 0 and tick-release_tick >= roundi(REJOIN_TIMEOUT_SECONDS*hz):
			break

	if not failure.is_empty():
		push_error("%s (mode=%d, index=%d, speed=%.1f km/h, traffic=%s)" % [failure,driver.mode,driver.index,car.speed_mps*3.6,driver.traffic_reason])
	if contact_ticks > 0: push_error("Vehicle contact during the departure or merge")
	if unsupported_ticks > 0: push_error("AI lost road support during the departure or merge")
	var passed := failure.is_empty() and contact_ticks == 0 and unsupported_ticks == 0
	var join_seconds := float(join_tick-release_tick)/hz if join_tick >= 0 else -1.0
	print("HOMESTEAD MERGE %s rejoin_s=%.2f rejoin_kph=%.1f progress_m=%.1f contact_ticks=%d unsupported_ticks=%d" % ["PASSED" if passed else "FAILED",join_seconds,join_kph,progress_m,contact_ticks,unsupported_ticks])
	main.free()
	quit(0 if passed else 1)
