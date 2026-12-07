extends Node3D
## 2001 Aurora study. Godot local -Z is forward; all lengths are in metres.
const AURORA := preload("res://content/vehicles/pace_car/aurora.glb")
const HALF_TRACK := .79121
const HALF_WHEELBASE := 1.42494
const TYRE_CONTACTS := [
	Vector3(-HALF_TRACK, 0, -HALF_WHEELBASE), Vector3(-HALF_TRACK, 0, HALF_WHEELBASE),
	Vector3(HALF_TRACK, 0, -HALF_WHEELBASE), Vector3(HALF_TRACK, 0, HALF_WHEELBASE)
]
var beacons: Array[MeshInstance3D] = []
var flashing := false
var clock := 0.0

func _ready() -> void:
	add_model_with_beacons(AURORA)

func add_model_with_beacons(scene: PackedScene) -> void:
	var model := scene.instantiate()
	add_child(model)
	for lens_name in ["BeaconLeft", "BeaconRight"]:
		var lens := model.find_child(lens_name, true, false) as MeshInstance3D
		var mat := lens.get_active_material(0).duplicate() as StandardMaterial3D
		mat.emission = Color("ffac23")
		mat.emission_energy_multiplier = 3.0
		lens.material_override = mat
		beacons.append(lens)

func _process(delta: float) -> void:
	clock += delta
	for i in range(beacons.size()):
		var mat := beacons[i].material_override as StandardMaterial3D
		mat.emission_enabled = flashing and int(clock*8.0)%2 == i
		mat.emission = Color("ffb020")
		mat.emission_energy_multiplier = 3.0

func material(colour: String, roughness: float = .5, metallic: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = roughness
	mat.metallic = metallic
	return mat

func box(label: String, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	add_child(node)
	return node

func loft(label: String, rings: Array, mat: Material) -> void:
	var vertices: Array[Vector3] = []
	for ring in rings:
		var y: float = ring[0]
		var w: float = ring[1]
		var front: float = ring[2]
		var rear: float = ring[3]
		for p in [Vector3(-w+.12,y,front),Vector3(w-.12,y,front),Vector3(w,y,front+.14),Vector3(w,y,rear-.14),Vector3(w-.12,y,rear),Vector3(-w+.12,y,rear),Vector3(-w,y,rear-.14),Vector3(-w,y,front+.14)]:
			vertices.append(p)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for level in range(rings.size()-1):
		for side in range(8):
			var a := level*8+side
			var b := level*8+(side+1)%8
			for index in [a,b,a+8,b,b+8,a+8]:
				surface.add_vertex(vertices[index])
	var top := (rings.size()-1)*8
	for i in range(1,7):
		for index in [top,top+i,top+i+1]:
			surface.add_vertex(vertices[index])
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = surface.commit()
	node.material_override = mat
	add_child(node)
