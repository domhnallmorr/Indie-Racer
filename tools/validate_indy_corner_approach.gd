extends SceneTree
## Recorded Unser/Giaffone T3 decision and sufficient-room control cases.
var failures: Array[String] = []
const DT := 1.0/60.0

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func restore_recording(cars: Array, recording: Dictionary, fixture, resetter) -> void:
	var sample: Dictionary = recording.samples[1]
	for car in cars:
		resetter.reset(car)
		var pilot = car.get_node("Driver")
		pilot.racecraft.queue_car = null
		pilot.racecraft.queue_seconds = 0.0
		pilot.racecraft.yield_remaining_s = 0.0
		pilot.racecraft.yielding_car = null
		pilot.rivals.assign(cars)
		var row: Dictionary = sample.Unser if car == cars[0] else sample.Giaffone
		fixture.place(car,pilot.race_distances[int(row.index)],float(row.lane),float(row.speed_kph)/3.6)
		car.global_position = car.track.to_global(Vector3(row.position[0],row.position[1],row.position[2]))
		pilot.racecraft.target_lane = float(row.target_lane)
		pilot.desired_speed_kph = float(row.profile_kph)
	# The first changed telemetry sample follows the decision. Restore only
	# Unser's preceding lane selection, retaining the recorded physical traffic.
	var craft = cars[0].get_node("Driver").racecraft
	craft.lane = float(recording.samples[0].Unser.lane)
	craft.target_lane = craft.lane
	craft.draft_leader = cars[1]

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":1730605459,"ai_strength":110,"ai_telemetry":false,"incident_mode":"off"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.player.telemetry.stop()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var unser = main.get_node("AI_Unser")
	var giaffone = main.get_node("AI_Giaffone")
	var driver = unser.get_node("Driver")
	var craft = driver.racecraft
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_corner_commitment.gd").new()
	var recording: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/indy_unser_turn3.json"))
	var sample: Dictionary = recording.samples[1]
	for car in [unser,giaffone]:
		car.player_state.request_departure()
		car.player_state.is_in_pit_lane = false
		car.player_state.is_in_pit_speed_zone = false
	restore_recording([unser,giaffone],recording,fixture,resetter)
	var attempts_before: int = craft.attempts
	craft.update(driver,DT)
	print("UNSER RECORDED DECISION ",JSON.stringify({"time_s":sample.time_s,"index":driver.index,"lane":craft.lane,"target_lane":craft.target_lane,"state":craft.state,"new_attempts":craft.attempts-attempts_before}))
	check(craft.target_lane == -1 and craft.lane == -1 and craft.opponent == null and craft.attempts == attempts_before,"Recorded Unser approach must retain the inside groove without registering a late attack")
	# The same opportunity well before corner approach still permits an attack.
	# Inside the groove-cost preview, an outside pass now also has to overcome
	# its corner time loss. Giaffone is moving, so drafting is unavailable.
	resetter.reset(unser)
	var early: float = driver.race_distances[800]
	fixture.place(unser,early,-1,float(sample.Unser.speed_kph)/3.6)
	fixture.place(giaffone,early+21.16,-.92,float(sample.Giaffone.speed_kph)/3.6)
	giaffone.get_node("Driver").racecraft.target_lane = 0
	craft.update(driver,DT)
	check(craft.target_lane == 1 and craft.opponent == giaffone,"An early Unser pull-out with room to finish must remain available")
	# At about 130 m to entry, a one-groove tow merge fits, while crossing
	# both grooves does not. This catches a fixed blanket exclusion zone.
	resetter.reset(unser)
	var middle: float = driver.race_distances[1080]
	fixture.place(unser,middle,-1,105)
	fixture.place(giaffone,middle+30,0,105)
	driver.desired_speed_kph = 105*3.6
	craft.own = craft.coordinates(driver,unser)
	check(not craft._lane_change_fits_before_corner(driver,1),"A full-width change must be rejected with only 130 m available")
	craft.update(driver,DT)
	check(craft.target_lane == 0 and craft.state == "drafting","A shorter tow merge with sufficient room must remain available")
	# A late tow merge must not set a draft leader or cancel an existing attack.
	resetter.reset(unser)
	var late: float = driver.race_distances[1105]
	fixture.place(unser,late,-1,105)
	fixture.place(giaffone,late+30,0,105)
	craft.update(driver,DT)
	check(craft.target_lane == -1 and craft.draft_leader == null,"Too-late drafting must hold the established lane")
	# Finishing an attack does not exempt a new return to RACE from the check.
	fixture.place(giaffone,late-40,0,105)
	craft.opponent = giaffone
	craft.committed_s = 3
	craft.update(driver,DT)
	check(craft.opponent == null and craft.target_lane == -1,"A completed pass must defer a late return to RACE")
	# Queue replanning must not bypass entry protection after its timeout.
	resetter.reset(unser)
	fixture.place(unser,late,-1,105)
	fixture.place(giaffone,late+12,-1,100)
	craft.opponent = giaffone
	craft.committed_s = 10
	driver.desired_speed_kph = 110*3.6
	attempts_before = craft.attempts
	for tick in range(130):
		craft.update(driver,DT)
	check(craft.target_lane == -1 and craft.attempts == attempts_before,"A queued pass must not replan across the track just before entry")
	check(craft.traffic_speed(driver,110) < 110,"Entry protection must retain braking for a slower same-lane car")
	# A previously accepted blend continues even when too late to start anew.
	resetter.reset(unser)
	fixture.place(unser,late,-.5,105)
	fixture.place(giaffone,late+40,-1,105)
	craft.target_lane = 1
	craft.opponent = giaffone
	craft.update(driver,DT)
	check(craft.target_lane == 1 and craft.lane > -.5,"Do not cancel a lane change already underway")
	# Use the continuous projected position at the acceptance boundary, and
	# reserve settling distance instead of accepting a blend up to turn-in.
	resetter.reset(unser)
	fixture.place(unser,middle,-1,105)
	var entry_s: float = driver.race_distances[1145]
	var return_distance: float = craft._blend_distance(0.0)
	craft.own.x = entry_s-return_distance-5.0
	check(not craft._lane_change_fits_before_corner(driver,0),"A return blend with just 5 m remaining must be rejected")
	craft.own.x = entry_s-return_distance-25.0
	check(craft._lane_change_fits_before_corner(driver,0),"A return blend plus settling distance must be allowed")
	# The next corner after the finish line must remain visible to the guard.
	fixture.place(unser,driver.race_distances[2000],-1,105)
	craft.own = craft.coordinates(driver,unser)
	check(craft.next_corner_indices[driver.index] == 139 and craft._lane_change_fits_before_corner(driver,1),"Use forward distance across the lap seam")
	if "--live" in OS.get_cmdline_user_args():
		restore_recording([unser,giaffone],recording,fixture,resetter)
		for body in main.find_children("*","CollisionObject3D",true,false):
			body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		for car in [unser,giaffone]:
			var pilot = car.get_node("Driver")
			pilot.practice_cycle = false
			pilot.race_pit_cycle = false
			pilot.traffic_cache_valid = false
			pilot.driving_plan_mode = -1
		var corner_ticks := 0
		var lane_changes := 0
		var contacts := 0
		var edges := 0
		var exited := false
		var minimum_speed := INF
		Engine.physics_ticks_per_second = 120
		for tick in range(960):
			await physics_frame
			for car in [giaffone,unser]:
				var pilot = car.get_node("Driver")
				pilot._physics_process(1.0/120.0)
				if car.car_contact_this_step:
					contacts += 1
				if absf(pilot.racecraft.coordinates(pilot,car).y) > 9:
					edges += 1
			minimum_speed = minf(minimum_speed,unser.speed_mps*3.6)
			if craft.corner_id == "turn_3":
				corner_ticks += 1
			elif corner_ticks > 0:
				exited = true
				break
			if craft.target_lane != -1:
				lane_changes += 1
		print("UNSER MOVING T3 ",JSON.stringify({"corner_ticks":corner_ticks,"late_lane_changes":lane_changes,"contacts":contacts,"edge_ticks":edges,"exited":exited,"minimum_speed_kph":minimum_speed}))
		check(corner_ticks > 120 and exited and lane_changes == 0,"Moving Unser must hold his inside groove through T3 and reach the exit")
		check(contacts == 0 and edges == 0 and minimum_speed > 320,"Moving T3 must retain normal pace without contacts or road departures")
	fixture.free()
	resetter.free()
	main.free()
	for failure in failures:
		push_error(failure)
	print("INDY CORNER APPROACH PASSED" if failures.is_empty() else "INDY CORNER APPROACH FAILED")
	quit(0 if failures.is_empty() else 1)
