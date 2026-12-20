extends Node3D
## One camera-owned interior. The inverse mount keeps it in the followed
## chassis frame, including the AI's between-tick presentation correction.
const INTERIOR = preload("res://content/vehicles/open_wheel/models/cockpit_steering_wheel.glb")
const SteeringVisual = preload("res://game/vehicle/ai_steering_visual.gd")
const ArmRig = preload("res://game/vehicle/ai_steering_arms.gd")
const INSTRUMENT_LAYER := 1 << 5
const EXTERIOR_DASH_LAYER := 1 << 6
const MAX_ROTATION := deg_to_rad(100.0)
const STEERING_RATIO := 15.0
const STEERING_RESPONSE := 24.0
const CUFFS: Array[Vector3] = [Vector3(-.130, -.017, .058), Vector3(.130, -.017, .058)]

var wheel: Node3D
var _arms: ArmRig
var _subject: Node3D
var _exterior_pivot: Node3D
var _team_materials: Array[StandardMaterial3D] = []

func install(player: Node3D) -> void:
	name = "OnboardInstruments"
	hide()
	var visual := player.get_node("Visual")
	for part in visual.find_children("SteeringWheelDashboard_*", "MeshInstance3D", true, false):
		if part.name != SteeringVisual.FIXED_COWL:
			part.layers = EXTERIOR_DASH_LAYER
	for part_name in SteeringVisual.BAKED_ARMS:
		visual.find_child(part_name, true, false).layers = EXTERIOR_DASH_LAYER

	var interior := INTERIOR.instantiate()
	add_child(interior)
	wheel = interior.get_node("WheelMount/SteeringWheelPivot")
	var skeleton := wheel.get_node("SleeveRig/Skeleton3D")
	skeleton.set_script(ArmRig)
	_arms = skeleton
	for part: MeshInstance3D in interior.find_children("*", "MeshInstance3D", true, false):
		part.layers = INSTRUMENT_LAYER
		if part.skin != null:
			part.custom_aabb = AABB(Vector3(-.3, -.3, -.1), Vector3(.6, .6, .7))
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			if mat.resource_name in ["TeamCloth", "TeamPaint"]:
				var team := mat.duplicate() as StandardMaterial3D
				part.set_surface_override_material(surface, team)
				_team_materials.append(team)

func _select(subject: Node3D) -> void:
	if is_instance_valid(_exterior_pivot):
		_exterior_pivot.show()
	_exterior_pivot = null
	_subject = subject
	visible = subject != null
	if not visible:
		return
	var visual := subject.get_node("Visual")
	var colour: Color = visual.get_meta("cockpit_trim_colour", Color.WHITE)
	if not subject.human_controlled:
		# This branch stays separate from the AI chassis batches. Only suppress
		# the selected car's low-detail wheel, leaving traffic intact.
		_exterior_pivot = visual.find_child("SteeringWheelPivot", true, false)
		if _exterior_pivot != null:
			_exterior_pivot.hide()
		colour = Color.html(subject.get_meta("roster_entry").colour)
	for material in _team_materials:
		material.albedo_color = colour

func update_view(subject: Node3D, delta: float, road_angle := NAN) -> void:
	var cut := subject != _subject
	if cut:
		_select(subject)
	if subject == null:
		return
	var ratio := STEERING_RATIO
	if subject.human_controlled:
		var lock := deg_to_rad(subject.sim.assisted_steering_lock_deg)
		ratio = MAX_ROTATION / maxf(lock, MAX_ROTATION / STEERING_RATIO)
	# Recorded steering must give the same pose on a seek or in reverse.
	var live := is_nan(road_angle)
	if live:
		road_angle = subject.visual_steering_angle()
	var angle := clampf(road_angle * ratio, -MAX_ROTATION, MAX_ROTATION)
	if live and not cut:
		angle = lerpf(wheel.rotation.z, angle, 1.0 - exp(-STEERING_RESPONSE * delta))
	wheel.rotation.z = angle
	_arms.pose(CUFFS, (wheel.get_parent_node_3d().transform * wheel.transform).affine_inverse())
