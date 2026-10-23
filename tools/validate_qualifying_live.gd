extends SceneTree
## Actual AI driving through authored pit exits and timing gates on three ovals.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var base_scale := Engine.time_scale
	var base_hz := Engine.physics_ticks_per_second
	var base_steps := Engine.max_physics_steps_per_frame
	for track_id in ["mile_oval", "texas", "indianapolis"]:
		root.set_meta("roster_selection", {"session_mode": "qualifying", "track_id": track_id, "seed": 42, "player_telemetry": false, "ai_telemetry": false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		current_scene = main
		var control = main.qualifying_control
		if control.is_active(main.player):
			control.end_attempt("Player skipped for AI validation")
			await process_frame
		control.set_fast_forward(true)
		var entry: Dictionary = control.active_entry
		var allowance: float = entry.car.player_state.fuel_gal
		for frame in range(40000):
			await physics_frame
			if entry.qualifying_status == "Complete" or entry.qualifying_status.begins_with("No time"):
				break
		print("QUALIFYING LIVE %s: %s laps=%s total=%.3f fuel=%.3f/%.3f" % [track_id, entry.qualifying_status, entry.qualifying_laps, entry.qualifying_total, entry.car.player_state.fuel_gal, allowance])
		if entry.qualifying_total <= 0.0:
			failures.append(track_id+": AI failed to complete solo attempt")
		if not entry.car.player_state.fuel_gal < allowance:
			failures.append(track_id+": fuel was not consumed")
		main.queue_free()
		await process_frame
		if Engine.time_scale != base_scale or Engine.physics_ticks_per_second != base_hz or Engine.max_physics_steps_per_frame != base_steps:
			failures.append(track_id+": leaving qualifying failed to restore engine speed")
	for failure in failures: push_error(failure)
	quit(0 if failures.is_empty() else 1)
