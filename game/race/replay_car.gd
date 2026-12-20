extends RefCounted
## Only presentation nodes are ever written to. The live car, its controller,
## tyre rotation accumulators and timing entry stay at the pause instant.
const Steering = preload("res://game/vehicle/ai_steering_visual.gd")
const VISIBLE := 1
const WING := 2
const MAX_STEP_M := 8.0

var car: Node3D
var title: String
var entry: Dictionary
var visual: Node3D
var smoothing: Node3D
var pivot: Steering
var wheels: Array[Dictionary] = []
var wing: Array[Node3D] = []
var suspension: Node3D
var saved: Array[Dictionary] = []
var distance := 0.0

# Packed, fixed-size channels. Only the player's car needs sprung-body data.
var positions := PackedVector3Array()
var rotations := PackedVector4Array()
var speeds := PackedFloat32Array()
var steering := PackedFloat32Array()
var travel := PackedFloat32Array()
var laps := PackedInt32Array()
var flags := PackedByteArray()
var body_positions := PackedVector3Array()
var body_rotations := PackedVector4Array()
var wheel_heights := PackedVector4Array()
var pose := Transform3D.IDENTITY
var speed := 0.0
var steer := 0.0
var lap := 0

func _init(vehicle: Node3D, timing: Dictionary, capacity: int) -> void:
	car = vehicle
	entry = timing
	title = entry.get("name", "Pace car")
	positions.resize(capacity)
	rotations.resize(capacity)
	speeds.resize(capacity)
	steering.resize(capacity)
	travel.resize(capacity)
	laps.resize(capacity)
	flags.resize(capacity)
	if entry.is_empty():
		visual = car.model
		return
	visual = car.get_node("Visual")
	smoothing = visual.get_node_or_null("SmoothedMotion")
	pivot = visual.find_child("SteeringWheelPivot", true, false) as Steering
	wheels = car.get_node("WheelVisuals").wheels
	if car.human_controlled:
		wing = car.front_wing_meshes
		suspension = car.suspension_visual
		if suspension != null:
			body_positions.resize(capacity)
			body_rotations.resize(capacity)
			wheel_heights.resize(capacity)

static func _rotation(basis: Basis) -> Vector4:
	var q := basis.get_rotation_quaternion()
	return Vector4(q.x, q.y, q.z, q.w)

static func _basis(a: Vector4, b: Vector4, weight: float) -> Basis:
	return Basis(Quaternion(a.x, a.y, a.z, a.w).slerp(Quaternion(b.x, b.y, b.z, b.w), weight))

func capture(slot: int, dt: float) -> void:
	var transform := visual.global_transform
	positions[slot] = transform.origin
	rotations[slot] = _rotation(transform.basis)
	speeds[slot] = car.speed_mps
	flags[slot] = VISIBLE if visual.is_visible_in_tree() else 0
	if entry.is_empty():
		return
	# Unwrapped distance keeps the wheels rolling in the right direction
	# even when a tyre turns more than once between two samples.
	distance += speeds[slot] * dt
	travel[slot] = distance
	steering[slot] = car.visual_steering_angle()
	laps[slot] = entry.laps + int(entry.armed and not entry.has("checkered_time"))
	if not wing.is_empty() and wing[0].visible:
		flags[slot] |= WING
	if suspension != null:
		body_positions[slot] = suspension.position
		body_rotations[slot] = _rotation(suspension.basis)
		var heights := Vector4.ZERO
		for i in wheels.size():
			heights[i] = wheels[i].node.position.y
		wheel_heights[slot] = heights

func _save(node: Node3D) -> void:
	saved.append({"node": node, "transform": node.transform, "visible": node.visible})

func save_visuals() -> void:
	_save(visual)
	if smoothing != null:
		_save(smoothing)
		smoothing.transform = Transform3D.IDENTITY
	if suspension != null:
		_save(suspension)
	if pivot != null:
		_save(pivot)
		pivot.show()
	for wheel in wheels:
		_save(wheel.node)
	for mesh in wing:
		_save(mesh)

func restore_visuals() -> void:
	for state in saved:
		state.node.transform = state.transform
		state.node.visible = state.visible
	saved.clear()
	if pivot != null:
		pivot._pose_sleeves()

func present(a: int, b: int, weight: float) -> void:
	# A reset to the pits or a recovery is a cut, never a high-speed flyover.
	if positions[a].distance_squared_to(positions[b]) > MAX_STEP_M * MAX_STEP_M or (flags[a] & VISIBLE) != (flags[b] & VISIBLE):
		weight = 0.0
	pose = Transform3D(_basis(rotations[a], rotations[b], weight), positions[a].lerp(positions[b], weight))
	speed = lerpf(speeds[a], speeds[b], weight)
	steer = lerpf(steering[a], steering[b], weight)
	lap = laps[a]
	visual.visible = (flags[a] & VISIBLE) != 0
	visual.global_transform = pose
	if entry.is_empty():
		return
	for mesh in wing:
		mesh.visible = (flags[a] & WING) != 0
	if suspension != null:
		suspension.transform = Transform3D(_basis(body_rotations[a], body_rotations[b], weight),
			body_positions[a].lerp(body_positions[b], weight))
	if pivot != null:
		pivot.rotation.z = clampf(steer * Steering.STEERING_RATIO, -Steering.MAX_ROTATION, Steering.MAX_ROTATION)
		pivot._pose_sleeves()
	var metres := lerpf(travel[a], travel[b], weight)
	for i in wheels.size():
		var wheel := wheels[i]
		wheel.node.basis = wheel.basis * Basis(Vector3.RIGHT, -metres / wheel.radius)
		if suspension != null:
			wheel.node.position.y = lerpf(wheel_heights[a][i], wheel_heights[b][i], weight)
