extends SceneTree
## Run headless with --fixed-fps 60. Start an established overlap at 270 km/h.

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var failed := false
	for side in [-1.0,1.0]:
		root.set_meta("roster_selection",{"track_id":"phoenix","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		var car = main.ai_cars[1]
		var rival = main.ai_cars[0]
		var driver = car.get_node("Driver")
		var entry := roundi(680.0/1609.802216*driver.race.size())
		var exit_index := roundi(980.0/1609.802216*driver.race.size())
		var start: float = driver.race_distances[entry]
		if not driver.racecraft.enabled:
			push_error("Phoenix corridor failed to load")
			failed = true
			main.free()
			break
		for i in range(entry,exit_index):
			var path: PackedVector3Array = driver.racecraft.inside if side < 0 else driver.racecraft.outside
			var offset: Vector3 = path[i]-driver.race[i]
			if Vector2(offset.x,offset.z).length() < 3.4:
				push_error("Dogleg passing line pinches at sample %d" % i)
				failed = true
				break
		fixture.place(car,start,side,75)
		fixture.place(rival,start,0,75)
		driver.racecraft.opponent = rival
		driver.racecraft.attempts = 1
		var minimum := INF
		var contacts := 0
		var overlap_m := 0.0
		var previous := start
		for tick in range(600):
			await physics_frame
			var a: Vector2 = driver.racecraft.coordinates(driver,car)
			var b: Vector2 = driver.racecraft.coordinates(driver,rival)
			if absf(a.x-b.x) < 5:
				minimum = minf(minimum,absf(a.y-b.y))
				overlap_m += maxf(0,a.x-previous)
			previous = a.x
			for vehicle in [car,rival]:
				for i in range(vehicle.get_slide_collision_count()):
					if vehicle.get_slide_collision(i).get_collider() in [car,rival]:
						contacts += 1
			if driver.index >= exit_index: break
		print("side=",side," minimum_m=",minimum," contacts=",contacts," overlap_m=",overlap_m)
		if minimum < 2.4 or contacts > 0 or overlap_m < 100 or driver.index < exit_index:
			failed = true
		main.free()
	fixture.free()
	quit(1 if failed else 0)
