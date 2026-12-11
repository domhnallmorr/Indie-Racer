extends Node3D
## Exterior steering wheel and fixed grip poses on the IR-05.
const WHEEL_PREFIX := "SteeringWheelDashboard_"
# The imported wheel and the stationary cowl share the same name prefix.
const FIXED_COWL := &"SteeringWheelDashboard_054"
const STEERING_RATIO := 20.0
const MAX_ROTATION := PI * 75.0 / 180.0
const RESPONSE := 18.0
const BAKED_ARMS := [&"DriverSuit_010", &"DriverSuit_009"]
const CUFFS: Array[Vector3] = [Vector3(-0.153, -0.029, 0.055), Vector3(0.153, -0.029, 0.055)]
const ArmRig = preload("res://game/vehicle/ai_steering_arms.gd")

static var wheel_mesh: ArrayMesh
static var glove_mesh: ArrayMesh
var vehicle: CharacterBody3D
var arm_rig: ArmRig

func install(car: CharacterBody3D, visual: Node3D) -> bool:
	var parts: Array[Node] = visual.find_children(WHEEL_PREFIX + "*", "MeshInstance3D", true, false)
	if parts.size() < 2:
		return false
	var baked_arms: Array[MeshInstance3D] = []
	for arm_name in BAKED_ARMS:
		var baked_arm := visual.find_child(arm_name, true, false) as MeshInstance3D
		if baked_arm == null:
			return false
		baked_arms.append(baked_arm)
	vehicle = car
	name = "SteeringWheelPivot"
	position = visual.get_meta("steering_wheel_pivot")
	visual.add_child(self)
	if wheel_mesh == null:
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part: MeshInstance3D in parts:
			if part.name == FIXED_COWL:
				continue
			builder.set_material(part.get_active_material(0))
			builder.append_from(part.mesh, 0, global_transform.affine_inverse() * part.global_transform)
		wheel_mesh = builder.commit()
	_add_mesh(&"SteeringWheel", wheel_mesh)
	_add_mesh(&"DriverGloves", shared_glove_mesh())
	for part: MeshInstance3D in parts:
		if part.name != FIXED_COWL:
			part.free()
	_install_sleeves(baked_arms)
	return true

func _process(delta: float) -> void:
	var road_angle: float = vehicle.visual_steering_angle()
	var target := clampf(road_angle * STEERING_RATIO, -MAX_ROTATION, MAX_ROTATION)
	var angle := lerpf(rotation.z, target, 1.0 - exp(-RESPONSE * delta))
	if absf(rotation.z - angle) > 0.0001:
		rotation.z = angle
		_pose_sleeves()

func _add_mesh(mesh_name: StringName, mesh: Mesh) -> void:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = mesh
	add_child(instance)

func _install_sleeves(baked_arms: Array[MeshInstance3D]) -> void:
	arm_rig = ArmRig.new()
	add_child(arm_rig)
	arm_rig.install(baked_arms[0].get_active_material(0))
	for baked_arm in baked_arms:
		baked_arm.free()
	_pose_sleeves()

func _pose_sleeves() -> void:
	arm_rig.pose(CUFFS, transform.affine_inverse())

static func shared_glove_mesh() -> ArrayMesh:
	if glove_mesh == null:
		glove_mesh = _build_gloves()
	return glove_mesh

static func _build_gloves() -> ArrayMesh:
	var fabric := StandardMaterial3D.new()
	fabric.albedo_color = Color(0.74, 0.75, 0.72)
	fabric.roughness = 0.9
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color(0.08, 0.09, 0.10)
	grip.roughness = 0.92
	var shape := SphereMesh.new()
	shape.radial_segments = 12
	shape.rings = 6
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(fabric)
	for side in [-1.0, 1.0]:
		_glove_piece(builder, shape, Vector3(side * 0.144, -0.003, 0.021),
			Vector3(0.054, 0.086, 0.042), Vector3(0.0, side * -0.25, side * -0.10))
		_glove_piece(builder, shape, Vector3(side * 0.121, 0.021, 0.017),
			Vector3(0.024, 0.042, 0.026), Vector3(0.0, side * 0.3, side * 0.52))
	var mesh := builder.commit()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(grip)
	for side in [-1.0, 1.0]:
		_glove_piece(builder, shape, Vector3(side * 0.153, -0.029, 0.046),
			Vector3(0.053, 0.050, 0.048), Vector3(-0.57, side * 0.25, 0.0))
		for finger in range(4):
			_glove_piece(builder, shape, Vector3(side * 0.144, 0.023 - finger * 0.015, -0.003),
				Vector3(0.048 - finger * 0.003, 0.017, 0.033), Vector3(0.0, side * -0.62, 0.0))
	return builder.commit(mesh)

static func _glove_piece(builder: SurfaceTool, shape: SphereMesh, center: Vector3,
		size: Vector3, angles: Vector3) -> void:
	var transform := Transform3D(Basis.from_euler(angles) * Basis.from_scale(size), center)
	builder.append_from(shape, 0, transform)
