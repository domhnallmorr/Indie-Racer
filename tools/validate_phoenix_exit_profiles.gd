extends SceneTree
## Real planner regression: an alongside car must not activate every lane's cap.
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func run() -> void:
	root.set_meta("roster_selection",{"track_id":"phoenix","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var scenery = main.get_node("MileOval/InfieldAndFence")
	for name in ["InnerCatchFence","InnerFencePostsAndRails"]:
		var mesh: Mesh = scenery.get_node(name).mesh
		var rear_pit_vertices := 0
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in vertices:
			if p.x > -100 and p.x < 180 and p.z > 140 and p.z < 155: rear_pit_vertices += 1
		check(rear_pit_vertices == 0,"No fence mesh, posts or rails behind frontstretch pit stalls")
		check(vertices.size() > 0,"Interior fence remains outside pit lane")
	check(scenery.has_node("InteriorWalls"),"Concrete inner wall remains")
	var car = main.ai_cars[1]
	var driver = car.get_node("Driver")
	var other = main.ai_cars[0]
	var fixture = load("res://tools/validate_racecraft.gd").new()
	driver.mode = driver.Mode.RACING
	driver.rivals.clear()
	car.dirty_air_enabled = false
	car.slipstream_enabled = false
	var samples := []
	var maximum_legacy_loss := 0.0
	check(driver.profile_ready and driver.racecraft.enabled,"Racing profile and nonplanar physical corridor load")
	var corridor: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/ai/racing_corridor.json"))
	for axis in [0,1]:
		var invalid: Dictionary = corridor.duplicate(true)
		invalid.inside[10][axis] += 100.0 if axis == 0 else 2.0
		var probe = load("res://game/ai/racecraft.gd").new()
		probe.configure(invalid,driver.race)
		check(not probe.enabled,"Nonplanar corridor still rejects lateral or height corruption")
	check(driver.lane_speed_profiles.size() == 2,"Both passing lanes have independent speed profiles")
	for station in [430.0,450.0,480.0,500.0,550.0,600.0,640.0]:
		var index := roundi(station/1609.802216*driver.race.size())
		fixture.place(car,driver.race_distances[index],0,60)
		driver.racecraft.nearby.clear()
		var solo: float = driver._planned_speed()
		fixture.place(other,driver.race_distances[index],-1,60)
		var at: Vector2 = driver.racecraft.coordinates(driver,other)
		driver.racecraft.own = driver.racecraft.coordinates(driver,car)
		driver.racecraft.nearby.append({"car":other,"gap":0.0,"lateral":at.y,"speed":60.0})
		check(driver.racecraft._side_room_bounds(driver).z > 0,"Alongside room is active")
		var alongside: float = driver._planned_speed()
		check(absf(alongside-solo) < .01,"Alongside presence preserves RACE acceleration target")
		var lanes: Dictionary = driver.lane_speed_profiles
		driver.lane_speed_profiles = {}
		var legacy: float = driver._planned_speed()
		driver.lane_speed_profiles = lanes
		maximum_legacy_loss = maxf(maximum_legacy_loss,(alongside-legacy)*3.6)
		samples.append({"station_m":station,"solo_kph":solo*3.6,"alongside_kph":alongside*3.6,"legacy_all_lane_kph":legacy*3.6})
	for station in [430.0,450.0,480.0,500.0,550.0,600.0]:
		var index := roundi(station/1609.802216*driver.race.size())
		driver.racecraft.nearby.clear()
		fixture.place(car,driver.race_distances[index],0,60)
		var normal: float = driver._planned_speed()
		fixture.place(car,driver.race_distances[index],-1,60)
		check(driver._planned_speed() >= normal*.98,"Inside exit sweep retains normal acceleration target")
	var report := {"samples":samples,"maximum_removed_loss_kph":maximum_legacy_loss,"errors":failures}
	var file := FileAccess.open("res://builds/phoenix_exit_profiles.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report))
	fixture.free()
	main.free()
	quit(0 if failures.is_empty() else 1)
