extends Node
## Normalized steering torque from existing front contact forces, not a centering spring.
const SAVE_PATH := "user://wheel_controls.cfg"
const EXTENSION_PATH := "res://game/input/native/indy_ffb.gdextension"
const OUTPUT_PERIOD := 1.0/60.0
const RACK_REFERENCE_NM := 800.0
const MODEL_VERSION := "front_trail_v2_headroom"
var save_path := SAVE_PATH
var wheel: Node
var backend: RefCounted
var settings := {"enabled": false, "device_guid": "", "gain": .20, "damping": .10, "smoothing_ms": 20.0, "invert": false}
var device_list: Array = []
var status_label: Label
var device_select: OptionButton
var broadcast_controls := false
var active := false
var output := 0.0
var target := 0.0
var elapsed := 0.0
var previous_steering := 0.0
var steering_initialized := false
var last_sample_usec := 0
var faulted := false
var last_driver_error := ""
var peak_output := 0.0
var sent_updates := 0
var raw_force := 0.0
var last_sent_force := 0.0
var last_sent_usec := 0
var clipped_samples := 0
var sample_count := 0
var message := "Force feedback disabled"
var native_input: Dictionary = {}
var previous_buttons := PackedByteArray()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var config := ConfigFile.new()
	if config.load(save_path) == OK:
		for key in settings:
			var value = config.get_value("force_feedback",key,settings[key])
			if key in ["gain","damping","smoothing_ms"]:
				if (value is float or value is int) and is_finite(float(value)):
					settings[key] = clampf(float(value),0,100 if key == "smoothing_ms" else 1)
			elif typeof(value) == typeof(settings[key]):
				settings[key] = value
	_initialize_backend()

func _initialize_backend() -> void:
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
		message = "Force feedback requires a Windows game window"
		return
	if not ClassDB.class_exists("IndyForceFeedback"):
		# Exports may relocate the native DLL; an automatically loaded class
		# is sufficient even when the source-checkout library path is absent.
		if not FileAccess.file_exists("res://game/input/native/bin/indy_force_feedback.dll"):
			message = "Build force feedback with tools/build_force_feedback.ps1, then restart"
			return
		var error := GDExtensionManager.load_extension(EXTENSION_PATH)
		if error not in [GDExtensionManager.LOAD_STATUS_OK,GDExtensionManager.LOAD_STATUS_ALREADY_LOADED]:
			message = "Could not load the Windows force-feedback extension"
			return
	backend = ClassDB.instantiate("IndyForceFeedback")

func build_controls(parent: Control, broadcast_style := false) -> void:
	broadcast_controls = broadcast_style
	if not broadcast_controls:
		var heading := Label.new()
		heading.text = "FORCE FEEDBACK (WINDOWS)"
		parent.add_child(heading)
	var toggle := CheckButton.new()
	toggle.name = "ForceFeedbackEnabled"
	toggle.text = "Enable force feedback"
	toggle.button_pressed = settings.enabled
	toggle.disabled = backend == null
	toggle.toggled.connect(func(value: bool): settings.enabled = value; _save(); reset_connection())
	parent.add_child(toggle)
	var row := HBoxContainer.new()
	parent.add_child(row)
	device_select = OptionButton.new()
	device_select.name = "ForceFeedbackDevice"
	device_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if broadcast_controls:
		device_select.fit_to_longest_item = false
		device_select.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	device_select.item_selected.connect(func(index: int):
		settings.device_guid = device_select.get_item_metadata(index)
		if broadcast_controls:
			device_select.tooltip_text = device_select.get_item_text(index)
		_save()
		reset_connection()
	)
	row.add_child(device_select)
	var refresh := Button.new()
	refresh.text = "Refresh wheels"
	refresh.disabled = backend == null
	refresh.pressed.connect(refresh_devices)
	row.add_child(refresh)
	refresh_devices()
	if broadcast_controls:
		var response := Label.new()
		response.theme_type_variation = &"BroadcastSettingsSection"
		response.text = "STEERING RESPONSE"
		parent.add_child(response)
	for field in [["gain","Strength (%)",100.0,5.0],["damping","Damping (%)",100.0,5.0],["smoothing_ms","Smoothing (ms)",100.0,5.0]]:
		var field_row := HBoxContainer.new()
		parent.add_child(field_row)
		var label := Label.new()
		label.text = field[1]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field_row.add_child(label)
		var amount := SpinBox.new()
		amount.name = "ForceFeedback_"+field[0]
		amount.max_value = field[2]
		amount.step = field[3]
		var scale := 1.0 if field[0] == "smoothing_ms" else 100.0
		amount.value = float(settings[field[0]])*scale
		amount.value_changed.connect(func(value: float): settings[field[0]] = value/scale; _save(); reset_connection())
		field_row.add_child(amount)
	var invert := CheckButton.new()
	invert.name = "ForceFeedbackInvert"
	invert.text = "Invert force direction"
	invert.button_pressed = settings.invert
	invert.toggled.connect(func(value: bool): settings.invert = value; _save(); reset_connection())
	parent.add_child(invert)
	var hint := Label.new()
	hint.text = "Select your steering wheel above. Start at 20% strength.\nIf it pulls further into a turn, change Invert force direction.\nForce releases in menus, setup, pit service and when focus is lost."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if broadcast_controls:
		hint.add_theme_font_size_override("font_size", 14)
	parent.add_child(hint)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if broadcast_controls:
		var status_plate := PanelContainer.new()
		status_plate.theme_type_variation = &"BroadcastSettingsReadout"
		parent.add_child(status_plate)
		status_label.add_theme_font_size_override("font_size", 14)
		status_plate.add_child(status_label)
	else:
		parent.add_child(status_label)

func refresh_devices() -> void:
	reset_connection()
	device_list = backend.devices() if backend != null else []
	device_select.clear()
	device_select.add_item("Select wheel" if broadcast_controls else "Select force-feedback steering wheel")
	device_select.set_item_metadata(0,"")
	for device in device_list:
		device_select.add_item(device.name)
		var index := device_select.item_count-1
		device_select.set_item_metadata(index,device.guid)
		if device.guid == settings.device_guid:
			device_select.select(index)
	if broadcast_controls:
		device_select.tooltip_text = device_select.get_item_text(device_select.selected)
	if backend != null:
		message = backend.status()
		if device_select.selected == 0 and not String(settings.device_guid).is_empty():
			message = "Saved force-feedback wheel is disconnected; reconnect and refresh"

func _save() -> void:
	var config := ConfigFile.new()
	config.load(save_path)
	for key in settings:
		config.set_value("force_feedback",key,settings[key])
	if config.save(save_path) != OK:
		push_warning("Could not save force-feedback settings")

func can_drive() -> bool:
	if faulted or not settings.enabled or backend == null or settings.gain <= 0 or String(settings.device_guid).is_empty():
		return false
	if not is_instance_valid(wheel) or not is_instance_valid(wheel.player) or wheel.menu_mode:
		return false
	if wheel.panel.is_visible_in_tree() or not wheel.enabled.button_pressed or not wheel.steering_from_wheel:
		return false
	var binding: Dictionary = wheel.bindings.get("steer",{})
	if not binding.has("positions") or wheel._device(binding) < 0:
		return false
	var car = wheel.player
	if get_tree().paused or not car.physics_ready or not car.driving_enabled or car.get_meta("retired",false):
		return false
	if car.player_state != null and car.player_state.pit_stall_state in [car.player_state.StallState.STOPPED,car.player_state.StallState.SERVICING]:
		return false
	return _window_has_focus()

func _window_has_focus() -> bool:
	return DisplayServer.window_is_focused()

func _native_window_handle() -> int:
	return DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)

func _device_info(device: int) -> Dictionary:
	return Input.get_joy_info(device)

func uses_native_input(binding: Dictionary) -> bool:
	if not active or native_input.is_empty():
		return false
	var device: int = wheel._device(binding)
	if device < 0:
		return false
	# Wheels are SDL joysticks, not remapped gamepads. Separate USB pedals
	# continue to use their own Godot bindings.
	var info := _device_info(device)
	if info.get("mapping_handled",false):
		return false
	for selected in device_list:
		if selected.guid == settings.device_guid:
			# SDL and Logitech's DirectInput driver give the G29 different names.
			# Match USB IDs so exclusive FFB acquisition keeps calibrated inputs.
			var vendor := int(info.get("vendor_id",0))
			var product := int(info.get("product_id",0))
			if vendor > 0 and product > 0 and vendor == int(selected.get("vendor_id",0)) and product == int(selected.get("product_id",0)):
				return true
			return selected.name == binding.get("name","") or selected.name == info.get("raw_name","")
	return false

func poll_inputs() -> bool:
	if not active:
		return true
	native_input = backend.input_state()
	if native_input.is_empty():
		_driver_failure()
		return false
	var buttons: PackedByteArray = native_input.buttons
	# Godot reports the first hat as D-pad buttons during assignment.
	# Preserve physical buttons sharing those indices, too.
	if native_input.has("pov"):
		if buttons.size() <= JOY_BUTTON_DPAD_RIGHT:
			buttons.resize(JOY_BUTTON_DPAD_RIGHT + 1)
		var angle: int = native_input.pov
		if angle >= 0:
			var direction := roundi(angle / 4500.0) % 8
			if direction in [7,0,1]: buttons[JOY_BUTTON_DPAD_UP] = 1
			if direction in [1,2,3]: buttons[JOY_BUTTON_DPAD_RIGHT] = 1
			if direction in [3,4,5]: buttons[JOY_BUTTON_DPAD_DOWN] = 1
			if direction in [5,6,7]: buttons[JOY_BUTTON_DPAD_LEFT] = 1
	if not previous_buttons.is_empty() and is_instance_valid(wheel.player):
		# Replay transitions before reconciling with the current snapshot.
		# A complete encoder pulse can fit between two polls.
		for transition: int in native_input.get("button_events", []):
			var index := transition & 0x7f
			if index >= previous_buttons.size():
				continue
			var pressed := transition >> 7
			if pressed and not previous_buttons[index]:
				for action in wheel.BUTTON_CONTROLS:
					var assigned: Dictionary = wheel.bindings.get(action,{})
					if assigned.get("button",-1) == index and uses_native_input(assigned):
						wheel.apply_button(action)
			previous_buttons[index] = pressed
		for control in wheel.BUTTON_CONTROLS:
			var binding: Dictionary = wheel.bindings.get(control,{})
			var button: int = binding.get("button",-1)
			if uses_native_input(binding) and button >= 0 and button < buttons.size() and button < previous_buttons.size():
				if buttons[button] and not previous_buttons[button]:
					wheel.apply_button(control)
	previous_buttons = buttons
	return true

static func aligning_force(forces: PackedVector2Array, slips: PackedFloat64Array, speed: float) -> float:
	if forces.size() < 2 or slips.size() < 2 or not is_finite(speed):
		return NAN
	var torque := 0.0
	for i in range(2):
		if not is_finite(forces[i].x) or not is_finite(forces[i].y) or not is_finite(slips[i]):
			return NAN
		# Provisional 10 mm mechanical + 70 mm pneumatic trail. Pneumatic
		# trail falls with slip, giving lightness as the front tyres slide.
		var trail := .01+.07/(1.0+pow(absf(slips[i])/.10,2))
		torque += forces[i].y*trail
	# Small scrub-radius contribution: uneven front braking tugs the wheel.
	torque += (forces[0].x-forces[1].x)*.012
	# Leave headroom for normal high-speed cornering. The original 400 Nm
	# reference clipped the Turn 2 recording before its grip-loss cue developed.
	# Device direction remains selectable because drivers can differ.
	return torque/RACK_REFERENCE_NM*smoothstep(0.5,3.0,speed)

func update_from_physics(delta: float, grounded: bool) -> void:
	last_sample_usec = Time.get_ticks_usec()
	if not can_drive() or not grounded or not is_finite(delta) or delta <= 0 or delta > .1:
		stop()
		return
	var sim = wheel.player.sim
	var steer_value: float = wheel.axis_value("steer")
	var force := aligning_force(sim.wheel_forces,sim.wheel_slip_angles,sim.u)
	if not is_finite(force) or not is_finite(steer_value):
		stop()
		message = "Force released: invalid physics sample"
		return
	var rate := (steer_value-previous_steering)/delta if steering_initialized else 0.0
	previous_steering = steer_value
	steering_initialized = true
	# Use actual calibrated wheel motion, not the simulated road-wheel angle.
	force += clampf(rate*.12,-.25,.25)*float(settings.damping)*smoothstep(.5,3.0,sim.u)
	raw_force = force
	sample_count += 1
	if absf(raw_force) >= 1.0:
		clipped_samples += 1
	target = clampf(force,-1,1)*float(settings.gain)*(-1.0 if settings.invert else 1.0)
	var blend := 1.0-exp(-delta/maxf(.001,float(settings.smoothing_ms)*.001))
	output = move_toward(output,lerpf(output,target,blend),float(settings.gain)*8.0*delta)
	elapsed += delta
	if elapsed+1e-8 < OUTPUT_PERIOD:
		return
	elapsed = fmod(elapsed,OUTPUT_PERIOD)
	if not active:
		var handle := _native_window_handle()
		active = backend.open_device(settings.device_guid,handle)
		message = backend.status()
		if not active:
			_driver_failure()
			return
	if not backend.set_force(output):
		_driver_failure()
	else:
		sent_updates += 1
		peak_output = maxf(peak_output,absf(output))
		last_sent_force = output
		last_sent_usec = Time.get_ticks_usec()

func telemetry_values() -> Array:
	var age_ms := (Time.get_ticks_usec()-last_sent_usec)/1000.0 if last_sent_usec > 0 else -1.0
	return [int(settings.enabled),int(active),int(faulted),settings.gain,raw_force,target,output,last_sent_force,age_ms,sent_updates,int(absf(raw_force) >= 1.0)]

func _driver_failure() -> void:
	last_driver_error = backend.status()
	message = last_driver_error
	stop()
	# Driver calls can block for hundreds of milliseconds. Retry only on an
	# explicit settings change/refresh, never repeatedly in the physics loop.
	faulted = true
	print("FFB DRIVER ERROR: ",last_driver_error," — refresh wheels in F10 to retry")

func reset_connection() -> void:
	stop()
	faulted = false

func stop() -> void:
	if active and backend != null:
		backend.close_device()
		last_sent_usec = Time.get_ticks_usec()
	active = false
	last_sent_force = 0.0
	raw_force = 0.0
	output = 0.0
	target = 0.0
	elapsed = 0.0
	steering_initialized = false
	native_input.clear()
	previous_buttons.clear()

func _process(_delta: float) -> void:
	# Runs even when the scene tree is paused. Native finite-duration effects
	# also expire within 100 ms if rendering or the entire process stalls.
	if active and (not can_drive() or Time.get_ticks_usec()-last_sample_usec > 100000):
		stop()
	if is_instance_valid(status_label):
		if broadcast_controls:
			status_label.text = message
			return
		var state := "Driver error — Refresh wheels to retry" if faulted else ("Active" if active else "Released")
		var clipped_percent := 100.0*clipped_samples/maxi(1,sample_count)
		status_label.text = "FFB %s — output %+.0f%%\n%d updates sent; peak %.0f%%; clipping %.1f%% of samples\n%s" % [state,output*100,sent_updates,peak_output*100,clipped_percent,message]
		if not last_driver_error.is_empty():
			status_label.text += "\nLast driver error: "+last_driver_error

func _exit_tree() -> void:
	stop()
