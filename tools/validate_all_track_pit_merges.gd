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
		if track_id == "atlanta":
			var backstretch_start: int = driver.route_join_index
			var backstretch_end: int = backstretch_start
			var regions: PackedStringArray = driver.racecraft.corner_regions
			while backstretch_start > 0 and regions[backstretch_start-1].is_empty():
				backstretch_start -= 1
			while backstretch_end < regions.size()-1 and regions[backstretch_end].is_empty():
				backstretch_end += 1
			var crossing := Vector2.ZERO
			for i in range(driver.index,driver.route.size()):
				car.global_position = car.track.to_global(driver.route[i])
				crossing = driver.racecraft.coordinates(driver,car)
				# The corridor edge is inset 1.7 m from the pavement edge.
				if crossing.y >= -9.7: break
			car.global_position = car.track.to_global(driver.route[driver.index])
			var fraction := inverse_lerp(driver.race_distances[backstretch_start],driver.race_distances[backstretch_end],crossing.x)
			check(fraction >= .4 and fraction <= .6,"Atlanta: cross the apron edge near mid-backstretch")
			other.global_position = car.track.to_global(driver.racecraft.outside[rival.index])
			rival.racecraft.lane = 1.0
			rival.racecraft.target_lane = 1.0
			check(driver._merge_clear(),"Atlanta: outside groove does not close the inside merge")
			rival.racecraft.target_lane = -1.0
			check(not driver._merge_clear(),"Atlanta: a rival moving toward the inside still blocks")
			rival.racecraft.lane = 0.0
			rival.racecraft.target_lane = 0.0
			rival.mode = rival.Mode.PIT_EXIT
			other.set_meta("pit_ghost",true)
			var queue_direction: Vector3 = (driver.route[driver.index+1]-driver.route[driver.index]).normalized()
			other.global_position = car.global_position+queue_direction*9.0
			check(not driver._merge_clear(),"Atlanta: follower waits for a yielding car ahead")
			rival.mode = rival.Mode.RACING
			other.set_meta("pit_ghost",false)
			var held_index: int = driver.index
			var held_position: Vector3 = car.global_position
			var stopped_at: float = driver.merge_gate_m-5.0
			while driver.route_distances[driver.index] > stopped_at:
				driver.index -= 1
			car.global_position = car.track.to_global(driver._sample_path(driver.route,driver.route_distances,stopped_at))
			other.speed_mps = 90.0
			for back in [850.0,400.0]:
				var arc: float = fposmod(driver.race_distances[driver.route_join_index]-back,driver.race_length_m)
				var local: Vector3 = driver._sample_path(driver.racecraft.inside,driver.race_distances,arc)
				other.global_position = car.track.to_global(local)
				rival.index = driver.route_join_index
				for i in range(driver.race.size()):
					if local.distance_squared_to(driver.racecraft.inside[i]) < local.distance_squared_to(driver.racecraft.inside[rival.index]):
						rival.index = i
				check(driver._merge_clear() == (back == 850.0),"Atlanta: rear gap from rest at %.0f m" % back)
			driver.index = held_index
			car.global_position = held_position
			other.speed_mps = 0.0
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
		if track_id == "atlanta":
			car.speed_mps = 60.0
			var gate: float = driver.merge_gate_m
			var join_index: int = driver.route_join_index
			var route_length: float = driver.route_distances[-1]
			other.global_position = car.track.to_global(driver.route[-1])
			rival.index = join_index
			for attempt in range(4):
				check(driver._pit_exit_speed() < car.speed_mps and not driver.merge_committed,"Atlanta: yield to an occupied inside groove")
				check(driver.merge_gate_m == gate and driver.route_join_index == join_index and driver.route_distances[-1] == route_length,"Atlanta: repeated traffic leaves the crossing at the same spot")
			driver.rivals.clear()
			check(driver._pit_exit_speed() > car.speed_mps and driver.merge_committed,"Atlanta: accelerate through the first clear gap")
		print("MERGE TRACK ",track_id," complete")
		main.free()
		await process_frame
	for failure in failures: push_error(failure)
	print("ALL TRACK PIT MERGES PASSED" if failures.is_empty() else "ALL TRACK PIT MERGES FAILED")
	quit(0 if failures.is_empty() else 1)
