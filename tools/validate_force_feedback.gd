extends SceneTree
const Feedback = preload("res://game/input/force_feedback.gd")
const Wheel = preload("res://game/input/wheel_input.gd")

class FakeBackend extends RefCounted:
	var forces: Array[float] = []
	var closes := 0
	var opens := 0
	var fail_update := false
	var fail_poll := false
	var fail_open := false
	var axes := PackedFloat32Array([0,1,1])
	var buttons := PackedByteArray([0,0])
	var pov := -1
	var events := PackedByteArray()
	func open_device(_guid: String, _window: int) -> bool:
		opens += 1
		return not fail_open
	func set_force(value: float) -> bool:
		forces.append(value)
		return not fail_update
	func close_device() -> void:
		closes += 1
	func status() -> String:
		return "mock wheel"
	func input_state() -> Dictionary:
		var pending := events
		events = PackedByteArray()
		return {} if fail_poll else {"axes":axes,"buttons":buttons.duplicate(),"pov":pov,"button_events":pending}

class TestFeedback extends Feedback:
	var focused := true
	func _initialize_backend() -> void:
		backend = FakeBackend.new()
	func _window_has_focus() -> bool:
		return focused
	func _native_window_handle() -> int:
		return 1
	func _device_info(device: int) -> Dictionary:
		return {"raw_name":"mock wheel" if device == 0 else "separate USB pedals","vendor_id":1133 if device == 0 else 1234,"product_id":49743 if device == 0 else 5678}

class TestWheel extends Wheel:
	var actions: Array[String] = []
	func apply_button(control: String) -> void:
		actions.append(control)
		super.apply_button(control)
	var connected := true
	var axis := 0.0
	var native_axes := false
	func _ready() -> void:
		panel = PanelContainer.new()
		enabled = CheckButton.new()
		add_child(panel)
		add_child(enabled)
		panel.hide()
		enabled.button_pressed = true
		bindings.steer = {"positions":[-1.0,0.0,1.0],"name":"mock wheel","axis":0}
		steering_from_wheel = true
	func _device(binding: Dictionary) -> int:
		return (1 if binding.get("name","") == "separate USB pedals" else 0) if connected else -1
	func axis_value(control: String) -> float:
		return super.axis_value(control) if native_axes else axis

func _initialize() -> void:
	var forces := PackedVector2Array([Vector2(0,1800),Vector2(0,2400)])
	var slips := PackedFloat64Array([.03,.04])
	var left := Feedback.aligning_force(forces,slips,40)
	assert(left > 0,"Left tyre force must resist left steering")
	assert(is_equal_approx(Feedback.aligning_force(PackedVector2Array([-forces[0],-forces[1]]),PackedFloat64Array([-.03,-.04]),40),-left),"Mirrored corners give mirrored torque")
	assert(Feedback.aligning_force(forces,PackedFloat64Array([.4,.4]),40) < left*.3,"Sliding front tyres lose pneumatic trail")
	assert(Feedback.aligning_force(forces,slips,0) == 0,"No stationary spring")
	assert(Feedback.aligning_force(forces,slips,-10) == 0,"Initial model releases while reversing")
	assert(is_nan(Feedback.aligning_force(PackedVector2Array(),slips,40)),"Missing forces fail closed")
	assert(is_nan(Feedback.aligning_force(forces,PackedFloat64Array([NAN,0]),40)),"Invalid slip fails closed")
	call_deferred("check_lifecycle")

func tick(feedback: TestFeedback, count := 1) -> void:
	for i in range(count):
		feedback.update_from_physics(1.0/120.0,true)

func check_lifecycle() -> void:
	var scene = load("res://game/main/main.tscn").instantiate()
	scene.ai_enabled = false
	root.add_child(scene)
	await process_frame
	scene.set_physics_process(false)
	scene.player.set_physics_process(false)
	var car = scene.player
	var fake := TestWheel.new()
	fake.player = car
	root.add_child(fake)
	var feedback := TestFeedback.new()
	feedback.save_path = "res://tmp/force_feedback/test_settings.cfg"
	feedback.wheel = fake
	root.add_child(feedback)
	fake.force_feedback = feedback
	feedback.settings.enabled = true
	feedback.settings.device_guid = "mock-guid"
	feedback.settings.gain = .20
	feedback.settings.damping = .10
	feedback.settings.invert = false
	feedback.device_list = [{"guid":"mock-guid","name":"mock wheel"}]
	car.driving_enabled = true
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	car.sim.u = 40
	car.sim.wheel_forces = PackedVector2Array([Vector2(0,10000),Vector2(0,10000),Vector2.ZERO,Vector2.ZERO])
	car.sim.wheel_slip_angles.fill(.03)
	assert(feedback.can_drive())
	tick(feedback)
	assert(feedback.backend.forces.is_empty(),"Output waits for the 60 Hz interval")
	tick(feedback,119)
	assert(feedback.backend.forces.size() == 60,"120 Hz physics produces 60 Hz output")
	assert(feedback.output > 0 and feedback.output <= .20,"Strength caps full output")
	# While acquired, read steering/pedals/paddles from the same DirectInput
	# device without changing the existing SDL-order calibration.
	assert(feedback.poll_inputs())
	fake.native_axes = true
	feedback.backend.axes[0] = -.5
	feedback.backend.axes[1] = -1
	fake.bindings.throttle = {"name":"mock wheel","axis":1,"positions":[1.0,-1.0]}
	fake.bindings.shift_up = {"name":"mock wheel","button":0}
	assert(feedback.poll_inputs())
	assert(fake.axis_value("steer") > .45 and fake.axis_value("throttle") == 1,"Native samples retain steering direction and inverted pedal calibration")
	assert(not feedback.uses_native_input({"name":"separate USB pedals"}),"Separate pedal devices stay on Godot input")
	car.sim.gear = 1
	car.sim.shift_remaining = 0
	feedback.backend.buttons[0] = 1
	assert(feedback.poll_inputs() and car.sim.gear == 2,"Native paddle rising edge shifts once")
	car.sim.shift_remaining = 0
	feedback.poll_inputs()
	assert(car.sim.gear == 2,"Held paddle cannot repeat a shift")
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = 0
	event.pressed = true
	fake._input(event)
	assert(car.sim.gear == 2,"SDL paddle event cannot duplicate native shift")
	var black_box = scene.get_node("HUD/BlackBox")
	black_box.select_page(0)
	fake.bindings.screen_next = {"name":"mock wheel","button":1}
	feedback.backend.buttons[1] = 1
	feedback.poll_inputs()
	assert(black_box.active_page == 1,"Native wheel button selects next screen")
	feedback.poll_inputs()
	assert(black_box.active_page == 1,"Held native screen button cannot cycle repeatedly")
	event.button_index = 1
	fake._input(event)
	assert(black_box.active_page == 1,"SDL cannot duplicate native screen navigation")
	fake.bindings.screen_up = {"name":"mock wheel","button":11}
	fake.bindings.screen_down = {"name":"mock wheel","button":12}
	fake.actions.clear()
	for angle in [0,0,-1,18000,18000,-1]:
		feedback.backend.pov = angle
		feedback.poll_inputs()
	assert(fake.actions == ["screen_up","screen_down"],"G29 D-pad scrolls once per press")
	feedback.backend.buttons.resize(25)
	feedback.poll_inputs()
	fake.bindings.fuel_richer = {"name":"mock wheel","button":21}
	fake.bindings.fuel_leaner = {"name":"mock wheel","button":22}
	fake.actions.clear()
	feedback.backend.events = PackedByteArray([128+22,22,128+22,22,128+21])
	feedback.backend.buttons[21] = 1
	feedback.poll_inputs()
	feedback.poll_inputs()
	assert(fake.actions == ["fuel_leaner","fuel_leaner","fuel_richer"],"Short rotary pulses survive polling and held buttons never double-fire")
	assert(black_box.active_page == black_box.Page.FUEL,"Mix adjustments bring up the fuel screen")
	feedback.backend.buttons[1] = 0
	feedback.poll_inputs()
	feedback.backend.buttons[1] = 1
	feedback.poll_inputs()
	assert(black_box.active_page == black_box.Page.TYRES,"Repressing native screen button advances from fuel to tyres")
	var rates = car.sim.suspension.rate_model
	assert(rates.set_icr2_setup([1,1],rates.shock_settings,rates.camber_deg))
	fake.bindings.erase("screen_next")
	fake.bindings.rear_bar_stiffer = {"name":"mock wheel","button":1}
	feedback.backend.buttons[1] = 0
	feedback.poll_inputs()
	feedback.backend.buttons[1] = 1
	feedback.poll_inputs()
	assert(is_equal_approx(rates.bar_scales[1],1.05),"Native wheel press stiffens the rear bar")
	feedback.poll_inputs()
	fake._input(event)
	assert(is_equal_approx(rates.bar_scales[1],1.05),"Held native bar button and duplicate Godot event do not repeat the adjustment")
	feedback.device_list[0] = {"guid":"mock-guid","name":"Logitech G HUB alias","vendor_id":1133,"product_id":49743}
	assert(feedback.uses_native_input(fake.bindings.steer),"USB IDs match despite SDL/DirectInput name differences")
	assert(not feedback.uses_native_input({"name":"separate USB pedals"}),"USB IDs do not capture separate pedals")
	feedback.backend.fail_poll = true
	assert(not feedback.poll_inputs() and not feedback.active,"Input failure releases force and rejects stale controls")
	feedback.backend.fail_poll = false
	feedback.reset_connection()
	fake.native_axes = false
	feedback.stop()
	feedback.settings.invert = true
	tick(feedback,120)
	assert(feedback.output < 0 and feedback.output >= -.20,"Invert reverses force inside the strength cap")
	feedback.settings.invert = false
	car.sim.wheel_forces.fill(Vector2.ZERO)
	feedback.stop()
	tick(feedback,2)
	fake.axis = .1
	tick(feedback,2)
	assert(feedback.output > 0,"Damping opposes wheel movement toward left")
	for reason in ["menu","setup","disconnect","focus","service","pause","retirement","disabled","zero_gain"]:
		fake.axis = 0
		car.sim.wheel_forces[0] = Vector2(0,1800)
		tick(feedback,2)
		assert(feedback.active)
		match reason:
			"menu": car.driving_enabled = false
			"setup": fake.panel.show()
			"disconnect": fake.connected = false
			"focus": feedback.focused = false
			"service": car.player_state.pit_stall_state = car.player_state.StallState.SERVICING
			"pause": paused = true
			"retirement": car.set_meta("retired",true)
			"disabled": feedback.settings.enabled = false
			"zero_gain": feedback.settings.gain = 0
		feedback._process(0)
		assert(not feedback.active and feedback.output == 0,"Release on "+reason)
		car.driving_enabled = true
		fake.panel.hide()
		fake.connected = true
		feedback.focused = true
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		paused = false
		car.set_meta("retired",false)
		feedback.settings.enabled = true
		feedback.settings.gain = .20
	tick(feedback,2)
	feedback.last_sample_usec = Time.get_ticks_usec()-110000
	feedback._process(0)
	assert(not feedback.active,"Release on missing physics updates")
	tick(feedback,2)
	feedback.update_from_physics(1.0/120,false)
	assert(not feedback.active,"Release when airborne")
	tick(feedback,2)
	car.sim.wheel_slip_angles[0] = NAN
	tick(feedback)
	assert(not feedback.active,"Invalid live sample releases immediately")
	car.sim.wheel_slip_angles[0] = .03
	feedback.backend.fail_update = true
	tick(feedback,2)
	assert(not feedback.active and feedback.faulted,"Device failure releases and latches")
	var opens_after_failure: int = feedback.backend.opens
	tick(feedback,1200)
	assert(feedback.backend.opens == opens_after_failure,"Failed output never retries in the driving loop")
	feedback.backend.fail_update = false
	feedback.backend.fail_open = true
	feedback.reset_connection()
	tick(feedback,2)
	assert(feedback.faulted,"Failed acquisition latches until explicit retry")
	opens_after_failure = feedback.backend.opens
	tick(feedback,1200)
	assert(feedback.backend.opens == opens_after_failure,"Failed acquisition never retries in the driving loop")
	feedback.backend.fail_open = false
	feedback.reset_connection()
	tick(feedback,2)
	assert(feedback.active,"Explicit refresh permits recovery")
	var original = car.wheel_input
	car.wheel_input = fake
	car.reset_dynamics()
	assert(not feedback.active,"Pit reset releases force before dynamics reset")
	car.wheel_input = original
	# Saving FFB preserves existing calibrated wheel controls in the same file.
	DirAccess.make_dir_recursive_absolute("res://tmp/force_feedback")
	var saved := ConfigFile.new()
	saved.set_value("wheel","bindings",{"steer":{"name":"keep calibration"}})
	saved.save(feedback.save_path)
	feedback._save()
	saved.load(feedback.save_path)
	assert(saved.get_value("wheel","bindings").steer.name == "keep calibration")
	assert(saved.get_value("force_feedback","gain") == .20)
	assert(check_turn2_replay(feedback,car),"Turn 2 replay must complete all checks")
	# Native class loading is checked without enumerating or acquiring hardware.
	var error := GDExtensionManager.load_extension(Feedback.EXTENSION_PATH)
	assert(error in [GDExtensionManager.LOAD_STATUS_OK,GDExtensionManager.LOAD_STATUS_ALREADY_LOADED])
	var native = ClassDB.instantiate("IndyForceFeedback")
	assert(not native.set_force(.1),"Unopened backend cannot send torque")
	native.close_device()
	assert(native.input_state().is_empty(),"Unopened backend cannot provide stale inputs")
	feedback.free()
	fake.free()
	scene.free()
	print("FORCE FEEDBACK VALIDATION PASSED: force direction, slip, damping, gain, 60 Hz, lifecycle release, native axes/pedals/paddles, persistence, native load, recorded Turn 2 headroom and cue timing")
	quit()

func check_turn2_replay(feedback: TestFeedback, car: Node) -> bool:
	feedback.reset_connection()
	feedback.settings.gain = 1.0
	feedback.settings.invert = false
	feedback.settings.damping = .10
	feedback.settings.smoothing_ms = 20.0
	feedback.sample_count = 0
	feedback.clipped_samples = 0
	var file := FileAccess.open("res://tools/fixtures/force_feedback_turn2.csv",FileAccess.READ)
	var header := file.get_csv_line()
	var early := NAN
	var late := NAN
	var raw_history: Array[float] = []
	var sent_history: Array[float] = []
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() != header.size():
			continue
		var rear_slip := absf(float(row[header.find("rear_slip_deg")]))
		car.sim.u = float(row[header.find("u_mps")])
		feedback.wheel.axis = float(row[header.find("steering_input")])
		for i in range(2):
			var corner := "fl" if i == 0 else "fr"
			car.sim.wheel_forces[i] = Vector2(float(row[header.find(corner+"_fx_n")]),float(row[header.find(corner+"_fy_n")]))
			car.sim.wheel_slip_angles[i] = deg_to_rad(float(row[header.find(corner+"_slip_deg")]))
		feedback.update_from_physics(float(row[header.find("dt_s")]),true)
		raw_history.append(feedback.raw_force)
		sent_history.append(feedback.last_sent_force)
		if rear_slip >= 4.5 and is_nan(early):
			early = feedback.last_sent_force
			assert(feedback.raw_force*2 > 1.0,"Old 400 Nm reference masked early grip loss through clipping")
		if rear_slip >= 6.5 and is_nan(late):
			late = feedback.last_sent_force
			assert(feedback.raw_force*2 > 1.0,"Old reference still clipped while rear slip grew")
	assert(is_finite(early) and is_finite(late) and early-late > .07,"Wheel torque falls perceptibly before rear slip reaches 6.5 degrees")
	assert(feedback.clipped_samples == 0,"Recorded corner and spin leave output headroom at full strength")
	# Fit the lag over the full recorded signal, excluding initial acquisition.
	# Individual threshold crossings are unreliable because wheel motion makes
	# damping oscillate around the threshold during this countersteering event.
	var best_lag := 0
	var best_error := INF
	for lag in range(13):
		var error := 0.0
		for i in range(36,raw_history.size()):
			error += pow(sent_history[i]-raw_history[i-lag],2)
		if error < best_error:
			best_error = error
			best_lag = lag
	assert(best_lag <= 6,"Filtered 60 Hz commands track the recorded force with no more than 50 ms lag")
	print("TURN 2 REPLAY: force at rear slip 4.5/6.5 deg: ",early," / ",late,"; fitted software lag_ms=",best_lag*1000.0/120.0)
	feedback.stop()
	var diagnostic := feedback.telemetry_values()
	assert(diagnostic.size() == 11 and diagnostic[1] == 0 and diagnostic[4] == 0 and diagnostic[7] == 0,"Released telemetry clears commanded force")
	return true
