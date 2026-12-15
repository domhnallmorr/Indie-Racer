extends Node
## A single out-lap, one complete warm-up lap, then two consecutive timed laps.
## Cars are cleared to their stalls after an attempt before releasing the next.
var main: Node
var queue: Array[Dictionary] = []
var active_entry: Dictionary = {}
var next_index := 0
var ending := false
var attempt_seconds := 0.0
var player_entry: Dictionary = {}
var fast_forward := false
var speed_button: Button
var original_time_scale := Engine.time_scale
var original_physics_hz := Engine.physics_ticks_per_second
var original_max_steps := Engine.max_physics_steps_per_frame
const FAST_SPEED := 8

static func running_order(entries: Array[Dictionary], seed_value: int) -> Array[Dictionary]:
	var drawn := entries.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x51414C
	for i in range(drawn.size()-1, 0, -1):
		var other := rng.randi_range(0, i)
		var entry: Dictionary = drawn[i]
		drawn[i] = drawn[other]
		drawn[other] = entry
	return drawn

func configure(scene: Node) -> void:
	main = scene
	main.session.qualifying_control = self
	queue = running_order(main.lap_timing.entries, main.active_seed)
	main.lap_timing.lap_completed.connect(_on_lap_completed)
	main.lap_timing.lap_invalidated.connect(_on_invalidated)
	for i in range(queue.size()):
		var entry: Dictionary = queue[i]
		entry.order = i
		if entry.car == main.player: player_entry = entry
		entry["qualifying_laps"] = []
		entry["qualifying_total"] = 0.0
		entry["qualifying_status"] = "Waiting"
		var car = entry.car
		car.driving_enabled = false
		if car == main.player: car.get_node("Cockpit").deactivate()
		car.set_meta("qualifying_released", false)
		car.slipstream_enabled = false
		car.dirty_air_enabled = false
		car.process_mode = Node.PROCESS_MODE_DISABLED
		if car.has_node("Driver"):
			var driver = car.get_node("Driver")
			driver.practice_cycle = false
			driver.race_pit_cycle = false
			driver.rivals.assign([car])
			driver.racecraft.enabled = false
	speed_button = Button.new()
	speed_button.name = "QualifyingSpeed"
	speed_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	speed_button.offset_left = 18
	speed_button.offset_right = 298
	speed_button.offset_top = -80
	speed_button.offset_bottom = -40
	speed_button.focus_mode = Control.FOCUS_NONE
	speed_button.pressed.connect(toggle_fast_forward)
	main.get_node("HUD").add_child(speed_button)
	_next_attempt()
	_update_speed_button()

func can_fast_forward() -> bool:
	return not active_entry.is_empty() and active_entry.car != main.player and main.session.status == main.session.Status.RUNNING

func toggle_fast_forward() -> void:
	set_fast_forward(not fast_forward)

func set_fast_forward(enabled: bool) -> void:
	fast_forward = enabled and can_fast_forward()
	var multiplier := FAST_SPEED if fast_forward else 1
	# Increase tick cadence with time scale to preserve the simulation step size.
	Engine.physics_ticks_per_second = original_physics_hz * multiplier
	Engine.max_physics_steps_per_frame = original_max_steps * multiplier
	Engine.time_scale = original_time_scale * multiplier
	_update_speed_button()

func _update_speed_button() -> void:
	if speed_button == null: return
	speed_button.disabled = not can_fast_forward()
	speed_button.text = "F7  •  %s" % ("Normal speed (currently 8×)" if fast_forward else "Fast forward 8×" if can_fast_forward() else "Your run • normal speed")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_F7 or event.physical_keycode == KEY_F7):
		toggle_fast_forward()
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	Engine.time_scale = original_time_scale
	Engine.physics_ticks_per_second = original_physics_hz
	Engine.max_physics_steps_per_frame = original_max_steps

func is_active(car: Node3D) -> bool:
	return not ending and not active_entry.is_empty() and active_entry.car == car

func _next_attempt() -> void:
	ending = false
	if next_index >= queue.size():
		active_entry = {}
		set_fast_forward(false)
		main.session.status = main.session.Status.FINISHED
		main.session.finished.emit()
		return
	active_entry = queue[next_index]
	next_index += 1
	attempt_seconds = 0.0
	var car = active_entry.car
	var state = car.player_state
	# Six lap equivalents cover pit transit, warm-up, two timed laps and reserve.
	# Use distance calibration so long tracks receive the same running range.
	state.selected_fuel_gal = minf(state.fuel_capacity_gal, 6.0 * main.track_data.circuit_length_m * state.fuel_per_lap_gal / state.fuel_reference_lap_m)
	state.fuel_gal = state.selected_fuel_gal
	state.replace_tyres()
	state.fuel_changed.emit()
	car.set_meta("qualifying_released", true)
	car.process_mode = Node.PROCESS_MODE_INHERIT
	active_entry.previous = main.get_node("MileOval").to_local(car.global_position)
	active_entry["qualifying_status"] = "Out-lap"
	if car == main.player:
		set_fast_forward(false)
		if main.get("race_director") != null:
			main.race_director.set_enabled(false)
		var camera = main.get_node("InspectionCamera")
		camera.followed_ai = -1
		camera.tv_mode = false
		car.get_node("Cockpit").activate()
		var shell = main.get_node_or_null("HUD/RaceUI")
		car.driving_enabled = shell == null or not shell.visible
		if shell != null: shell.driving_was_enabled = true
	else:
		var driver = car.get_node("Driver")
		driver.release_delay = 0.0
		driver.elapsed = 0.0
		driver.mode = driver.Mode.WAITING
		state.request_departure()
		if main.get("race_director") == null or not main.race_director.enabled:
			main.get_node("InspectionCamera").show_subject(car)
	_update_speed_button()

func _physics_process(delta: float) -> void:
	if active_entry.is_empty() or ending:
		return
	var state = active_entry.car.player_state
	# Waiting for the player's initial release does not consume their attempt.
	if state.pit_stall_state == state.StallState.STOPPED:
		if attempt_seconds > 0.0: end_attempt("Returned to garage")
		return
	attempt_seconds += delta
	if state.terminal_failure or not state.has_fuel():
		end_attempt("Unable to continue")
	elif attempt_seconds > 600.0:
		end_attempt("Attempt timed out")
	elif active_entry.laps == 0 and active_entry.armed:
		active_entry["qualifying_status"] = "Warm-up lap"

func _on_lap_completed(entry: Dictionary, seconds: float) -> void:
	if not is_active(entry.car): return
	if entry.laps == 1:
		entry["qualifying_status"] = "Timed lap 1 / 2"
		return
	entry.qualifying_laps.append(seconds)
	if entry.qualifying_laps.size() == 2:
		entry.qualifying_total = entry.qualifying_laps[0] + entry.qualifying_laps[1]
		end_attempt("Complete")
	else:
		entry["qualifying_status"] = "Timed lap 2 / 2"

func _on_invalidated(car: Node3D) -> void:
	if is_active(car): end_attempt("Lap invalidated")

func end_attempt(reason: String) -> void:
	if active_entry.is_empty() or ending: return
	ending = true
	active_entry["qualifying_status"] = "Complete" if active_entry.qualifying_total > 0.0 else "No time: " + reason
	_finish_attempt.call_deferred()

func _finish_attempt() -> void:
	var car = active_entry.car
	if car == main.player:
		car.get_node("Cockpit").deactivate()
	car.set_meta("qualifying_released", false)
	car.global_transform = car.player_state.stall_pose
	car.player_state.park_in_stall()
	car.driving_enabled = false
	car.process_mode = Node.PROCESS_MODE_DISABLED
	active_entry.armed = false
	_next_attempt()

func instruction() -> String:
	if active_entry.is_empty(): return "QUALIFYING COMPLETE"
	var text := "%s (%d / %d) — %s" % [active_entry.name, next_index, queue.size(), active_entry.qualifying_status]
	if active_entry.car != main.player and not player_entry.is_empty():
		text += "\nYour turn: %d / %d — %s • F7: %s" % [player_entry.order+1, queue.size(), player_entry.qualifying_status, "8×" if fast_forward else "1×"]
	return text
