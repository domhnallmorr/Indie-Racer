extends SceneTree
## Sample independent passing decisions against a slower player at each station.
## The reported metres describe possible starts, not predicted completed passes.
## Add --duels to drive through the passing windows, including delayed approaches.
const EXIT_INDICES := {"richmond":565,"kansas":515}
const EXIT_OFFSETS := [0,15,28,36,46,55]
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	Engine.physics_ticks_per_second = 120
	var selected := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--track="): selected = arg.trim_prefix("--track=")
	var count := 0
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	for track in DirAccess.get_directories_at("res://content/tracks"):
		if not selected.is_empty() and track != selected: continue
		if not FileAccess.file_exists("res://content/tracks/"+track+"/ai/race.lp.json"): continue
		root.set_meta("roster_selection",{"track_id":track,"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		main.batch_static_visuals = false
		root.add_child(main)
		main.process_mode = Node.PROCESS_MODE_DISABLED
		var driver = main.ai_cars[1].get_node("Driver")
		if not driver.profile_ready or not driver.racecraft.enabled or not driver.racecraft.authored_corners:
			failures.append(track+" has no valid AI paths or corner regions")
		else:
			survey(track,driver,main.player,resetter)
			if "--duels" in OS.get_cmdline_user_args() and EXIT_INDICES.has(track):
				await duels(track,driver,main.player,resetter,EXIT_INDICES[track],EXIT_OFFSETS)
				if track == "kansas":
					# Also exercise the frontstretch across the timing line.
					await duels(track,driver,main.player,resetter,1097,[0,6,12,18,24,30])
					# Less than one full lane change remains before Turns 1 and 3.
					for approach in [135,675]:
						await duels(track,driver,main.player,resetter,approach,[0,20],true)
		main.free()
		count += 1
	resetter.free()
	if count == 0: failures.append("No tracks selected")
	for message in failures: push_error(message)
	print("PASSING WINDOWS tracks=",count," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)

func survey(track: String, driver, player, resetter) -> void:
	var craft = driver.racecraft
	var follower = driver.car
	driver.mode = driver.Mode.RACING
	driver.car_ghost = false
	driver.rivals.assign([player])
	for car in [follower,player]:
		car.player_state.request_departure()
		car.player_state.is_in_pit_lane = false
		car.player_state.is_in_pit_speed_zone = false
		car.set_meta("pit_ghost",false)
	var inside := 0.0
	var outside := 0.0
	var in_corner := 0
	var min_inside := INF
	var min_outside := INF
	for i in range(driver.race.size()):
		var separation: Vector3 = craft.inside[i]-driver.race[i]
		min_inside = minf(min_inside,Vector2(separation.x,separation.z).length())
		separation = craft.outside[i]-driver.race[i]
		min_outside = minf(min_outside,Vector2(separation.x,separation.z).length())
		resetter.reset(follower)
		driver.profile_planner.control_elapsed = 1.0
		driver.profile_planner.last_decision = {}
		craft.lane = 0.0
		craft.target_lane = 0.0
		driver.index = i
		follower.global_position = follower.track.to_global(driver.race[i])
		follower.speed_mps = driver.reference_speeds[i]
		driver.requested_speed = follower.speed_mps
		driver.desired_speed_kph = follower.speed_mps*3.6
		player.global_position = follower.track.to_global(driver._ahead(20.0))
		player.speed_mps = follower.speed_mps-7.0
		craft.update(driver,1.0/15.0)
		if craft.opponent != player or is_zero_approx(craft.lane): continue
		if not craft.corner_regions[i].is_empty(): in_corner += 1
		var segment: float = driver.race_distances[i+1]-driver.race_distances[i]
		if craft.lane < 0: inside += segment
		else: outside += segment
	print("WINDOW %s lap=%.1f inside=%.1f outside=%.1f total=%.1f m (%.1f%%) corner_starts=%d" % [track,driver.race_length_m,inside,outside,inside+outside,100.0*(inside+outside)/driver.race_length_m,in_corner])
	if in_corner > 0: failures.append(track+" started an attack in a protected bend")
	if inside+outside <= 0.0: failures.append(track+" has no usable passing window at reference pace")
	if track == "kansas":
		if minf(min_inside,min_outside) < craft.minimum_passing_separation_m:
			failures.append("Kansas needs continuous separation on both passing lines")
		if inside <= 0 or outside <= 0:
			failures.append("Kansas needs passing opportunities on both sides")

func duels(track: String, driver, player, resetter, first: int, offsets: Array, expect_wait := false) -> void:
	for body in root.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var follower = driver.car
	var craft = driver.racecraft
	driver.practice_cycle = false
	driver.race_pit_cycle = false
	driver.performance.enabled = false
	var completed := 0
	var cases := 0
	var contacts := 0
	var outside_cases := 0
	for offset in offsets:
		var index: int = (first+offset)%driver.race.size()
		var start: float = driver.race_distances[index]
		var speed: float = driver.reference_speeds[index]
		for approach in [Vector2(20,7),Vector2(20,12),Vector2(26,18)]:
			cases += 1
			for car in [follower,player]:
				car.reset_dynamics()
				car.player_state.request_departure()
				car.player_state.is_in_pit_lane = false
				car.player_state.is_in_pit_speed_zone = false
				car.set_meta("pit_ghost",false)
				car.player_state.fuel_gal = 18.0
				car.player_state.tyre_condition = 1.0
				car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
			resetter.reset(follower)
			driver.profile_planner.control_elapsed = 1.0
			driver.profile_planner.last_decision = {}
			driver.car_ghost = false
			fixture.place(follower,start,0,speed)
			driver.requested_speed = speed
			driver.desired_speed_kph = speed*3.6
			player.speed_mps = speed-approach.y
			var passes: int = craft.passes
			var attempts: int = craft.attempts
			var entered_corner := false
			var premature_attempt := false
			var used_outside := false
			for tick in range(960):
				await physics_frame
				var distance := fposmod(start+approach.x+player.speed_mps*tick/120.0,driver.race_length_m)
				var point: Vector3 = driver._sample_path(driver.race,driver.race_distances,distance)
				var ahead: Vector3 = driver._sample_path(driver.race,driver.race_distances,fposmod(distance+2,driver.race_length_m))
				player.global_position = follower.track.to_global(point+Vector3.UP*.1)
				player.look_at(follower.track.to_global(ahead+Vector3.UP*.1))
				player.velocity = -player.global_basis.z*player.speed_mps
				driver._physics_process(1.0/120.0)
				# At Kansas the eight-second run can reach the next straight.
				# Require the driver to wait through the protected bend.
				if expect_wait:
					var in_bend: bool = not craft.corner_regions[driver.index].is_empty()
					entered_corner = entered_corner or in_bend
					if craft.attempts > attempts and (not entered_corner or in_bend):
						premature_attempt = true
				if craft.target_lane > 0.0: used_outside = true
				if follower.car_contact_this_step or not follower.wall_impact_this_step.is_empty(): contacts += 1
			# A frontstretch pass can cross the timing line.
			var lead: float = craft.coordinates(driver,follower).x-craft.coordinates(driver,player).x
			lead = fposmod(lead+driver.race_length_m*.5,driver.race_length_m)-driver.race_length_m*.5
			var passed: bool = craft.passes > passes and lead > 0.0
			if passed: completed += 1
			if used_outside: outside_cases += 1
			if offset == 28 and approach.x == 26 and not passed:
				failures.append(track+" missed the clear inside pass after corner exit")
			if premature_attempt or (track == "richmond" and offset == 55 and craft.attempts > attempts):
				failures.append(track+" started a pass too late at station "+str(index))
	fixture.free()
	print("DUELS ",track," first=",first," cases=",cases," completed=",completed," outside_cases=",outside_cases," contact_steps=",contacts)
	if not expect_wait and completed == 0: failures.append(track+" did not complete a pass")
	if contacts > 0: failures.append(track+" had contact in a passing test")
