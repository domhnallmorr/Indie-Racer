extends SceneTree
## Track baseline reaches every driver's native planner without changing ratings.
const NativeAi = preload("res://game/ai/native_ai.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func validate() -> void:
	for track_id in ["indianapolis","mile_oval"]:
		root.set_meta("roster_selection",{"track_id":track_id,"file":"res://content/rosters/irl_2001/manifest.json","seed":1234,"ai_strength":100,"ai_telemetry":false,"incident_mode":"off"})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		main.player.telemetry.stop()
		main.process_mode = Node.PROCESS_MODE_DISABLED
		var expected_scale := 1.0
		for car in main.ai_cars:
			var driver = car.get_node("Driver")
			check(driver.profile_ready,driver.profile_error)
			check(is_equal_approx(driver.baseline_speed_scale,expected_scale),track_id+": loaded baseline")
			# Isolate the track scale from session form and individual tyre curves.
			driver.performance.enabled = false
			for strength in [90,100,120]:
				driver.configure_strength(strength)
				for fuel in [0.0,35.0]:
					car.player_state.fuel_gal = fuel
					car.player_state.tyre_condition = .5
					var unscaled_target: float = (driver.base_lap_target_s+fuel*.0218+car.player_state.tyre_pace_penalty_s())/(1.0+(strength-100)*.0025)
					check(is_equal_approx(driver.target_lap_s(),unscaled_target/expected_scale),track_id+": fuel/tyre/strength target")
					for at in range(0,driver.race.size(),100):
						var speed: float = driver.reference_speeds[at]
						var baseline: float = driver._scaled_reference_speed(speed)
						driver.baseline_speed_scale = 1.03
						var boosted: float = driver._scaled_reference_speed(speed)
						driver.baseline_speed_scale = expected_scale
						check(is_equal_approx(boosted,baseline*1.03),track_id+": full profile scales equally")
			# Exercise the production native planner and its independent reference.
			driver.mode = driver.Mode.RACING
			for at in range(0,driver.race.size(),100):
				driver.index = at
				car.global_position = car.track.to_global(driver.race[at])
				check(driver._planned_speed() > 0,track_id+": native planned speed")
		main.free()
	check(NativeAi.failures == 0,"Native planner matches independent reference")
	for failure in failures:
		push_error(failure)
	print("INDY PACE ",JSON.stringify(NativeAi.report()))
	print("INDY PACE PASSED" if failures.is_empty() else "INDY PACE FAILED")
	quit(0 if failures.is_empty() else 1)
