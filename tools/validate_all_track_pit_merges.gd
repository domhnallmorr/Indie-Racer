extends SceneTree
## Actual track routes: blocked/released merges, circulating traffic, and queues.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	var tracks: Array[String] = []
	for folder in DirAccess.get_directories_at("res://content/tracks"):
		if FileAccess.file_exists("res://content/tracks/"+folder+"/ai/race.lp.json"):
			tracks.append(folder)
	tracks.sort()
	for track_id in tracks:
		root.set_meta("roster_selection",{"track_id":track_id,"file":"res://content/rosters/icr2_test/manifest.json","session_mode":"practice","player_telemetry":false,"ai_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		main.process_mode = Node.PROCESS_MODE_DISABLED
		var car = main.ai_cars[0]
		var driver = car.get_node("Driver")
		var other = main.ai_cars[1]
		var rival = other.get_node("Driver")
		driver.mode = driver.Mode.PIT_EXIT
		driver.practice_cycle = false
		driver.rivals.assign([other])
		for i in range(driver.route.size()):
			if driver.route_distances[i] <= driver.merge_gate_m: driver.index = i
		car.global_position = car.track.to_global(driver.route[driver.index])
		car.speed_mps = 0
		rival.mode = rival.Mode.RACING
		other.set_meta("pit_ghost",false)
		other.global_position = car.track.to_global(driver.route[-1])
		rival.index = driver.route_join_index
		other.speed_mps = 0
		check(driver._pit_exit_speed() == 0 and not driver.merge_committed,track_id+": occupied join must block")
		# A car ahead of the crossing cannot hold a stopped departure forever.
		rival.index = (driver.route_join_index+150)%driver.race.size()
		other.global_position = car.track.to_global(driver.race[rival.index])
		check(driver._pit_exit_speed() > 0 and driver.merge_committed,track_id+": clear join restarts")
		var original: Dictionary = driver.pit_profile.duplicate(true)
		var slow_time := INF
		for cruise in [100.0,270.0]:
			driver.pit_profile.exit_speed_by_remaining_m = [[1.0,cruise],[10000.0,cruise]]
			driver.merge_committed = false
			var times: PackedFloat64Array = driver._merge_arrival_times(driver.route_distances[driver.index])
			check(is_finite(times[-1]) and times[-1] > 0,track_id+": finite restart forecast")
			check(times[-1] <= slow_time+.001,track_id+": faster speed profile cannot predict a later arrival")
			slow_time = times[-1]
			# Three-car packet passes every 18 s, leaving a usable gap.
			var released := false
			for tick in range(360):
				var seconds := tick*.1
				var clear := true
				for slot in range(3):
					var arc: float = driver.race_distances[driver.route_join_index]-300-slot*180+90*fposmod(seconds,18.0)
					var local: Vector3 = driver._sample_path(driver.race,driver.race_distances,fposmod(arc,driver.race_length_m))
					other.global_position = car.track.to_global(local)
					other.speed_mps = 90
					rival.index = driver.route_join_index
					for i in range(driver.race.size()):
						if local.distance_squared_to(driver.race[i]) < local.distance_squared_to(driver.race[rival.index]): rival.index = i
					clear = driver._merge_clear() and clear
				if clear and driver._pit_exit_speed() > 0 and driver.merge_committed:
					released = true
					break
			check(released,track_id+": circulating traffic leaves usable gap at cruise "+str(cruise))
		driver.pit_profile = original
		# A committed pit car behind follows this car; it is not crossing traffic.
		rival.mode = rival.Mode.PIT_EXIT
		rival.merge_committed = true
		other.set_meta("pit_ghost",true)
		other.global_position = car.track.to_global(driver.route[-1])
		other.speed_mps = 0
		rival.index = driver.route_join_index
		driver.merge_committed = false
		check(not driver._merge_clear(),track_id+": committed queue leader at join must still block")
		var direction: Vector3 = (driver.route[driver.index+1]-driver.route[driver.index]).normalized()
		other.global_position = car.global_position-direction*20
		driver.merge_committed = false
		check(driver._merge_clear(),track_id+": trailing merge car cannot create circular wait")
		print("MERGE TRACK ",track_id," complete")
		main.free()
		await process_frame
	for failure in failures: push_error(failure)
	print("ALL TRACK PIT MERGES PASSED" if failures.is_empty() else "ALL TRACK PIT MERGES FAILED")
	quit(0 if failures.is_empty() else 1)
