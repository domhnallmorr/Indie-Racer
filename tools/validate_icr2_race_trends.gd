extends SceneTree
const PaceVariation = preload("res://game/ai/icr2_performance.gd")
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok and not message in failures:
		failures.append(message)

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var counts := [0,0,0,0,0,0]
	for seed_value in range(10000):
		var model = PaceVariation.new()
		var repeat = PaceVariation.new()
		model.configure(seed_value,"test_driver",85.0)
		repeat.configure(seed_value,"test_driver",85.0)
		counts[model.race_shape] += 1
		check(model.race_shape == repeat.race_shape and model.trend_strength == repeat.trend_strength and model.trend_start == repeat.trend_start and model.trend_end == repeat.trend_end,"Same seed reproduces race shape, strength and timing")
		check(model.trend_offset(-1.0) == 0.0,"No trend outside a race")
		var start: float = model.trend_offset(0.0)
		var end: float = model.trend_offset(1.0)
		match model.race_shape:
			PaceVariation.RaceShape.STEADY:
				check(start == 0.0 and end == 0.0 and model.trend_offset(0.5) == 0.0,"Steady has no race-long adjustment")
			PaceVariation.RaceShape.FADE:
				check(start == 0.0 and end > 0.0,"Faders lose pace")
			PaceVariation.RaceShape.IMPROVE:
				check(start == 0.0 and end < 0.0,"Improvers gain pace")
			PaceVariation.RaceShape.LATE_CHARGER:
				check(start == 0.0 and model.trend_offset(0.59) == 0.0 and end <= -0.003,"Late chargers improve only late in the race")
			PaceVariation.RaceShape.EARLY_PEAK:
				check(start < 0.0 and end == 0.0,"Early peaks settle back to baseline")
			PaceVariation.RaceShape.MID_RACE_PEAK:
				check(start == 0.0 and end == 0.0 and model.trend_offset(model.trend_peak) < 0.0,"Mid-race peaks recover baseline at either end")
		var previous := start
		for step in range(1,101):
			var fraction := step/100.0
			var offset: float = model.trend_offset(fraction)
			check(absf(offset) <= 0.005001,"Race trend is bounded to half a percent")
			check(absf(offset-previous) < 0.0005,"Race curves are continuous and smooth")
			check(model.offset(true,fraction) == model.offset(true),"Race shape cannot alter qualifying")
			# Force all other layers to their extreme to exercise total bounds.
			model.weekend = 0.0025
			model.race_aptitude = 0.0015
			model.stint = 0.0025
			model.race_form = 0.003
			check(absf(model.offset(false,fraction)) <= 0.01,"Combined positive pace adjustment stays within one percent")
			model.weekend *= -1.0
			model.race_aptitude *= -1.0
			model.stint *= -1.0
			model.race_form *= -1.0
			check(absf(model.offset(false,fraction)) <= 0.01,"Combined negative pace adjustment stays within one percent")
			previous = offset
		model.advance(100.0,0,40.0)
		var before_stop: float = model.trend_offset(0.8)
		model.advance(1.0,1,40.0)
		check(model.trend_offset(0.8) == before_stop,"Fresh tyres do not reset race trends")
		model.enabled = false
		check(model.trend_offset(0.8) == 0.0 and model.offset(false,0.8) == 0.0,"Calibration switch disables race trends")
	for shape in range(counts.size()):
		check(absf(counts[shape]/100.0-PaceVariation.RACE_SHAPE_WEIGHTS[shape]) < 3.0,"Race shape distribution matches configured weights")
	check(counts[0] > counts[1] and counts[3] < counts[4] and counts[3] < counts[5],"Steady is most common and late chargers are rare")
	# Real timing/controller wiring: leader distance is shared across the field.
	root.set_meta("roster_selection",{"file":"res://content/rosters/icr2_test/manifest.json","seed":1234,"ai_telemetry":false,"player_telemetry":false,"session_mode":"race","race_laps":100})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var driver = main.ai_cars[0].get_node("Driver")
	var control = main.race_control
	check(driver.performance_race_fraction() == -1.0,"Formation has no race trend")
	main.session.race_laps = 100
	main.session.show_green()
	main.lap_timing.entries[0].laps = 80
	control.performance_progress_tick = -1
	var fraction: float = driver.performance_race_fraction()
	check(fraction > 0.79 and fraction < 0.82,"Progress follows leader's scored race distance")
	check(main.ai_cars[1].get_node("Driver").performance_race_fraction() == fraction,"Lapped cars share the race timeline")
	driver.performance.race_shape = PaceVariation.RaceShape.LATE_CHARGER
	driver.performance.trend_start = 0.65
	driver.performance.trend_end = 0.98
	var trend: float = driver.performance.trend_offset(fraction)
	# Isolate this layer in the actual target and native/reference speed planner.
	driver.performance.weekend = 0.0
	driver.performance.race_aptitude = 0.0
	driver.performance.stint = 0.0
	driver.performance.race_form = 0.0
	var fixture = load("res://tools/validate_racecraft.gd").new()
	fixture.place(driver.car,100.0,0.0,70.0)
	var late_target: float = driver.target_lap_s()
	var late_speed: float = driver._planned_speed()
	driver.performance.race_shape = PaceVariation.RaceShape.STEADY
	check(is_equal_approx(late_target-driver.target_lap_s(),driver.base_lap_target_s*trend/(driver.baseline_speed_scale*driver.strength_speed_scale)),"Race trend reaches actual controller lap target")
	check(late_speed > driver._planned_speed(),"Late improvement increases native planned racing speed")
	check(preload("res://game/ai/native_ai.gd").report().failures == 0,"Native and GDScript planners agree with nonzero race trend")
	driver.performance.race_shape = PaceVariation.RaceShape.LATE_CHARGER
	fixture.free()
	var before: float = driver.performance_pace_offset()
	driver.mode = driver.Mode.PIT_ENTRY
	driver.car.player_state.replace_tyres()
	check(driver.performance_pace_offset() == before,"Pit service preserves the current race trend")
	main.session.race_control.phase = control.Phase.CLOSED
	main.lap_timing.entries[0].laps = 90
	control.performance_progress_tick = -1
	check(driver.performance_race_fraction() > fraction,"Scored caution distance advances race-long trends")
	check(driver.performance.trend_offset(driver.performance_race_fraction()) < trend,"Late charger gets stronger with race distance")
	main.lap_timing.entries[0].laps = 50
	control.performance_progress_tick = -1
	check(driver.performance_race_fraction() >= 0.89,"Race timeline never rewinds")
	main.session.start_qualifying()
	check(driver.performance_race_fraction() == -1.0,"Qualifying excludes race trends")
	main.free()
	print("RACE SHAPE COUNTS (10000 seeds): ",counts)
	for failure in failures:
		push_error(failure)
	print("ICR2 RACE TRENDS PASSED" if failures.is_empty() else "ICR2 RACE TRENDS FAILED")
	quit(0 if failures.is_empty() else 1)
