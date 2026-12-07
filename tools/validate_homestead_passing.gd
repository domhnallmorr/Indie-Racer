extends SceneTree
## Run headless with --fixed-fps 120. Exercises the 2001 field from the rolling start.

const TICKS_PER_SECOND := 120
const RACING_SECONDS := 125

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.set_meta("roster_selection", {
		"file": "res://content/rosters/irl_2001_homestead/manifest.json",
		"track_id": "homestead",
		"seed": 42,
		"session_mode": "race",
		"race_laps": 10,
		"incident_mode": "off",
		"ai_telemetry": false,
		"player_telemetry": false,
	})
	var main = load("res://game/main/main.tscn").instantiate()
	main.batch_static_visuals = false
	root.add_child(main)
	# Park the unattended player so the AI field has an open racing surface.
	main.player.global_transform = main.player.track.global_transform*main.track_data.pit_box_transform(0)
	main.player.reset_dynamics()
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.collision_layer = 0
	main.player.slipstream_enabled = false
	var drivers: Array = []
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		driver.race_plan.failure_progress = INF
		drivers.append(driver)
	var green_tick := -1
	var contacts := 0
	var raced_full_window := false
	for tick in range(TICKS_PER_SECOND*(RACING_SECONDS+100)):
		await physics_frame
		if main.session.status != main.session.Status.RUNNING:
			continue
		if green_tick < 0:
			green_tick = tick
		for car in main.ai_cars:
			contacts += int(car.car_contact_this_step)
		if tick-green_tick >= TICKS_PER_SECOND*RACING_SECONDS:
			raced_full_window = true
			break
	var attempts := 0
	var passes := 0
	for driver in drivers:
		attempts += driver.racecraft.attempts
		passes += driver.racecraft.passes
	var passed := drivers.size() == 26 and raced_full_window and passes > 0 and contacts == 0
	print("HOMESTEAD PASSING seed=42 field=",drivers.size()," attempts=",attempts,
		" passes=",passes," contact_steps=",contacts," full_window=",raced_full_window)
	main.free()
	quit(0 if passed else 1)
