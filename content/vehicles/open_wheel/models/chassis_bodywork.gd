extends Node3D

const BODYWORK := {
	"dallara": preload("res://content/vehicles/open_wheel/models/dallara_nose.glb"),
	"g_force": preload("res://content/vehicles/open_wheel/models/g_force_nose.glb"),
}
const NOSE_NODES := {"dallara": "DallaraNose", "g_force": "GForceNose"}
const MIRROR_NODES := {"Mirror_040": "MirrorLeftHousing", "Mirror_068": "MirrorStalks"}
const AIRBOX_CARBON := preload("res://content/vehicles/open_wheel/materials/airbox_carbon.tres")
static var meshes: Dictionary[String, Dictionary] = {}
var chassis := "dallara"

func _ready() -> void:
	if not meshes.has(chassis):
		var scene: PackedScene = BODYWORK[chassis]
		var body := scene.instantiate()
		var node_names := {"Nose": NOSE_NODES[chassis]}
		node_names.merge(MIRROR_NODES)
		var parts := {}
		for target in node_names:
			parts[target] = (body.get_node(node_names[target]) as MeshInstance3D).mesh
		meshes[chassis] = parts
		body.free()
	var materials := {AIRBOX_CARBON.resource_name: AIRBOX_CARBON}
	for target in meshes[chassis]:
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
