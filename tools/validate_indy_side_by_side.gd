extends SceneTree
## Recorded Greg Ray / Salazar Turn 3 overlap from the 2026-10-14 practice run.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func observe(driver, rival) -> void:
	var craft = driver.racecraft
	craft.own = craft.coordinates(driver,driver.car)
	var other: Vector2 = craft.coordinates(driver,rival)
	craft.nearby.assign([{"car":rival,"gap":craft.gap(driver,other.x),"lateral":other.y}])
	driver.traffic_reason = "clear"

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":1234,"ai_telemetry":false,"incident_mode":"off"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.player.telemetry.stop()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var cars: Array = [main.get_node("AI_GregRay"),main.get_node("AI_Salazar")]
	var data := FileAccess.open("res://tools/fixtures/indy_turn3_side_by_side.csv",FileAccess.READ)
	data.get_csv_line()
	var guarded := 0
	var queried := 0
	while not data.eof_reached():
		var row := data.get_csv_line()
		if row.size() != 13:
			continue
		for i in range(2):
			var car = cars[i]
			var driver = car.get_node("Driver")
			var at := 1+i*6
			driver.mode = 2
			driver.index = int(row[at])
			car.global_position = car.track.to_global(Vector3(float(row[at+1]),.1,float(row[at+2])))
			car.speed_mps = float(row[at+3])/3.6
			driver.racecraft.lane = float(row[at+5])
			driver.racecraft.target_lane = float(row[at+5])
		for i in range(2):
			var driver = cars[i].get_node("Driver")
			observe(driver,cars[1-i])
			var request := float(row[1+i*6+4])/3.6
			driver.racecraft.traffic_speed(driver,request)
			queried += 1
			if driver.traffic_reason.begins_with("collision_guard_"):
				guarded += 1
				print("FALSE GUARD t=%s car=%s" % [row[0],cars[i].name])
	check(guarded == 0,"Recorded protected overlap must not trigger longitudinal braking (%d/%d queries)" % [guarded,queried])
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var driver = cars[0].get_node("Driver")
	# Same-lane leaders, including a stopped car, still require early braking.
	for speed in [0.0,60.0]:
		fixture.place(cars[0],2400,0,100)
		fixture.place(cars[1],2420,0,speed)
		observe(driver,cars[1])
		check(driver.racecraft.traffic_speed(driver,100) < 100 and driver.traffic_reason.begins_with("collision_guard_"),"Same-lane leader must retain collision guarding, speed="+str(speed))
	# Close overlap with too little body clearance must still brake, even if
	# the steering planner intends to open a larger gap.
	driver.racecraft.own.y = 0.0
	driver.racecraft.nearby.assign([{"car":cars[1],"gap":4.0,"lateral":2.4}])
	driver.traffic_reason = "clear"
	check(driver.racecraft.traffic_speed(driver,100) < 100 and driver.traffic_reason.begins_with("collision_guard_"),"Tight side clearance must retain collision guarding")
	# Beyond side-room protection, a path crossing from one side of a leader
	# to the other is unsafe even when both endpoint clearances are large.
	fixture.place(cars[0],100,1,100)
	fixture.place(cars[1],125,0,60)
	observe(driver,cars[1])
	driver.racecraft.lane = -1.0
	driver.racecraft.target_lane = -1.0
	check(driver.racecraft.traffic_speed(driver,100) < 100 and driver.traffic_reason.begins_with("collision_guard_"),"Converging lane change must retain collision guarding")
	# Drive the original pair forward from before the slowdown, rather than
	# only querying the guard at positions recorded after it had already fired.
	data.seek(0)
	data.get_csv_line()
	var start := data.get_csv_line()
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	for i in range(2):
		var car = cars[i]
		var pilot = car.get_node("Driver")
		var at := 1+i*6
		fixture.place(car,pilot.race_distances[int(start[at])],float(start[at+5]),float(start[at+3])/3.6)
		car.global_position = car.track.to_global(Vector3(float(start[at+1]),.04,float(start[at+2])))
		pilot.rivals.assign(cars)
		pilot.practice_cycle = false
		pilot.race_pit_cycle = false
		pilot.traffic_refresh = true
		pilot.racecraft.opponent = cars[1] if i == 0 else null
		pilot.racecraft.committed_s = 2.0
		pilot.racecraft.yield_remaining_s = 0.0
		pilot.racecraft.yielding_car = null
	var minimum_speed := INF
	var contacts := 0
	Engine.physics_ticks_per_second = 120
	for tick in range(960):
		await physics_frame
		for car in cars:
			# Advance the driver's simulation tick so staggered traffic and
			# steering updates run at their normal cadence for both cars.
			car.get_node("Driver")._physics_process(1.0/120.0)
			minimum_speed = minf(minimum_speed,car.speed_mps*3.6)
			if car.car_contact_this_step:
				contacts += 1
	print("INDY MOVING OVERLAP minimum_kph=%.2f contacts=%d" % [minimum_speed,contacts])
	check(minimum_speed > 320.0,"Moving overlap must preserve normal Indy corner pace")
	check(contacts == 0,"Moving overlap must leave room without car contact")
	fixture.free()
	main.free()
	for failure in failures:
		push_error(failure)
	print("INDY SIDE BY SIDE PASSED" if failures.is_empty() else "INDY SIDE BY SIDE FAILED")
	quit(0 if failures.is_empty() else 1)
