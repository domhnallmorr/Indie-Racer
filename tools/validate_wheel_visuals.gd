extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func check_rims(visuals: Node) -> void:
	var by_axle := {}
	var spoke_depth := {}
	for wheel in visuals.wheels:
		var tyre: MeshInstance3D = wheel.node
		var corner := String(tyre.name).trim_prefix("Wheel")
		var axle := "Front" if corner.begins_with("Front") else "Rear"
		var rim := tyre.get_node("RimAssembly" + corner) as MeshInstance3D
		assert(not tyre.has_node("InnerRim"), "The old solid cylinder would mask the dish")
		assert(rim.mesh.get_surface_count() == 1 and rim.get_active_material(0) == visuals.RIM_FINISH)
		if by_axle.has(axle):
			assert(by_axle[axle] == rim.mesh, "Left and right should share their geometry")
		by_axle[axle] = rim.mesh
		var outward := Vector3.LEFT if corner.ends_with("Left") else Vector3.RIGHT
		assert(rim.basis.y.is_equal_approx(outward))
		var arrays := rim.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		assert(arrays[Mesh.ARRAY_TEX_UV].size() == points.size(), "Missing metal finish")
		var outer := false
		var inner := false
		var face := -INF
		for p in points:
			var radius := Vector2(p.x, p.z).length()
			var depth := (rim.transform * p).dot(outward)
			if absf(radius - .206) < .003:
				outer = outer or absf(depth - .174) < .005
				inner = inner or absf(depth + .174) < .005
			if radius > .10 and radius < .14:
				face = maxf(face, depth)
		assert(outer and inner, corner + " barrel must reach both tyre beads")
		assert(face > 0 and face < .17, corner + " spokes must sit inside the lip")
		spoke_depth[axle] = face
	assert(spoke_depth.Front > spoke_depth.Rear + .04, "Rear wheels need the deeper dish")

func run() -> void:
	var car = load("res://content/vehicles/open_wheel/scenes/vehicle.tscn").instantiate()
	root.add_child(car)
	car.process_mode = Node.PROCESS_MODE_DISABLED
	var visuals = car.get_node("WheelVisuals")
	assert(visuals.wheels.size() == 4)
	check_rims(visuals)
	var shade: MeshInstance3D = car.get_node("Visual/WheelContactShade")
	assert(shade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert(is_equal_approx(shade.position.z, (visuals.wheels[0].node.position.z + visuals.wheels[2].node.position.z) * .5))
	for wheel in visuals.wheels:
		assert(wheel.node.has_node("FirestoneInner"))
		assert(wheel.node.has_node("FirestoneOuter"))
		assert(is_equal_approx(wheel.radius, .327))
	var first = visuals.wheels[0]
	var original: Transform3D = first.node.transform
	var front := first.node.get_node("RimAssemblyFrontLeft") as MeshInstance3D
	var hub := front.global_transform
	car.speed_mps = .327
	visuals._process(.5)
	assert(shade.basis.is_equal_approx(Basis.IDENTITY))
	assert(first.node.basis.is_equal_approx(original.basis * Basis(Vector3.RIGHT,-.5)))
	assert(first.node.position.is_equal_approx(original.origin))
	assert(front.global_position.is_equal_approx(hub.origin))
	assert(front.global_basis.is_equal_approx(Basis(Vector3.RIGHT, -.5) * hub.basis))
	car.speed_mps = 0
	var stopped: Basis = first.node.basis
	visuals._process(1)
	assert(first.node.basis.is_equal_approx(stopped))
	car.speed_mps = -.327
	visuals._process(.5)
	assert(first.node.basis.is_equal_approx(original.basis))
	visuals.advance_distance(TAU * .327)
	assert(first.node.basis.is_equal_approx(original.basis))
	print("WHEEL VISUALS PASSED: paired front and rear rims, bead fit, eight sidewalls, forward/reverse rotation, stationary stop and full revolution.")
	if DisplayServer.get_name() == "headless":
		quit()
		return
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("68737a")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = .65
	root.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40,-30,0)
	root.add_child(light)
	var camera := Camera3D.new()
	camera.near = .01
	root.add_child(camera)
	camera.make_current()
	camera.position = Vector3(-.22,.56,-1.7)
	camera.look_at(Vector3(-.715,.327,-1.343))
	await save_view("tyre_inner_firestone")
	camera.position = Vector3(-3.2,1.6,-4.0)
	camera.look_at(Vector3(0,.4,0))
	await save_view("tyre_branding_car")
	visuals.advance_distance(.327 * PI / 2)
	await save_view("tyre_branding_rotated")
	quit()

func save_view(label: String) -> void:
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://builds/" + label + ".png")
