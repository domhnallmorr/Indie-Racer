extends SceneTree
## Exercise real native speed queries, including in a release template where
## GDScript assertions are stripped. No scene, graphics or simulation required.
const Driver = preload("res://game/ai/icr2_driver.gd")

func _initialize() -> void:
	quit(validate())

static func validate() -> int:
	var lanes := 0
	var samples := 0
	var failures := 0
	for track in DirAccess.get_directories_at("res://content/tracks"):
		var path := "res://content/tracks/"+track+"/ai/race.lp.json"
		if not FileAccess.file_exists(path): continue
		var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not profile.has("lane_speed_mps"): continue
		var driver := Driver.new()
		driver.reference_speeds = PackedFloat64Array(profile.speed_mps)
		driver.tactical_speeds = PackedFloat64Array(profile.get("tactical_speed_mps",[]))
		driver.driver_speed_weighting = profile.get("driver_speed_weighting","legacy")
		for at in range(driver.reference_speeds.size()):
			var point: Array = profile.reference_points[at]
			driver.race.append(Vector3(point[0],point[1],point[2]))
			driver.reference_min_speed = minf(driver.reference_min_speed,driver.reference_speeds[at])
			driver.reference_peak_speed = maxf(driver.reference_peak_speed,driver.reference_speeds[at])
		for side in ["inside","outside"]:
			driver.lane_speed_samples[side] = PackedFloat64Array(profile.lane_speed_mps[side])
		driver._cache_tow_profile()
		for side in ["inside","outside"]:
			var planner = driver.lane_speed_profiles.get(side)
			if planner == null:
				push_error(track+" missing "+side+" speed profile")
				failures += 1
				continue
			lanes += 1
			for at in range(driver.race.size()):
				var length := driver.race[at].distance_to(driver.race[(at+1)%driver.race.size()])
				var cap: float = driver.lane_speed_samples[side][at]
				var speed: float = planner.planned_speed(at,0.0,length,1.0,1.0,1.0,1.0,true,true,0.0,0.0,cap,18.0,5.0)
				samples += 1
				if not is_finite(speed) or speed <= 0.0 or speed > cap+.00001:
					push_error("%s %s at %d returned %f m/s for cap %f" % [track,side,at,speed,cap])
					failures += 1
					break
		driver.free()
	print("NATIVE LANE PROFILES debug=",OS.is_debug_build()," lanes=",lanes," samples=",samples," failures=",failures)
	return 0 if lanes > 0 and failures == 0 else 1
