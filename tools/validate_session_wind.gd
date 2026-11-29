extends SceneTree

const SessionWind = preload("res://game/race/session_wind.gd")
const NativeAi = preload("res://game/ai/native_ai.gd")
const BicycleModel = preload("res://game/vehicle/bicycle_model.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func validate() -> void:
	var wind := SessionWind.new()
	var profile := SessionWind.DEFAULT_PROFILE.duplicate()
	profile.north_heading_deg = 90.0
	wind.configure({"wind_speed_mph":30.0},profile,0,"mile_oval","practice",Basis.IDENTITY)
	check(wind.world_mps.is_equal_approx(Vector3.RIGHT*30.0*SessionWind.MPH_TO_MPS),"Track compass offset rotates constant wind")
	var random := {"wind_mode":"random"}
	wind.configure(random,profile,42,"mile_oval","practice",Basis.IDENTITY)
	var first := wind.world_mps
	wind.configure(random,profile,43,"mile_oval","practice",Basis.IDENTITY)
	check(not wind.world_mps.is_equal_approx(first),"Different seed yields a different wind")
	wind.configure(random,profile,42,"mile_oval","race",Basis.IDENTITY)
	check(not wind.world_mps.is_equal_approx(first),"Session types draw independently")
	wind.configure(random,profile,42,"mile_oval","practice",Basis.IDENTITY)
	check(wind.world_mps == first and wind.speed_mph >= 5.0 and wind.speed_mph <= 15.0,"Random wind repeats within the configured profile")

	root.set_meta("roster_selection",{"file":"res://content/rosters/icr2_test/manifest.json",
		"ai_telemetry":false,"player_telemetry":false})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	menu._on_race_weekend_pressed()
	menu.wind_mode.select(1)
	menu._update_wind_controls(1)
	menu.wind_seed.value = 42
	await process_frame
	var continue_button: Button = menu.get_node("Center/WeekendSetup/Panel/Margin/Layout/Continue")
	check(menu.wind_seed.visible and not menu.wind_speed.visible,"Random mode shows the seed")
	check(root.get_visible_rect().encloses(continue_button.get_global_rect()),"Continue fits inside the setup viewport")
	menu._on_setup_continue_pressed()
	menu._on_practice_pressed()
	await scene_changed
	var main = current_scene
	wind.configure(random,main.track_data.wind_profile,42,"mile_oval","practice",main.get_node("MileOval").global_basis)
	check(main.active_seed == 42 and main.wind.world_mps == wind.world_mps,"Menu seed reaches the live session")
	check(main.player.wind_world_mps == wind.world_mps,"Player receives session wind")
	_validate_player_aero(main.player.sim.p)
	_validate_crosswind(main.player.sim.p)
	check(main.ai_cars.size() == 2,"Both reference opponents spawned")
	for car in main.ai_cars:
		check(car.wind_world_mps == wind.world_mps,"Opponent receives the same session wind")
	if not main.ai_cars.is_empty():
		_validate_drag(main.ai_cars[0])

	check(NativeAi.failures == 0,"Wind-assisted speed planning matches the GDScript reference")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("SESSION WIND PASSED: menu, seed, shared wind, player aero balance, AI pace and drag.")
	quit(0 if failures.is_empty() else 1)

func _validate_player_aero(parameters: Dictionary) -> void:
	var sim := BicycleModel.new()
	sim.configure(parameters)
	var outputs: Array[Vector2] = []
	for tailwind in [-30.0,0.0,30.0]:
		sim.reset()
		sim.u = 85.0
		sim.wind_body_mps = Vector2(tailwind*SessionWind.MPH_TO_MPS,0.0)
		sim.advance(.00001,0.0,0.0,0.0)
		outputs.append(Vector2(sim.drag_n,sim.downforce_n))
	check(outputs[0].x > outputs[1].x and outputs[1].x > outputs[2].x,"Player drag responds to longitudinal wind")
	check(outputs[0].y > outputs[1].y and outputs[1].y > outputs[2].y,"Player downforce responds to longitudinal wind")
	sim.wind_drag_only = true
	var speeds: Array[float] = []
	for tailwind in [-30.0,0.0,30.0]:
		sim.reset()
		sim.u = 85.0
		sim.wind_body_mps = Vector2(tailwind*SessionWind.MPH_TO_MPS,0.0)
		sim.advance(.00001,0.0,0.0,0.0)
		speeds.append(sim.u)
		check(is_equal_approx(sim.downforce_n,outputs[1].y),"Bicycle AI retains still-air downforce")
	check(speeds[0] < speeds[1] and speeds[1] < speeds[2],"Bicycle AI longitudinal drag responds to wind")

func _validate_crosswind(parameters: Dictionary) -> void:
	var sim := BicycleModel.new()
	var p := parameters.duplicate()
	preload("res://game/vehicle/aero_model.gd").apply(p,"speedway",14.0,8.0)
	sim.configure(p)
	sim.u = 85.0
	sim.advance(.00001,0.0,0.0,0.0)
	var calm_balance := sim.front_downforce_n/sim.downforce_n
	var crosswind := 30.0*SessionWind.MPH_TO_MPS
	var airspeed := Vector2(85.0,crosswind).length()
	var cosine := 85.0/airspeed
	var pressure := .5*float(p.air_density_kg_m3)*airspeed**2
	var underfloor := float(p.downforce_area_m2-p.front_wing_downforce_area_m2-p.rear_wing_downforce_area_m2)*cosine**32
	var front_wing := float(p.front_wing_downforce_area_m2)*cosine**3
	var rear_wing := float(p.rear_wing_downforce_area_m2)*cosine**8
	var crosswind_balance := 0.0
	for side in [-1.0,1.0]:
		sim.reset()
		sim.u = 85.0
		sim.wind_body_mps = Vector2(0.0,side*crosswind)
		sim.advance(.00001,0.0,0.0,0.0)
		check(is_equal_approx(sim.front_downforce_n,pressure*(underfloor/3.0+front_wing)),"Front aero matches its separate wing and underfloor yaw factors")
		check(is_equal_approx(sim.rear_downforce_n,pressure*(underfloor*2.0/3.0+rear_wing)),"Rear aero matches its separate wing and underfloor yaw factors")
		crosswind_balance = sim.front_downforce_n/sim.downforce_n
	check(crosswind_balance > calm_balance,"Crosswind moves the test setup's aero balance forward")
	sim.reset()
	sim.u = 85.0
	sim.wind_body_mps = Vector2(0.0,crosswind)
	sim.front_wing_integrity = 0.0
	sim.advance(.00001,0.0,0.0,0.0)
	check(is_equal_approx(sim.front_downforce_n,pressure*underfloor/3.0),"A lost wing removes only its yaw-adjusted downforce")
	sim.reset()
	sim.front_wing_integrity = 1.0
	sim.wind_drag_only = true
	sim.u = 85.0
	sim.wind_body_mps = Vector2(0.0,crosswind)
	sim.advance(.00001,0.0,0.0,0.0)
	check(is_equal_approx(sim.front_downforce_n/sim.downforce_n,calm_balance),"Bicycle AI keeps its aero balance in crosswind")
	print("Player front aero balance at 85 m/s, calm / 30 mph crosswind: %.2f%% / %.2f%%" % [calm_balance*100.0,crosswind_balance*100.0])

func _validate_drag(car) -> void:
	var driver = car.get_node("Driver")
	driver.mode = driver.Mode.RACING
	var best := 0.0
	for at in range(driver.race.size()):
		if driver.tow_straight_weights[at] >= .99 and driver.reference_speeds[at] > best:
			driver.index = at
			best = driver.reference_speeds[at]
	check(best > 0.0,"Track has a straight reference speed")
	car.global_position = car.track.to_global(driver.race[driver.index])
	car.speed_mps = best
	var along: Vector3 = -car.global_basis.z
	along.y = 0.0
	along = along.normalized()*30.0*SessionWind.MPH_TO_MPS
	car.wind_world_mps = Vector3.ZERO
	var calm_target: float = driver._planned_speed()
	var calm_acceleration: float = car.available_acceleration(best)
	car.wind_world_mps = along
	var tailwind_target: float = driver._planned_speed()
	check(tailwind_target > calm_target and car.available_acceleration(best) > calm_acceleration,
		"Tailwind raises straight-line target and available acceleration")
	car.wind_world_mps = -along
	var headwind_target: float = driver._planned_speed()
	check(headwind_target < calm_target and car.available_acceleration(best) < calm_acceleration,
		"Headwind reduces straight-line target and available acceleration")
	car.wind_world_mps = along.cross(Vector3.UP)
	check(is_equal_approx(driver._planned_speed(),calm_target) and is_equal_approx(car.available_acceleration(best),calm_acceleration),
		"Pure crosswind preserves reference AI pace and drag")
	print("AI straight target, headwind / calm / tailwind: %.1f / %.1f / %.1f mph" %
		[headwind_target/SessionWind.MPH_TO_MPS,calm_target/SessionWind.MPH_TO_MPS,tailwind_target/SessionWind.MPH_TO_MPS])
