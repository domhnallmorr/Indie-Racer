extends SceneTree
const NativeAi = preload("res://game/ai/native_ai.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":1234,"session_mode":"race"})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var car = main.ai_cars[0]
	var driver = car.get_node("Driver")
	driver.mode = driver.Mode.RACING
	car.speed_mps = 90.0
	var corner_cases := 0
	var straight_cases := 0
	var approach_cases := 0
	var max_loss_kph := 0.0
	for at in range(0,driver.race.size(),5):
		driver.index = at
		car.global_position = car.track.to_global(driver.race[at])
		car.slipstream_speed_fraction = 0.0
		car.dirty_air_strength = 0.0
		var without_tow: float = driver._planned_speed()
		car.slipstream_speed_fraction = .032
		check(driver._planned_speed() >= without_tow-.00001,"Tow alone must never add braking relative to the same clean-air profile")
		for tow in [0.0,.032]:
			car.slipstream_speed_fraction = tow
			car.dirty_air_strength = 0.0
			var clean: float = driver._planned_speed()
			car.dirty_air_strength = .5
			var half: float = driver._planned_speed()
			car.dirty_air_strength = 1.0
			var full: float = driver._planned_speed()
			check(full <= half+.00001 and half <= clean+.00001,"Increasing wake must not increase speed")
			check(full >= clean*.985-.00001,"Penalty must stay within 1.5 percent")
			max_loss_kph = maxf(max_loss_kph,(clean-full)*3.6)
			if driver.tow_straight_weights[at] < .01:
				corner_cases += 1
				check(full < clean*.99,"Core corner must receive moderate dirty-air penalty")
			if driver.tow_straight_weights[at] == 1.0:
				if absf(full-clean) < .00001: straight_cases += 1
				elif full < clean-.01: approach_cases += 1
			car.dirty_air_enabled = false
			check(absf(driver._planned_speed()-clean) < .00001,"Disabling dirty air restores baseline with tow retained")
			car.dirty_air_enabled = true
	check(corner_cases > 0 and straight_cases > 0 and approach_cases > 0,"Indy covers corners, unaffected straights and anticipatory braking")
	car.slipstream_enabled = false
	car.dirty_air_strength = 1.0
	car.update_slipstream(1.0/120)
	check(car.dirty_air_target == 0 and car.dirty_air_strength > .9 and car.dirty_air_strength < 1.0,"Wake releases smoothly on exclusion")
	for tick in range(240): car.update_slipstream(1.0/120)
	check(car.dirty_air_strength < .001,"Clean air removes penalty")
	car.reset_dynamics()
	check(car.dirty_air_strength == 0 and car.dirty_air_target == 0,"Reset clears dirty air")
	check(NativeAi.failures == 0,"Native planner matches independent reference")
	print("AI DIRTY AIR corners=",corner_cases," straights=",straight_cases," approaches=",approach_cases," maximum_loss_kph=",max_loss_kph," verification=",NativeAi.report())
	main.free()
	for failure in failures: push_error(failure)
	quit(0 if failures.is_empty() else 1)
