extends SceneTree
## Focused Windows diagnostic: acquires one wheel, sends ONLY zero torque.
## Does not load player physics or read/change saved force-feedback settings.

func _initialize() -> void:
	Engine.physics_ticks_per_second = 120
	call_deferred("check_zero_output")

func check_zero_output() -> void:
	if DisplayServer.get_name() == "headless" or not ClassDB.class_exists("IndyForceFeedback"):
		push_error("Use a Windows game window with the force-feedback extension built")
		quit(1)
		return
	await create_timer(1).timeout
	var backend = ClassDB.instantiate("IndyForceFeedback")
	var devices: Array = backend.devices()
	print("FFB ZERO TEST DEVICES: ",devices)
	if devices.size() != 1:
		push_error("Connect exactly one FFB wheel for this diagnostic")
		quit(1)
		return
	for id in Input.get_connected_joypads():
		print("FFB ZERO TEST SDL: ",Input.get_joy_name(id)," ",Input.get_joy_info(id))
		print("FFB ZERO TEST SDL BEFORE ACQUIRE: ",PackedFloat32Array([Input.get_joy_axis(id,0),Input.get_joy_axis(id,1),Input.get_joy_axis(id,2),Input.get_joy_axis(id,3)]))
	var started := Time.get_ticks_usec()
	var opened: bool = backend.open_device(devices[0].guid,DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE))
	print("FFB ZERO TEST OPEN: ",opened," duration_us=",Time.get_ticks_usec()-started," ",backend.status())
	if not opened:
		backend.close_device()
		quit(1)
		return
	var max_poll_usec := 0
	var max_write_usec := 0
	var writes := 0
	var latest: Dictionary = {}
	for i in range(240):
		await physics_frame
		started = Time.get_ticks_usec()
		latest = backend.input_state()
		max_poll_usec = maxi(max_poll_usec,Time.get_ticks_usec()-started)
		if latest.is_empty():
			push_error(backend.status())
			backend.close_device()
			quit(1)
			return
		if i % 2 == 0:
			started = Time.get_ticks_usec()
			var accepted: bool = backend.set_force(0.0)
			max_write_usec = maxi(max_write_usec,Time.get_ticks_usec()-started)
			if not accepted:
				push_error(backend.status())
				backend.close_device()
				quit(1)
				return
			writes += 1
	print("FFB ZERO TEST INPUT: ",latest)
	backend.close_device()
	print("FFB ZERO TEST PASSED: 240 polls, ",writes," zero writes; max_poll_us=",max_poll_usec," max_write_us=",max_write_usec)
	quit()
