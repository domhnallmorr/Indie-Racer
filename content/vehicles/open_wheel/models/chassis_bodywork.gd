extends Node3D

const BODYWORK := {
	"dallara": preload("res://content/vehicles/open_wheel/models/dallara_2001_nose.glb"),
	"g_force": preload("res://content/vehicles/open_wheel/models/g_force_2001.glb"),
}
const NOSE_NODES := {"dallara": "DallaraNose", "g_force": "GForceNose"}
const PANELS := [
	"FrontWing", "FrontEndplateLeft", "FrontEndplateRight", "ChassisDetails_Carbon",
	"SidepodExit_045", "SidepodExit_047", "RearGearboxCover",
]
const MIRRORS := preload("res://content/vehicles/open_wheel/models/dallara_nose.glb")
const TCAM_SHROUD := preload("res://content/vehicles/open_wheel/models/tcam_shroud.glb")
const REAR_WING := preload("res://content/vehicles/open_wheel/models/rear_wing_2001.glb")
const WING_FITTINGS := ["RearWingBrackets", "RearWingScrewsLeft", "RearWingScrewsRight"]
const MIRROR_LIFT := {"dallara": 0.075, "g_force": 0.045}
const MIRROR_ASSEMBLY := ["Mirror_040", "Mirror_046", "Mirror_068", "Mirror_100", "Mirror_101"]
const AIRBOX_CARBON := preload("res://content/vehicles/open_wheel/materials/airbox_carbon.tres")
const DALLARA_FASTENERS := preload("res://content/vehicles/open_wheel/materials/dallara_fasteners.tres")
const DALLARA_GEARBOX := preload("res://content/vehicles/open_wheel/materials/dallara_gearbox.tres")
static var meshes: Dictionary[String, Dictionary] = {}
static var _g_force_cockpit_nose: ArrayMesh
@export_enum("dallara", "g_force") var chassis := "dallara"

func _ready() -> void:
	if not meshes.has(chassis):
		var scene: PackedScene = BODYWORK[chassis]
		var body := scene.instantiate()
		var mirrors := MIRRORS.instantiate()
		var shroud := TCAM_SHROUD.instantiate()
		var wing := REAR_WING.instantiate()
		var stalks := body if chassis == "g_force" else mirrors
		var parts := {
			"Nose": (body.get_node(NOSE_NODES[chassis]) as MeshInstance3D).mesh,
			"RollHoopFairing": (shroud.get_node("RollHoopFairing") as MeshInstance3D).mesh,
			"Mirror_040": (mirrors.get_node("MirrorLeftHousing") as MeshInstance3D).mesh,
			"Mirror_068": (stalks.get_node("MirrorStalks") as MeshInstance3D).mesh,
		}
		# Keep the original nodes for wing damage, livery application and batching.
		for panel_name in PANELS:
			parts[panel_name] = (body.get_node(panel_name) as MeshInstance3D).mesh
		for panel_name in ["RearWing", "RearEndplateLeft", "RearEndplateRight"] + WING_FITTINGS:
			parts[panel_name] = (wing.get_node(panel_name) as MeshInstance3D).mesh
		meshes[chassis] = parts
		wing.free()
		shroud.free()
		mirrors.free()
		body.free()
	var materials := {
		AIRBOX_CARBON.resource_name: AIRBOX_CARBON,
		DALLARA_FASTENERS.resource_name: DALLARA_FASTENERS,
		DALLARA_GEARBOX.resource_name: DALLARA_GEARBOX,
	}
	for target in meshes[chassis]:
		if target in WING_FITTINGS:
			var fitting := MeshInstance3D.new()
			fitting.name = target
			add_child(fitting)
			continue
		var part := get_node(target) as MeshInstance3D
		for surface in range(part.mesh.get_surface_count()):
			var material := part.get_active_material(surface)
			materials[material.resource_name] = material
	for target in meshes[chassis]:
		var part := get_node(target) as MeshInstance3D
		part.mesh = meshes[chassis][target]
		for surface in range(part.mesh.get_surface_count()):
			var material_name := part.mesh.surface_get_material(surface).resource_name
			if materials.has(material_name):
				part.set_surface_override_material(surface, materials[material_name])
	# Lift both housings, both reflective faces and their shared stalk mesh together.
	for mirror_name in MIRROR_ASSEMBLY:
		var mirror := get_node(mirror_name) as Node3D
		mirror.position.y += MIRROR_LIFT[chassis]

func cockpit_nose_mesh() -> ArrayMesh:
	if chassis != "g_force":
		return null
	if _g_force_cockpit_nose != null:
		return _g_force_cockpit_nose

	# The G-Force's painted surface includes the tub and engine cover. Keep
	# the forward deck and sidepod shoulders, letting the interior form the rim.
	const DECK_START := .48
	const BLEND_END := 1.30
	const RIM_DROP := .075
	var source: Mesh = meshes[chassis].Nose
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var centre := (points[indices[i]] + points[indices[i+1]] + points[indices[i+2]]) / 3.0
		if centre.z > .10 or (-centre.z < DECK_START and absf(centre.x) < .36):
			continue
		kept.append(indices[i])
		kept.append(indices[i+1])
		kept.append(indices[i+2])

	# Blend into the existing nose by the front axle. Preserve the blisters,
	# paint UVs and lower body while clearing the dashboard and wind deflector.
	for i in points.size():
		var point := points[i]
		var drop := RIM_DROP * (1.0 - smoothstep(DECK_START, BLEND_END, -point.z))
		points[i].y -= drop * smoothstep(.20, .52, point.y)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = kept
	_g_force_cockpit_nose = ArrayMesh.new()
	_g_force_cockpit_nose.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _g_force_cockpit_nose
