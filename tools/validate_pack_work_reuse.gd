extends SceneTree
## Compare cached work with the uncached formulas across track and car states.
const NativeAi = preload("res://game/ai/native_ai.gd")
const Direct = preload("res://tools/fixtures/uncached_pack_planner.gd")
var cases := 0
var max_speed_error := 0.0
var max_path_error := 0.0

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	assert("--no-telemetry" in OS.get_cmdline_user_args())
	for track_id in ["mile_oval","texas","michigan","indianapolis","surfers_paradise"]:
		root.set_meta("roster_selection",{"track_id":track_id,"file":"res://content/rosters/irl_2001/manifest.json","seed":1234,"session_mode":"race","ai_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		var car = main.ai_cars[0]
		var driver = car.get_node("Driver")
		var saved := {}
		for property in driver.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: saved[property.name] = driver.get(property.name)
		driver.set_script(Direct)
		for property in driver.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and saved.has(property.name): driver.set(property.name,saved[property.name])
		driver.mode = driver.Mode.RACING
		var craft = driver.racecraft
		for variant in range(6):
			car.player_state.fuel_gal = float(variant*7)
			car.player_state.tyre_condition = 1.0-float(variant)*.15
			car.speed_mps = 35.0+float(variant)*15.0
			driver.pace_scale = .94+float(variant)*.025
			driver.strength_speed_scale = .9+float(variant)*.04
			craft.lane = [-1.0,-.4,0.0,0.0,.4,1.0][variant]
			craft.target_lane = craft.lane
			craft.launch_weight = .7 if variant == 3 else 0.0
			craft.launch_lateral_m = 2.5
			craft.nearby.assign([{"car":main.ai_cars[1],"gap":6.0,"lateral":-4.0}])
			craft.own = Vector2(0,0)
			for at in range(0,driver.race.size(),17):
				driver.index = at
				car.global_position = car.track.to_global(driver.race[at].lerp(driver.race[(at+1)%driver.race.size()],.37))
				for tow in [0.0,.02,.067]:
					car.slipstream_speed_fraction = tow
					max_speed_error = maxf(max_speed_error,absf(driver._planned_speed()-driver.direct_speed()))
					cases += 1
				var bounds: Vector3 = craft._side_room_bounds(driver)
				var samples: PackedVector3Array = craft.planner_samples(driver,12)
				for i in range(samples.size()):
					var distance := float(i*5-25)
					var along: float = fposmod(driver.race_distances[at]+distance,driver.race_length_m)
					var low: Vector3 = driver._sample_path(craft.inner,driver.race_distances,along)
					var high: Vector3 = driver._sample_path(craft.outer,driver.race_distances,along)
					var direct: Vector3 = craft.ahead(driver,distance,bounds)
					max_path_error = maxf(max_path_error,direct.distance_to(craft._ahead_in_corridor(driver,distance,low,high,bounds)))
					max_path_error = maxf(max_path_error,direct.distance_to(samples[i]))
		main.free()
	print("PACK WORK REUSE cases=",cases," speed_error_mps=",max_speed_error," path_error_m=",max_path_error)
	print("AI KERNEL VERIFICATION ",JSON.stringify(NativeAi.report()))
	quit(0 if max_speed_error < 1e-10 and max_path_error < .00001 and NativeAi.failures == 0 else 1)
