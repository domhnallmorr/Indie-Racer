extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func run() -> void:
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8
	root.set_meta("roster_selection",{"track_id":"homestead","file":"res://content/rosters/icr2_test/manifest.json","session_mode":"practice","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for body in main.find_children("*","CollisionObject3D",true,false): body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.ai_cars[0]
	var d = car.get_node("Driver")
	var craft = d.racecraft
	var fixture = load("res://tools/validate_racecraft.gd").new()
	# Source apex near 690 m: no inside passing lane fits alongside RACE.
	fixture.place(car,d.race_distances[345],0,87)
	craft.launch_weight = 0
	craft.green_launch_lane_hold_remaining_s = 0
	d.rivals.assign([car])
	craft.nearby.clear()
	check(not craft.passing_path_has_room(d,-1),"Inside apex pass must be unavailable")
	check(not craft.lane_clear(d,-1),"Legacy and active choices must reject inside apex pass")
	# An outside attack early in the complex has room to finish. A late
	# attack can correctly be vetoed where the lines converge at corner exit.
	fixture.place(car,d.race_distances[275],0,87)
	check(craft.passing_path_has_room(d,1),"Outside passing path remains available with sufficient runway")
	check(craft.lane_clear(d,0),"Normal groove remains available")
	# Drive a complete solo lap and measure actual apex position in the road.
	fixture.place(car,0,0,87)
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	d.practice_cycle = false
	d.laps = 0
	d.set_profile_planner_mode("active")
	craft.lane = 0
	craft.target_lane = 0
	craft.opponent = null
	craft.projection_cache.clear()
	car.process_mode = Node.PROCESS_MODE_ALWAYS
	var road: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/geometry.json")).strips[0].rows
	var samples := 0
	var peak_inward := -INF
	var peak_error := 0.0
	var contacts := 0
	var unsupported := 0
	var minimum_apex_speed := INF
	var trace := FileAccess.open("res://builds/homestead_low_apex_driven.csv",FileAccess.WRITE) if "--capture-trace" in OS.get_cmdline_user_args() else null
	if trace != null: trace.store_line("time_s,x_m,y_m,z_m,speed_kph,lane,index")
	for tick in range(2100):
		await physics_frame
		if trace != null: trace.store_csv_line([tick/60.0,car.global_position.x,car.global_position.y,car.global_position.z,car.speed_mps*3.6,craft.lane,d.index])
		peak_error = maxf(peak_error,d.current_line_error)
		if tick > 6 and not car.has_road_support(): unsupported += 1
		for j in range(car.get_slide_collision_count()):
			var hit = car.get_slide_collision(j)
			if hit.get_collider() is CharacterBody3D or hit.get_normal().y < .65: contacts += 1
		# Find the actual road cross-section independently of the target path.
		if d.index >= 275 and d.index <= 375:
			minimum_apex_speed = minf(minimum_apex_speed,car.speed_mps)
			var local: Vector3 = car.track.to_local(car.global_position)
			var nearest := 0
			for i in range(road.size()):
				var p := Vector3(road[i][0][0],road[i][0][1],road[i][0][2])
				var q := Vector3(road[nearest][0][0],road[nearest][0][1],road[nearest][0][2])
				if Vector2(local.x-p.x,local.z-p.z).length_squared() < Vector2(local.x-q.x,local.z-q.z).length_squared(): nearest = i
			var a := Vector2(road[nearest][0][0],road[nearest][0][2])
			var b := Vector2(road[nearest][-1][0],road[nearest][-1][2])
			var lateral := -13.1064+(Vector2(local.x,local.z)-a).dot((b-a).normalized())
			peak_inward = maxf(peak_inward,lateral)
			samples += 1
	check(samples > 30 and peak_inward > 7.5,"Actual driven apex must reach the low groove, not the previous 2.85 m clamp")
	check(d.laps >= 1 and minimum_apex_speed > 70,"Solo low groove must retain racing pace and complete the lap")
	check(peak_error < 3 and contacts == 0 and unsupported == 0,"Full lap must track the road without contacts or lost support")
	if trace != null: trace.close()
	print("LOW APEX samples=",samples," actual_inward_m=",peak_inward," error=",peak_error," contacts=",contacts," unsupported=",unsupported)
	# Existing overlap must keep physical room without treating the legal
	# low groove as an off-road excursion and braking the field to a crawl.
	car.process_mode = Node.PROCESS_MODE_DISABLED
	var other = main.ai_cars[1]
	var rival = other.get_node("Driver")
	for spec in [[car,d,0.0],[other,rival,-1.0]]:
		var body = spec[0]
		var pilot = spec[1]
		body.reset_dynamics()
		fixture.place(body,pilot.race_distances[200],spec[2],85)
		body.player_state.pit_stall_state = body.player_state.StallState.NONE
		pilot.practice_cycle = false
		pilot.rivals.assign([car,other])
		pilot.racecraft.launch_weight = 0
		pilot.racecraft.green_launch_lane_hold_remaining_s = 0
		pilot.racecraft.corner_lane = spec[2]
		pilot.racecraft.opponent = other if body == car else car
		pilot.racecraft.projection_cache.clear()
		body.process_mode = Node.PROCESS_MODE_ALWAYS
	var pair_contacts := 0
	var pair_min_speed := INF
	for tick in range(600):
		await physics_frame
		for body in [car,other]:
			var pilot = body.get_node("Driver")
			if pilot.index >= 275 and pilot.index <= 375: pair_min_speed = minf(pair_min_speed,body.speed_mps)
			for j in range(body.get_slide_collision_count()):
				if body.get_slide_collision(j).get_collider() is CharacterBody3D: pair_contacts += 1
	check(pair_contacts == 0 and pair_min_speed > 60,"Overlapping cars retain clearance and racing pace through low apex")
	print("LOW APEX PAIR contacts=",pair_contacts," min_speed_mps=",pair_min_speed)
	main.free()
	fixture.free()
	for failure in failures: push_error(failure)
	print("HOMESTEAD LOW APEX PASSED" if failures.is_empty() else "HOMESTEAD LOW APEX FAILED")
	quit(0 if failures.is_empty() else 1)
