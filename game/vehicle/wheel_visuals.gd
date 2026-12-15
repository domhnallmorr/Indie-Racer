extends Node
var ai_clock = preload("res://game/ai/update_clock.gd").new()
## Shared by player and AI: signed road-speed rolling about each hub's axle.
var vehicle: Node3D
@export var tyre_material: Material
var wheels: Array[Dictionary] = []
static var branding: StandardMaterial3D
const RIMS := preload("res://content/vehicles/open_wheel/models/rims_2001.glb")
const RIM_FINISH := preload("res://content/vehicles/open_wheel/materials/indy_rim.tres")
static var rim_meshes: Dictionary[String, Mesh] = {}
static var shade_mesh: PlaneMesh
var contact_shade: MeshInstance3D

func _ready() -> void:
	vehicle = get_parent()
	wheels = fit_wheels(vehicle.get_node("Visual"), tyre_material)
	if wheels.size() == 4:
		_add_contact_shade()

## The showroom uses the same rims and sidewalls without a driving simulation.
static func fit_wheels(visual: Node3D, rubber: Material = null) -> Array[Dictionary]:
	var fitted: Array[Dictionary] = []
	if rim_meshes.is_empty():
		var rims := RIMS.instantiate()
		for axle in ["Front", "Rear"]:
			rim_meshes[axle] = (rims.get_node(axle) as MeshInstance3D).mesh
		rims.free()
	if branding == null:
		branding = StandardMaterial3D.new()
		branding.albedo_texture = preload("res://content/vehicles/open_wheel/liveries/tyre_firestone.png")
		branding.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		branding.alpha_scissor_threshold = .3
		branding.roughness = 1.0
		branding.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var lettering := branding
	if rubber != null:
		# Subdue the bright sidewall ink on the player's worn slicks only.
		lettering = branding.duplicate()
		lettering.albedo_color = Color("c2bfb4")
		lettering.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for axle in ["Front", "Rear"]:
		for side in ["Left", "Right"]:
			var wheel := visual.find_child("Wheel" + axle + side, true, false) as MeshInstance3D
			if wheel == null:
				continue
			if rubber != null:
				wheel.set_surface_override_material(0, rubber)
			var rim := wheel.get_node_or_null("RimAssembly" + axle + side) as MeshInstance3D
			if rim != null:
				# Preserve the handed assembly transform and the existing hub pivot.
				rim.mesh = rim_meshes[axle]
				rim.material_override = RIM_FINISH
			var bounds := wheel.mesh.get_aabb()
			var radius := bounds.size.y * .5
			fitted.append({"node":wheel, "basis":wheel.basis, "radius":radius, "angle":0.0})
			for face in [-1.0, 1.0]:
				var marking := MeshInstance3D.new()
				marking.name = "FirestoneInner" if (face > 0) == (side == "Left") else "FirestoneOuter"
				var quad := QuadMesh.new()
				quad.size = Vector2.ONE * radius * 2.0
				marking.mesh = quad
				marking.material_override = lettering
				marking.position.x = (bounds.end.x if face > 0 else bounds.position.x) + face * .0025
				marking.rotation.y = face * PI / 2.0
				marking.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wheel.add_child(marking)
	return fitted

func _add_contact_shade() -> void:
	if shade_mesh == null:
		var shade := ShaderMaterial.new()
		shade.shader = preload("res://content/vehicles/open_wheel/materials/contact_shade.gdshader")
		shade_mesh = PlaneMesh.new()
		shade_mesh.size = Vector2(2.4,4.3)
		shade_mesh.material = shade
	contact_shade = MeshInstance3D.new()
	# Stay with the wheels when the suspension reparents the bodywork.
	contact_shade.name = "WheelContactShade"
	contact_shade.mesh = shade_mesh
	contact_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shade.visibility_range_end = 65.0
	contact_shade.position = Vector3(0,.012,(wheels[0].node.position.z + wheels[2].node.position.z)*.5)
	vehicle.get_node("Visual").add_child(contact_shade)

func _process(delta: float) -> void:
	if tyre_material != null and contact_shade != null:
		# The player's suspension moves the wheel centres relative to Visual.
		var height := 0.0
		for wheel in wheels:
			height += wheel.node.position.y - wheel.radius
		contact_shade.position.y = height * .25 + .012
	# The standalone vehicle scene has no driver flag. Only AI cars use the clock.
	if vehicle.get("human_controlled") == false:
		delta = ai_clock.advance(delta)
		if delta <= 0.0: return
	advance_distance(float(vehicle.get("speed_mps")) * delta)

func advance_distance(distance: float) -> void:
	for wheel in wheels:
		wheel.angle = fposmod(wheel.angle - distance / wheel.radius, TAU)
		wheel.node.basis = wheel.basis * Basis(Vector3.RIGHT, wheel.angle)
