extends Node
var ai_clock = preload("res://game/ai/update_clock.gd").new()
## Shared by player and AI: signed road-speed rolling about each hub's axle.
var vehicle: Node3D
@export var tyre_material: Material
var wheels: Array[Dictionary] = []
static var branding: StandardMaterial3D
static var inner_rim: CylinderMesh
static var brake_finish: StandardMaterial3D

func _ready() -> void:
	vehicle = get_parent()
	if branding == null:
		branding = StandardMaterial3D.new()
		branding.albedo_texture = preload("res://content/vehicles/open_wheel/liveries/tyre_firestone.png")
		branding.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		branding.alpha_scissor_threshold = .3
		branding.roughness = 1.0
		branding.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if inner_rim == null:
		# The recessed barrel closes the gap between the imported rim and the tyre bead.
		inner_rim = CylinderMesh.new()
		inner_rim.top_radius = .220
		inner_rim.bottom_radius = .220
		inner_rim.height = .17
		inner_rim.radial_segments = 48
		inner_rim.rings = 0
		var barrel_finish := StandardMaterial3D.new()
		barrel_finish.albedo_color = Color("151619")
		barrel_finish.roughness = .78
		inner_rim.material = barrel_finish
	for axle in ["Front", "Rear"]:
		for side in ["Left", "Right"]:
			var wheel := vehicle.get_node("Visual").find_child("Wheel" + axle + side, true, false) as MeshInstance3D
			if wheel == null:
				continue
			if tyre_material != null:
				wheel.set_surface_override_material(0, tyre_material)
			var barrel := MeshInstance3D.new()
			barrel.name = "InnerRim"
			barrel.mesh = inner_rim
			barrel.rotation.z = PI * .5
			barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wheel.add_child(barrel)
			var rim := wheel.get_node_or_null("RimAssembly" + axle + side) as MeshInstance3D
			if rim != null:
				for surface in range(rim.mesh.get_surface_count()):
					var finish := rim.get_active_material(surface) as StandardMaterial3D
					if finish == null or finish.resource_name != "SuspensionMetal":
						continue
					if brake_finish == null:
						# A dull brake rotor avoids a sharp sky reflection behind the spokes.
						brake_finish = finish.duplicate()
						brake_finish.roughness = .70
						brake_finish.metallic = .42
					rim.set_surface_override_material(surface, brake_finish)
			var bounds := wheel.mesh.get_aabb()
			var radius := bounds.size.y * .5
			wheels.append({"node":wheel, "basis":wheel.basis, "radius":radius, "angle":0.0})
			for face in [-1.0, 1.0]:
				var marking := MeshInstance3D.new()
				marking.name = "FirestoneInner" if (face > 0) == (side == "Left") else "FirestoneOuter"
				var quad := QuadMesh.new()
				quad.size = Vector2.ONE * radius * 2.0
				marking.mesh = quad
				marking.material_override = branding
				marking.position.x = (bounds.end.x if face > 0 else bounds.position.x) + face * .0025
				marking.rotation.y = face * PI / 2.0
				marking.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wheel.add_child(marking)

func _process(delta: float) -> void:
	if not vehicle.human_controlled:
		delta = ai_clock.advance(delta)
		if delta <= 0.0: return
	advance_distance(float(vehicle.get("speed_mps")) * delta)

func advance_distance(distance: float) -> void:
	for wheel in wheels:
		wheel.angle = fposmod(wheel.angle - distance / wheel.radius, TAU)
		wheel.node.basis = wheel.basis * Basis(Vector3.RIGHT, wheel.angle)
