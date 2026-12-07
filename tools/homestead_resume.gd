extends SceneTree
## Rebuild the recorded Homestead race as a normal, playable source session.

const CHECKPOINT := "res://tools/fixtures/homestead_lap_42.json"

func _initialize() -> void:
	call_deferred("_start")

func _start() -> void:
	var checkpoint = JSON.parse_string(FileAccess.get_file_as_string(CHECKPOINT))
	if not checkpoint is Dictionary or not checkpoint.get("cars") is Dictionary:
		push_error("Could not read the Homestead lap 42 checkpoint.")
		quit(1)
		return
	paused = true
	root.set_meta("roster_selection", checkpoint.selection)
	var main: Node = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	if not _restore_race(main, checkpoint):
		push_error("The Homestead checkpoint does not match the loaded track or field.")
		quit(1)
		return
	_show_pause_card(main)

func _restore_race(main: Node, checkpoint: Dictionary) -> bool:
	var timing = main.lap_timing
	if timing == null or timing.entries.size() != checkpoint.cars.size():
		return false
	for entry in timing.entries:
		var saved: Dictionary = checkpoint.cars.get(String(entry.car.name), {})
		if saved.is_empty():
			return false
		if saved.has("logged_stall") and entry.car.player_state.assigned_pit_box_id != saved.logged_stall:
			return false

	var track: Node3D = main.get_node("MileOval")
	# The normal green signal resets lap timing and starts formation release.
	# This session is already green, with its pace car back in the garage.
	main.session.status = main.session.Status.RUNNING
	main.green_banner_seconds = 0.0
	if main.rolling_start != null:
		main.rolling_start.complete = true
		main.rolling_start.green_shown = true
	main.pace_car.phase = main.pace_car.Phase.PARKED
	main.pace_car.clear_of_track = true
	main.pace_car.speed_mps = 0.0
	main.pace_car.model.flashing = false
	main.pace_car.global_transform = track.global_transform * main.track_data.pace_car_box
	main.pace_car.reset_physics_interpolation()
	main.race_control.caution_count = int(checkpoint.caution_count)
	main.wind.world_mps = _vec(checkpoint.wind_world_mps)
	call_group("track_wind_visuals", "set_track_wind", main.wind.world_mps)

	timing.clock = float(checkpoint.race_clock_s)
	timing.ai_sample_time = timing.clock
	for entry in timing.entries:
		var car: Node3D = entry.car
		var saved: Dictionary = checkpoint.cars[String(car.name)]
		car.wind_world_mps = main.wind.world_mps
		if car == main.player:
			_restore_player(car, track, saved)
		else:
			_restore_ai(car, track, saved)
		_restore_timing(timing, entry, saved.timing)
		car.update_zone_state()
		car.reset_physics_interpolation()

	# Recompute traffic and cutoff state after every car has been placed.
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		driver._update_car_collisions()
		if driver.mode == driver.Mode.PIT_ENTRY:
			main.race_control.pit_pending[car] = true
		if driver.visual_smoothing != null:
			driver.visual_smoothing.reset()
	main.race_control.log_event("resume", main.player, {"source": checkpoint.source_race})
	main.player.get_node("Cockpit").activate()
	main._update_camera_shadows()
	main._update_hud()
	return true

func _restore_player(car: Node3D, track: Node3D, saved: Dictionary) -> void:
	car.reset_dynamics()
	_place_car(car, track, saved)
	var state = car.player_state
	state.fuel_gal = float(saved.fuel_gal)
	state.tyre_conditions = PackedFloat64Array(saved.tyre_conditions)
	state.tyre_warmup_laps = int(saved.tyre_warmup_laps)
	state.tyre_outlap_completed = state.tyre_warmup_laps >= state.TYRE_WARMUP_LAPS
	state.fuel_changed.emit()
	for property in saved.sim:
		car.sim.set(property, saved.sim[property])
	car.sim.set_vehicle_mass(car.parameters.values.mass_kg + state.fuel_mass_kg())
	car.sim.front_omega = (car.sim.front_left_omega + car.sim.front_right_omega) * .5
	car.sim.rear_omega = (car.sim.rear_left_omega + car.sim.rear_right_omega) * .5
	car.sim._independent_front_active = true
	car.sim._independent_rear_active = true
	car.velocity = track.global_basis * _vec(saved.velocity)
	car.suspension_normal = (track.global_basis * _vec(saved.normal)).normalized()
	for property in saved.suspension:
		car.sim.suspension.set(property, saved.suspension[property])
	car.sim.suspension.initialized = true
	car._update_support_mode()

func _restore_ai(car: Node3D, track: Node3D, saved: Dictionary) -> void:
	var state = car.player_state
	var driver := car.get_node("Driver")
	var plan = driver.race_plan
	driver.completed_fuel_stops = int(saved.stops_completed)
	driver.laps = int(saved.timing.laps)
	driver.mode = driver.Mode.RACING
	if saved.timing.has("retired"):
		car.global_transform = state.stall_pose
		car.reset_dynamics()
		car.set_meta("retired", true)
		car.set_meta("pit_ghost", true)
		car.collision_layer = 0
		car.collision_mask = 0
		state.terminal_failure = true
		state.incident_name = saved.timing.retired
		state.set_engine_running(false)
		state.pit_stall_state = state.StallState.STOPPED
		plan.failure_progress = INF
		plan.retired = true
		plan.recovered = true
		return

	# Fuel is estimated from logged service levels and the distance driven;
	# the tyre log records stint length only, so restore distance-based wear.
	var burn_per_m: float = state.fuel_per_lap_gal / state.fuel_reference_lap_m
	state.fuel_gal = clampf(saved.fuel_anchor_gal - saved.fuel_burn_distance_m * burn_per_m, .03, state.fuel_capacity_gal)
	state.tyre_condition = 1.0 - saved.tyre_distance_m * state.tyre_wear_rate / state.tyre_life_m
	state.tyre_warmup_laps = int(saved.tyre_warmup_laps)
	state.tyre_outlap_completed = state.tyre_warmup_laps > 0
	if saved.has("pit_entry_start"):
		# Rebuild the same assigned-stall route with the normal driver code,
		# then move forward to the car's recorded position on that route.
		var approach: Dictionary = saved.pit_entry_start
		_place_car(car, track, approach)
		driver.index = _path_index(driver.race, _vec(approach.position), int(approach.index))
		driver.elapsed = float(approach.elapsed)
		driver._begin_pit_entry()
		driver.index = _path_index(driver.route, _vec(saved.position), int(saved.index))
	else:
		driver.index = _path_index(driver.race, _vec(saved.position), int(saved.index))
	driver.elapsed = float(saved.driver_clock)
	driver.racecraft.lane = float(saved.lane)
	driver.racecraft.target_lane = float(saved.target_lane)
	driver.racecraft.passes = int(saved.passes)
	_place_car(car, track, saved)
	car.velocity.y = float(saved.vertical_mps)

func _place_car(car: Node3D, track: Node3D, saved: Dictionary) -> void:
	var pose := Transform3D(Basis(Vector3.UP, deg_to_rad(saved.heading_deg)), _vec(saved.position))
	car.global_transform = track.global_transform * pose
	car.speed_mps = float(saved.speed_mps)
	car.player_state.speed_mps = car.speed_mps
	car.velocity = -car.global_basis.z * car.speed_mps

func _path_index(path: PackedVector3Array, position: Vector3, recorded: int) -> int:
	# Preserve the logged index when it still agrees with the current path.
	if recorded >= 0 and recorded < path.size() and path[recorded].distance_to(position) < 3.0:
		return recorded
	var nearest := 0
	for i in range(1, path.size()):
		if path[i].distance_squared_to(position) < path[nearest].distance_squared_to(position):
			nearest = i
	return nearest

func _restore_timing(timing: Node, entry: Dictionary, saved: Dictionary) -> void:
	var splits := {}
	for lap in saved.crossings:
		splits[int(lap)] = float(saved.crossings[lap])
	entry.line_crossings = splits
	entry.laps = int(saved.laps)
	entry.started = splits[entry.laps]
	entry.expected = int(saved.get("expected", 0))
	entry.armed = not saved.has("retired")
	entry.previous = timing.track.to_local(entry.car.global_position)
	entry.best = float(saved.best)
	entry.last = float(saved.last)
	entry.tyre_set_id = entry.car.player_state.tyre_set_id
	if saved.has("last_pit_lap"):
		entry.last_pit_lap = int(saved.last_pit_lap)
	if saved.has("retired"):
		timing.retire(entry.car, saved.retired)
		entry.retirement_time = float(saved.retirement_time)

func _show_pause_card(main: Node) -> void:
	var overlay := CanvasLayer.new()
	overlay.layer = 20
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	main.add_child(overlay)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.03, 0.04, 0.55)
	overlay.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	panel.add_child(margin)
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	var column := VBoxContainer.new()
	margin.add_child(column)
	column.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Homestead  •  Lap 42 of 200"
	title.add_theme_font_size_override("font_size", 25)
	column.add_child(title)
	var detail := Label.new()
	detail.text = "Green flag · 199 mph · 1.14 gal\nPit entry is just ahead. Be ready to brake."
	column.add_child(detail)
	var resume := Button.new()
	resume.text = "Resume race"
	column.add_child(resume)
	resume.pressed.connect(func():
		overlay.queue_free()
		paused = false)
	resume.grab_focus()

func _vec(point: Array) -> Vector3:
	return Vector3(point[0], point[1], point[2])
