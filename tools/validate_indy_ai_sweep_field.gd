extends SceneTree
## A full lap and bank transitions with all 32 AI active. Run sequentially with
## --indy-road-lookup and --indy-ai-swept-movement to compare behaviour reports.
const DT := 1.0/120.0
var failures: Array[String] = []
var layout := "pack"
var seconds := 64.0

func _initialize() -> void:
	Engine.physics_ticks_per_second = 120
	Engine.time_scale = 1
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":1180272082,"session_mode":"practice","incident_mode":"off","ai_telemetry":false})
	call_deferred("validate")

func validate() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--layout="): layout = argument.trim_prefix("--layout=")
		if argument.begins_with("--seconds="): seconds = float(argument.trim_prefix("--seconds="))
	if layout not in ["pack","spread"] or seconds < 64:
		push_error("Use --layout=pack|spread and at least 64 seconds")
		quit(1)
		return
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var fixture = load("res://tools/validate_racecraft.gd").new()
	for i in range(main.ai_cars.size()):
		var car = main.ai_cars[i]
		var driver = car.get_node("Driver")
		driver.practice_cycle = false
		driver.race_plan.failure_progress = INF
		var distance: float = 200+i*driver.race_length_m/main.ai_cars.size() if layout == "spread" else 200+(i/2)*14.0
		fixture.place(car,distance,0.0 if layout == "spread" else (-.45 if i%2 == 0 else .45),95)
		driver._update_car_collisions()
	fixture.free()
	var support_loss_ticks := 0
	var car_contacts := 0
	var wall_impacts := 0
	var maximum_line_error := 0.0
	var maximum_height_error := 0.0
	for tick in range(roundi(seconds/DT)):
		await physics_frame
		for car in main.ai_cars:
			if not car.global_position.is_finite(): failures.append("Nonfinite AI position")
			if tick > 120 and not car.has_road_support(): support_loss_ticks += 1
			if car.car_contact_this_step: car_contacts += 1
			if not car.wall_impact_this_step.is_empty(): wall_impacts += 1
			maximum_line_error = maxf(maximum_line_error,car.get_node("Driver").current_line_error)
			if car.road_lookup_active:
				var support: Vector4 = car._lookup_support(car.global_position)
				if not is_finite(support.x): failures.append("Active lookup outside supported footprint")
				else: maximum_height_error = maxf(maximum_height_error,absf(car.global_position.y-support.x))
	var minimum_laps := 1000
	var minimum_speed := INF
	var swept_ticks := 0
	var limit_ticks := 0
	for car in main.ai_cars:
		minimum_laps = mini(minimum_laps,car.get_node("Driver").laps)
		minimum_speed = minf(minimum_speed,car.speed_mps)
		swept_ticks += car.swept_movement_ticks
		limit_ticks += car.swept_movement_limit_ticks
	if minimum_laps < 1: failures.append("Every car must complete a lap")
	if minimum_speed < 60: failures.append("Every car must retain racing speed")
	if support_loss_ticks > 0: failures.append("Field lost road support")
	if maximum_height_error > .001: failures.append("Table height discrepancy exceeded 1 mm")
	if limit_ticks > 0: failures.append("Sweep budget was exhausted")
	var custom := preload("res://game/vehicle/indy_road_lookup.gd").swept_movement_enabled()
	if custom and swept_ticks < seconds/DT*main.ai_cars.size()*.97: failures.append("Field did not exercise the prototype throughout the lap")
	var report := {"seconds":seconds,"layout":layout,"cars":main.ai_cars.size(),"swept_movement":custom,"support_loss_ticks":support_loss_ticks,"car_contact_ticks":car_contacts,"wall_impact_ticks":wall_impacts,"maximum_line_error_m":maximum_line_error,"maximum_height_error_m":maximum_height_error,"minimum_laps":minimum_laps,"minimum_speed_mps":minimum_speed,"swept_ticks":swept_ticks,"limit_ticks":limit_ticks,"failures":failures}
	var output := "res://builds/ai_swept_movement/field_sweep.json" if custom else "res://builds/ai_swept_movement/field_lookup.json"
	if layout == "spread": output = "res://builds/indy_spread_performance/field_support.json"
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("INDY AI SWEEP FIELD ","PASSED" if failures.is_empty() else "FAILED"," ",JSON.stringify(report))
	for failure in failures.slice(0,20): push_error(failure)
	main.free()
	quit(0 if failures.is_empty() else 1)
