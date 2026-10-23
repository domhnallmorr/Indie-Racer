@tool
extends Node3D
## Consolidate authored scenery into one mesh per material.
var _groups: Dictionary = {}
var _materials: Dictionary = {}
var _placement := Transform3D.IDENTITY

func _material(key: String, color: String, double_sided := false) -> void:
	var mat := StandardMaterial3D.new()
	var tint := Color(color)
	mat.albedo_color = Color(tint.r*.76,tint.g*.76,tint.b*.76,1)
	mat.roughness = .85
	mat.metallic_specular = .18
	if double_sided: mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = mat

func _surface(key: String) -> SurfaceTool:
	if not _groups.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_groups[key] = surface
	return _groups[key]

func _box(key: String, center: Vector3, size: Vector3, rotation := Basis.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	_surface(key).append_from(mesh, 0, _placement * Transform3D(rotation, center))

func _beam(key: String, a: Vector3, b: Vector3, width: float) -> void:
	var along := (b-a).normalized()
	var across := along.cross(Vector3.UP)
	if across.length_squared() < .01: across = along.cross(Vector3.RIGHT)
	across = across.normalized()
	_box(key,(a+b)*.5,Vector3(width,a.distance_to(b),width),Basis(across,along,across.cross(along)))

func _rail(a: Vector3, b: Vector3) -> void:
	for height in [.55,1.1]: _beam("steel",a+Vector3.UP*height,b+Vector3.UP*height,.045)
	var count := maxi(1,ceili(a.distance_to(b)/3.0))
	for i in range(count+1):
		var p := a.lerp(b,float(i)/count)
		_beam("steel",p,p+Vector3.UP*1.1,.055)

func _finish() -> void:
	for key in _groups:
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = _groups[key].commit()
		mesh.material_override = _materials[key]
		add_child(mesh)
	_groups.clear()
