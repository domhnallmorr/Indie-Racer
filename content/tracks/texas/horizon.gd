@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Low shelterbelts and scattered utility buildings with open fields between them.

const FIELD_Y := -.33
const FOLIAGE := ["526447", "627055", "677654"]

func _ready() -> void:
	for index in range(FOLIAGE.size()):
		_material("foliage_%d" % index, FOLIAGE[index])
	_material("siding", "b6ae99")
	_material("metal_roof", "a6aaa2")
	_material("rust_roof", "947e66")
	_material("door", "6e756a")

	var primitive := SphereMesh.new()
	primitive.radial_segments = 8
	primitive.rings = 4
	var crown := ArrayMesh.new()
	crown.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, primitive.get_mesh_arrays())
	var random := RandomNumberGenerator.new()
	random.seed = 21436
	_tree_belt(Vector2(-860, -575), Vector2(-980, -100), 37, crown, random)
	_tree_belt(Vector2(-800, -70), Vector2(-895, 75), 17, crown, random)
	_tree_belt(Vector2(-840, 195), Vector2(-810, 315), 14, crown, random)
	_tree_belt(Vector2(-1050, 300), Vector2(-760, 585), 29, crown, random)
	_tree_belt(Vector2(-580, -825), Vector2(30, -935), 45, crown, random)
	_tree_belt(Vector2(230, -815), Vector2(680, -705), 32, crown, random)
	_tree_belt(Vector2(855, -585), Vector2(1000, -235), 32, crown, random)
	_tree_belt(Vector2(805, -275), Vector2(840, -160), 13, crown, random)
	_tree_belt(Vector2(835, -90), Vector2(790, 105), 20, crown, random)
	_tree_belt(Vector2(1010, 35), Vector2(800, 545), 36, crown, random)
	_tree_belt(Vector2(710, 720), Vector2(130, 935), 43, crown, random)
	_tree_belt(Vector2(-40, 835), Vector2(-570, 740), 36, crown, random)

	_shed(Vector2(-810, 122), Vector3(44, 7.0, 18), 13, "metal_roof")
	_shed(Vector2(-885, 163), Vector3(28, 5.5, 13), -8, "rust_roof")
	_shed(Vector2(-1000, -15), Vector3(22, 4.2, 15), 35, "metal_roof")
	_shed(Vector2(785, -127), Vector3(43, 7.0, 21), -12, "metal_roof")
	_shed(Vector2(905, -124), Vector3(25, 5.5, 14), 17, "rust_roof")
	_placement = Transform3D.IDENTITY
	_finish()
	for mesh: MeshInstance3D in get_children():
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _tree_belt(start: Vector2, end: Vector2, count: int, crown: ArrayMesh,
		random: RandomNumberGenerator) -> void:
	var along := (end - start).normalized()
	var across := along.orthogonal()
	for index in range(count):
		var point := start.lerp(end, float(index) / (count - 1))
		point += along * (sin(index * .62) * 11.0 + random.randf_range(-6.0, 6.0))
		point += across * (sin(index * .22) * 24.0 + random.randf_range(-10.0, 10.0))
		var height := random.randf_range(7.5, 15.0)
		var spread := height * random.randf_range(.62, .96)
		var base := Vector3(point.x, FIELD_Y, point.y)
		var foliage := _surface("foliage_%d" % random.randi_range(0, FOLIAGE.size() - 1))
		var crown_pose := Basis.from_scale(Vector3(spread, height, spread * .9))
		foliage.append_from(crown, 0, Transform3D(crown_pose, base + Vector3.UP * height * .49))
		var lobe := Vector3(spread * .72, height * .64, spread * .85)
		var offset := Vector3(across.x, 0, across.y) * spread * .34
		foliage.append_from(crown, 0, Transform3D(Basis.from_scale(lobe), base + offset + Vector3.UP * height * .35))

func _shed(point: Vector2, size: Vector3, heading: float, roof: String) -> void:
	_placement = Transform3D(Basis(Vector3.UP, deg_to_rad(heading)), Vector3(point.x, FIELD_Y, point.y))
	_box("siding", Vector3.UP * size.y * .5, size)
	_box("door", Vector3(0, size.y * .4, -size.z * .5), Vector3(size.x * .27, size.y * .8, .25))
	var rise := size.z * .11
	var slope := atan2(rise, size.z * .5)
	var panel := Vector3(size.x + 1.2, .28, size.z * .5 / cos(slope) + .5)
	for side in [-1.0, 1.0]:
		var center := Vector3(0, size.y + rise * .5, side * size.z * .25)
		_box(roof, center, panel, Basis(Vector3.RIGHT, side * slope))
	# Fill both gable ends behind the roof panels.
	var gable := _surface("siding")
	for side in [-1.0, 1.0]:
		var z := size.z * .5
		var corners := [
			Vector3(side * size.x * .5, size.y, -z),
			Vector3(side * size.x * .5, size.y + rise, 0),
			Vector3(side * size.x * .5, size.y, z),
		]
		if side > 0.0:
			corners.reverse()
		for corner: Vector3 in corners:
			gable.set_normal(_placement.basis * Vector3(side, 0, 0))
			gable.add_vertex(_placement * corner)
