extends Node3D
## Steering wheel for the roll-hoop camera on the player car.
const WHEEL = preload("res://content/vehicles/open_wheel/models/cockpit_steering_wheel.glb")
const SteeringVisual = preload("res://game/vehicle/ai_steering_visual.gd")
const ArmRig = preload("res://game/vehicle/ai_steering_arms.gd")
const INSTRUMENT_LAYER := 1 << 5
const EXTERIOR_DASH_LAYER := 1 << 6
const MAX_ROTATION := deg_to_rad(100.0)
const STEERING_RATIO := 15.0
const STEERING_RESPONSE := 24.0

var wheel: Node3D
var _player: Node3D
var _arms: ArmRig
var _cuffs: Array[Vector3] = []

func install(player: Node3D) -> void:
	_player = player
	var visual := player.get_node("Visual") as Node3D
	name = "OnboardInstruments"
	hide()
	visual.add_child(self)
	for part in visual.find_children("SteeringWheelDashboard_*", "MeshInstance3D", true, false):
		part.layers = EXTERIOR_DASH_LAYER

	var wheel_assembly := WHEEL.instantiate() as Node3D
	wheel_assembly.position = visual.get_meta("steering_wheel_pivot") + Vector3(0, .004, .064)
	wheel_assembly.rotation_degrees.x = -10.0
	add_child(wheel_assembly)
	wheel = wheel_assembly.get_node("SteeringWheelPivot")
	for part in wheel_assembly.find_children("*", "MeshInstance3D", true, false):
		part.layers = INSTRUMENT_LAYER
	_install_hands(visual)

func _install_hands(visual: Node3D) -> void:
	var baked_arms: Array[MeshInstance3D] = []
	for part_name in SteeringVisual.BAKED_ARMS:
		var part := visual.find_child(part_name, true, false) as MeshInstance3D
		if part == null:
			return
		baked_arms.append(part)
	for part in baked_arms:
		part.layers = EXTERIOR_DASH_LAYER

	var gloves := MeshInstance3D.new()
	gloves.name = "DriverGloves"
	gloves.mesh = SteeringVisual.shared_glove_mesh()
	gloves.scale = Vector3(.73, .90, .82)
	gloves.position.z = -.016
	gloves.layers = INSTRUMENT_LAYER
	wheel.add_child(gloves)
	for cuff in SteeringVisual.CUFFS:
		_cuffs.append(gloves.transform * cuff)
	_arms = ArmRig.new()
	wheel.add_child(_arms)
	_arms.install(baked_arms[0].get_active_material(0))
	(_arms.get_node("DriverSleeves") as MeshInstance3D).layers = INSTRUMENT_LAYER

func update_view(enabled: bool, delta: float) -> void:
	if not enabled:
		hide()
		return
	var angle := _angle()
	if visible:
		angle = lerpf(wheel.rotation.z, angle, 1.0 - exp(-STEERING_RESPONSE * delta))
	wheel.rotation.z = angle
	if _arms != null:
		var visual_to_wheel := (wheel.get_parent_node_3d().transform * wheel.transform).affine_inverse()
		_arms.pose(_cuffs, visual_to_wheel)
	show()

func _angle() -> float:
	var lock := deg_to_rad(_player.sim.assisted_steering_lock_deg)
	var ratio := MAX_ROTATION / maxf(lock, MAX_ROTATION / STEERING_RATIO)
	return clampf(_player.visual_steering_angle() * ratio, -MAX_ROTATION, MAX_ROTATION)
