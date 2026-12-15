extends SceneTree
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

# Independent exhaustive projection onto the horizontal corridor.
static func original(driver, vehicle: Node3D) -> Vector2:
	var p: Vector3 = driver.car.track.to_local(vehicle.global_position)
	var other_driver = vehicle.get_node_or_null("Driver")
	var hint: int = other_driver.index if other_driver != null and other_driver.mode == 2 else driver.index
	var best := INF
	var result := Vector2.ZERO
	var search_all: bool = other_driver == null or other_driver.mode != 2
	for step in range(driver.race.size() if search_all else 7):
		var i: int = step if search_all else posmod(hint+step-3,driver.race.size())
		var next: int = (i+1)%driver.race.size()
		var a := Vector2(driver.race[i].x,driver.race[i].z)
		var b := Vector2(driver.race[next].x,driver.race[next].z)
		var point := Vector2(p.x,p.z)
		var t := clampf((point-a).dot(b-a)/maxf(a.distance_squared_to(b),.001),0,1)
		var error := point.distance_squared_to(a.lerp(b,t))
		if error < best:
			best = error
			var low: Vector3 = driver.racecraft.inner[i].lerp(driver.racecraft.inner[next],t)
			var high: Vector3 = driver.racecraft.outer[i].lerp(driver.racecraft.outer[next],t)
			var outward := Vector2(high.x-low.x,high.z-low.z).normalized()
			var middle := (low+high)*.5
			result = Vector2(lerpf(driver.race_distances[i],driver.race_distances[i+1],t),(point-Vector2(middle.x,middle.z)).dot(outward))
	return result

func compare(driver, vehicle: Node3D) -> void:
	var expected := original(driver,vehicle)
	for repeat in range(2):
		var actual: Vector2 = driver.racecraft.coordinates(driver,vehicle)
		if actual.distance_to(expected) > .001:
			failures.append("Projection mismatch at %s: %s vs %s" % [vehicle.global_position,actual,expected])

func validate() -> void:
	var main = load("res://game/main/main.tscn").instantiate()
	main.roster_seed = 1234
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var driver = main.ai_cars[0].get_node("Driver")
	for vehicle in [main.player]+main.ai_cars:
		compare(driver,vehicle)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4421
	for i in range(1000):
		main.player.global_position = driver.car.track.to_global(Vector3(rng.randf_range(-450,450),rng.randf_range(-1,4),rng.randf_range(-200,200)))
		compare(driver,main.player)
	# Every vertex, segment boundary, and lap seam; also exercise racing hints.
	var other = main.ai_cars[1]
	var other_driver = other.get_node("Driver")
	# Observers share the configured corridor, but cars can move and change
	# their index/mode between two observers' queries in the same physics tick.
	driver.racecraft.projection_cache["shared_probe"] = true
	if not other_driver.racecraft.projection_cache.has("shared_probe"):
		failures.append("Session drivers did not share their projection cache")
	driver.racecraft.projection_cache.erase("shared_probe")
	for i in range(120):
		other_driver.index = (i*17)%driver.race.size()
		other_driver.mode = 2 if i%2 == 0 else 1
		other.global_position = driver.car.track.to_global(driver.race[other_driver.index]+Vector3(1,0,2))
		compare(driver,other)
		compare(other_driver,other)
		other.global_position += Vector3(.4,0,-.3)
		compare(other_driver,other)
		compare(driver,other)
	for i in range(driver.race.size()):
		main.player.global_position = driver.car.track.to_global(driver.race[i])
		compare(driver,main.player)
		other.global_position = main.player.global_position
		other_driver.mode = 2
		other_driver.index = i
		compare(driver,other)
		other_driver.mode = 1
		compare(driver,other)
	# Reconfiguration must invalidate old results and rebuild spatial bounds.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/mile_oval/ai/racing_corridor.json"))
	driver.racecraft.configure(data,driver.race)
	if not driver.racecraft.projection_cache.is_empty():
		failures.append("Reconfigure retained cached vehicle coordinates")
	other_driver.racecraft.projection_cache["shared_probe"] = true
	if driver.racecraft.projection_cache.has("shared_probe"):
		failures.append("Reconfigure did not detach from the old corridor cache")
	other_driver.racecraft.projection_cache.erase("shared_probe")
	compare(driver,other)
	check_corridors(driver,other,main.player)
	for failure in failures.slice(0,5):
		push_error(failure)
	print("PROJECTION PASSED: exhaustive equivalence, moving/player/pit/racing queries, vertices, seam, cache hits, reconfiguration" if failures.is_empty() else "PROJECTION FAILED: "+str(failures.size()))
	main.free()
	quit(0 if failures.is_empty() else 1)

func check_corridors(driver, other, player) -> void:
	var craft = driver.racecraft
	driver.mode = driver.Mode.RACING
	var count := 0
	for track in DirAccess.get_directories_at("res://content/tracks"):
		var folder := "res://content/tracks/"+track+"/ai/"
		if not FileAccess.file_exists(folder+"racing_corridor.json"): continue
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder+"racing_corridor.json"))
		driver.race.clear()
		for p in data.reference_points.slice(0,-1):
			driver.race.append(Vector3(p[0],p[1],p[2]))
		driver._cache_race_distances()
		craft.configure(data,driver.race)
		if not craft.enabled:
			failures.append(track+" invalid racing corridor")
			continue
		var maximum := 0.0
		for i in range(driver.race.size()):
			driver.index = i
			var low: Vector3 = craft.inner[i]
			var high: Vector3 = craft.outer[i]
			var across := Vector2(high.x-low.x,high.z-low.z)
			var middle := (low+high)*.5
			driver.car.global_position = driver.car.track.to_global(driver.race[i])
			var measured: Vector2 = craft.coordinates(driver,driver.car)
			for lane in [-1.0,0.0,1.0]:
				var point: Vector3 = craft.path_point(driver,0,lane)
				var metres := Vector2(point.x-middle.x,point.z-middle.z).dot(across.normalized())
				var planned: float = craft.lane_lateral(driver,lane,0)
				maximum = maxf(maximum,absf(planned-metres))
				if lane == 0.0: maximum = maxf(maximum,absf(measured.y-metres))
				var rebuilt: Vector3 = craft.track_lane_point(driver,0,planned)
				var clamped: Vector3 = craft.clamp_corridor_point(point,low,high,Vector3(-INF,INF,1))
				for result in [rebuilt,clamped]:
					maximum = maxf(maximum,absf(Vector2(result.x-point.x,result.z-point.z).dot(across.normalized())))
				count += 1
		if maximum > .002: failures.append("%s lateral error %.4f m" % [track,maximum])
		if track == "phoenix": check_wide_traffic(driver,other,player)
	print("CORRIDOR PROJECTIONS samples=",count)

func check_wide_traffic(driver, other, player) -> void:
	var craft = driver.racecraft
	# Observe from a narrower section so the rival's width is decisive.
	driver.index = 322
	driver.car.global_position = driver.car.track.to_global(driver.race[driver.index])
	craft.begin_green_launch(0,0)
	other.get_node("Driver").mode = driver.Mode.RACING
	other.get_node("Driver").index = 381
	for vehicle in [other,player]:
		driver.rivals.assign([vehicle])
		vehicle.set_meta("pit_ghost",false)
		for path in [craft.inside,craft.outside]:
			vehicle.global_position = driver.car.track.to_global(path[381])
			compare(driver,vehicle)
			craft.update(driver,1.0/15)
			if craft.nearby.size() != 1 or absf(craft.nearby[0].lateral) <= 11.0:
				failures.append("Phoenix must see "+str(vehicle.name)+" at the wide lane edge")
		vehicle.set_meta("pit_ghost",true)
		craft.update(driver,1.0/15)
		if not craft.nearby.is_empty(): failures.append("Pit ghosts must remain excluded")
		vehicle.set_meta("pit_ghost",false)
		vehicle.global_position = driver.car.track.to_global(craft.outer[381]+(craft.outer[381]-craft.inner[381])*.5)
		craft.update(driver,1.0/15)
		if not craft.nearby.is_empty(): failures.append("Distant off-track cars must remain excluded")
