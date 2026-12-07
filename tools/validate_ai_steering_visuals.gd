extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	for reference_ai in [true, false]:
		var roster := "icr2_test" if reference_ai else "default"
		root.set_meta("roster_selection", {
			"file": "res://content/rosters/%s/manifest.json" % roster,
			"seed": 1234, "ai_telemetry": false, "player_telemetry": false
		})
		var main = load("res://game/main/main.tscn").instantiate()
		if not reference_ai:
			main.batch_ai_visuals = false
		root.add_child(main)
		if not main.ai_cars.is_empty():
			main.ai_cars[0].disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		main.process_mode = Node.PROCESS_MODE_DISABLED
		await physics_frame
		check(not main.ai_cars.is_empty(), roster + ": no AI cars spawned")
		check(main.player.find_child("SteeringWheelPivot", true, false) == null,
			roster + ": AI steering visuals installed on the player")
		if not main.ai_cars.is_empty():
			validate_car(main.ai_cars[0], roster, reference_ai)
		main.free()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("AI STEERING VISUALS PASSED: both controllers, fixed grips, elbows, batching and centering.")
	quit(0 if failures.is_empty() else 1)

func validate_car(car: Node3D, roster: String, reference_ai: bool) -> void:
	var pivot := car.find_child("SteeringWheelPivot", true, false) as Node3D
	check(pivot != null, roster + ": missing steering pivot")
	if pivot == null:
		return
	var wheel := pivot.get_node("SteeringWheel") as MeshInstance3D
	var gloves := pivot.get_node("DriverGloves") as MeshInstance3D
	check(wheel.is_visible_in_tree() and gloves.is_visible_in_tree() and wheel.layers != 0 and gloves.layers != 0,
		roster + ": animated meshes were hidden")
	var grip_pose := wheel.global_transform.affine_inverse() * gloves.global_transform
	var cowl := car.find_child("SteeringWheelDashboard_054", true, false) as Node3D
	check(cowl != null and not pivot.is_ancestor_of(cowl), roster + ": fixed cockpit cowl moved to steering pivot")
	check(car.find_child("DriverSuit_009", true, false) == null
		and car.find_child("DriverSuit_010", true, false) == null,
		roster + ": the original baked hands are still present")
	var rig: Skeleton3D = pivot.arm_rig
	var sleeves := rig.get_node("DriverSleeves") as MeshInstance3D
	check(sleeves.is_visible_in_tree() and sleeves.layers != 0 and sleeves.skin.get_bind_count() == 4,
		roster + ": skinned sleeves are unavailable")
	var center_elbows: Array[Vector3] = []
	for side in range(2):
		center_elbows.append(pivot.transform * rig.get_bone_pose_position(side * 2 + 1))
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	if reference_ai:
		# A broad oval corner needs only about one degree at the road wheels.
		car.reference_step(1.0 / 60.0, 10.0, 0.006)
		pivot._process(0.25)
		check(rad_to_deg(pivot.rotation.z) > 17.0, roster + ": oval steering is barely visible")
	for direction in [1.0, -1.0]:
		if reference_ai:
			car.reference_step(1.0 / 60.0, 10.0, direction * 0.08)
		else:
			car.sim.steer = 0.0
			for step in range(12):
				car.drive_step(1.0 / 60.0, 0.0, 0.0, direction)
		pivot._process(0.25)
		check(pivot.rotation.z * direction > 0.04, roster + ": wheel failed to follow steering direction")
		check((wheel.global_transform.affine_inverse() * gloves.global_transform).is_equal_approx(grip_pose),
			roster + ": gloves slipped on the wheel")
		for side in range(2):
			var upper := rig.get_bone_pose(side * 2)
			var forearm := rig.get_bone_pose(side * 2 + 1)
			var wrist: Vector3 = forearm * (Vector3.UP * pivot.ArmRig.FOREARM_LENGTH)
			check(wrist.is_equal_approx(pivot.CUFFS[side]), roster + ": sleeve detached from its glove")
			var elbow: Vector3 = upper * (Vector3.UP * pivot.ArmRig.UPPER_ARM_LENGTH)
			check(elbow.is_equal_approx(forearm.origin), roster + ": upper arm detached from the forearm")
			check((pivot.transform * upper.origin).is_equal_approx(pivot.ArmRig.SHOULDERS[side]),
				roster + ": shoulder shifted with the wheel")
			check((pivot.transform * elbow).distance_to(center_elbows[side]) > 0.02,
				roster + ": elbow did not move with steering")
	car.reset_dynamics()
	pivot._process(1.0)
	check(absf(pivot.rotation.z) < 0.0001, roster + ": wheel failed to center after reset")
