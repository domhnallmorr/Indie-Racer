extends SceneTree
## Start real sessions for every available track, including newly added packages.
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	Engine.physics_ticks_per_second = 120
	var catalog = root.get_node("ContentCatalog")
	catalog.refresh()
	var count := 0
	for track_id in catalog.tracks:
		if not catalog.tracks[track_id].available: continue
		root.set_meta("roster_selection",{"track_id":track_id,"session_mode":"private_testing","seed":123,"player_telemetry":false,"ai_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		var car = main.player
		car.set_physics_process(false)
		check(car.physics_ready and car.driving_enabled,track_id+": player physics ready")
		check(car._suspension_owns_support(),track_id+": travel suspension enabled by default")
		check(car.sim.suspension.profile_id == "indy_icr2_setup_suspension_v9",track_id+": current suspension profile")
		check(car.can_adjust_live_bars(),track_id+": live bars available")
		var monitor = main.get_node("PitMonitor")
		monitor.open()
		monitor._open_roll()
		check(monitor.roll.mechanical_controls.visible and monitor.roll.wheel_travel.button_pressed,track_id+": suspension setup available")
		monitor.close()
		# Settle at the actual pit spawn, using collision geometry and road sampling.
		for tick in range(120):
			await physics_frame
			car.drive_step(1.0/120,0,1,0)
		check(car.sim.suspension.has_support(),track_id+": suspension supports pit spawn")
		check(car.sim.suspension.road_present.count(1) == 4,track_id+": all wheels sample the road")
		check(car.global_position.is_finite(),track_id+": finite position")
		for wheel_load in car.sim.wheel_loads:
			check(is_finite(wheel_load) and wheel_load >= 0,track_id+": finite nonnegative wheel loads")
		print("PLAYER TRACK ",track_id," profile=",car.sim.suspension.profile_id," support=",car.sim.suspension.has_support()," road_samples=",car.sim.suspension.road_present.count(1))
		main.free()
		await process_frame
		count += 1
	check(count > 0,"Playable tracks discovered")
	for failure in failures: push_error(failure)
	print("ALL TRACK PLAYER PHYSICS ","PASSED" if failures.is_empty() else "FAILED"," tracks=",count)
	quit(0 if failures.is_empty() else 1)
