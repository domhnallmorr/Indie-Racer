@tool
extends Node3D
## Photo-based grey suite wings; connection and covered rooftop seating are
## authored approximations requested for the later configuration.
const WIDTH := 43.0
const DEPTH := 16.0
const DECK := 12.6
var _groups: Dictionary = {}
var _placement := Transform3D.IDENTITY
var _materials: Dictionary = {}

func build(data: Dictionary) -> void:
	var rows: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall": rows = strip.rows
	# Turn 1, just beyond the end of the frontstraight. Measure along the wall
	# rather than relying on a generated row index.
	var distance := 0.0
	var index := 0
	while index < rows.size() - 2 and distance < 262.0:
		distance += _v(rows[index][0]).distance_to(_v(rows[index + 1][0]))
		index += 1
	# Advance exactly 10 m along the wall from the original sampled placement.
	var target := distance + 10.0
	var segment := _v(rows[index][0]).distance_to(_v(rows[index+1][0]))
	while index < rows.size()-2 and distance+segment < target:
		distance += segment
		index += 1
		segment = _v(rows[index][0]).distance_to(_v(rows[index+1][0]))
	var fraction := (target-distance)/segment
	var edge := _v(rows[index][0]).lerp(_v(rows[index+1][0]),fraction)
	var inside := _v(rows[index][1]).lerp(_v(rows[index+1][1]),fraction)
	var outward := edge - inside
	outward.y = 0.0
	outward = outward.normalized()
	basis = Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
	position = edge + outward * 20.0
	position.y = edge.y - 0.2
	for entry in [["concrete", "999a96"], ["trim", "c0beb5"], ["glass", "263039"],
		["steel", "626865"], ["seats", "a6acac"], ["roof", "d0ccc0"], ["door", "4c5456"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(entry[1])
		material.roughness = 0.85
		if entry[0] == "glass":
			material.roughness = 0.3
			material.metallic = 0.35
		_materials[entry[0]] = material
	# Shared foundation and enclosed central circulation link make one complex.
	_box("concrete", Vector3(0, -2.0, 0), Vector3(94, 4.0, 22))
	_box("concrete", Vector3(0, DECK / 2, 1), Vector3(8, DECK, 16))
	_box("trim", Vector3(0, DECK, 1), Vector3(8.5, 0.3, 17))
	for floor_index in range(3):
		_box("glass", Vector3(0, 1.8 + floor_index * 4.0, -7.03), Vector3(3.4, 2.6, 0.08))
	for side in [-1.0, 1.0]:
		_placement = Transform3D(Basis(Vector3.UP, -side * 0.12), Vector3(side * 23.0, 0, 0))
		_wing(side)
	_placement = Transform3D.IDENTITY
	for key in _groups:
		var instance := MeshInstance3D.new()
		instance.name = "Suites_" + str(key)
		instance.mesh = _groups[key].commit()
		instance.material_override = _materials[key]
		add_child(instance)
	_groups.clear()

func _wing(side: float) -> void:
	_box("concrete", Vector3(0, DECK / 2, 0), Vector3(WIDTH, DECK, DEPTH))
	# Strong horizontal dark glazing and pale spandrels from the reference.
	for floor_index in range(3):
		var y := 1.9 + floor_index * 4.0
		_box("glass", Vector3(0, y, -8.045), Vector3(WIDTH - 1.0, 2.05, 0.09))
		_box("glass", Vector3(side * 21.545, y, 0), Vector3(0.09, 2.05, 14.5))
		for bay in range(15):
			_box("steel", Vector3(-20.0 + bay * 2.85, y, -8.11), Vector3(0.055, 2.1, 0.10))
		_box("trim", Vector3(0, y - 1.12, -8.15), Vector3(WIDTH, 0.16, 0.35))
		_box("trim", Vector3(0, y + 1.12, -8.15), Vector3(WIDTH, 0.16, 0.35))
	for x in [-21.25, 21.25]:
		_box("trim", Vector3(x, DECK / 2, -8.14), Vector3(0.45, DECK, 0.3))
	_box("trim", Vector3(0, DECK, 0), Vector3(WIDTH + 0.6, 0.35, DEPTH + 0.6))
	# Five modest bleacher rows above each suite; aisles divide three blocks.
	for row in range(5):
		var z := -4.7 + row * 1.5
		var height := 0.25 + row * 0.52
		_box("concrete", Vector3(0, DECK + height / 2, z), Vector3(40, height, 1.5))
		for block in range(3):
			var x := -13.5 + block * 13.5
			_box("seats", Vector3(x, DECK + height + 0.43, z + 0.12), Vector3(11.6, 0.13, 0.48))
			_box("seats", Vector3(x, DECK + height + 0.70, z + 0.35), Vector3(11.6, 0.42, 0.10))
			for leg in [-4.5, 0.0, 4.5]:
				_box("steel", Vector3(x + leg, DECK + height + 0.2, z + 0.12), Vector3(0.07, 0.4, 0.3))
	# Open-sided canopy, gently rising toward the back for head clearance.
	for x in [-20.4, -6.8, 6.8, 20.4]:
		for z in [-6.5, 5.8]:
			var roof_y: float = 18.4 + (z + 6.5) * 0.075
			_bar("steel", Vector3(x, DECK, z), Vector3(x, roof_y, z), 0.16)
		_bar("steel", Vector3(x, 18.4, -7.3), Vector3(x, 19.45, 6.7), 0.23)
	_box("roof", Vector3(0, 18.92, -0.3), Vector3(45.2, 0.22, 14.3), Basis(Vector3.RIGHT, -0.075))
	for z in [-7.4, 6.8]:
		_box("trim", Vector3(0, 18.92 + (z + 0.3) * 0.075, z), Vector3(45.2, 0.44, 0.16))
	for z in [-4.0, 0.0, 4.0]:
		_box("steel", Vector3(0, 18.72 + (z + 0.3) * 0.075, z), Vector3(44.2, 0.12, 0.10))
	_railing(Vector3(-20.6, DECK, -6.0), Vector3(20.6, DECK, -6.0))
	_railing(Vector3(-20.6, DECK + 2.4, 4.2), Vector3(20.6, DECK + 2.4, 4.2))
	for x in [-20.6, 20.6]:
		_railing(Vector3(x, DECK + 0.2, -5.4), Vector3(x, DECK + 2.4, 4.2))
	_stair_tower(side)

func _stair_tower(side: float) -> void:
	var x := side * 24.2
	for dx in [-1.7, 1.7]:
		for z in [-5.0, 5.0]:
			_bar("steel", Vector3(x + dx, 0, z), Vector3(x + dx, DECK + 1.1, z), 0.18)
	for level in range(4):
		var y := level * 3.15
		var direction := 1.0 if level % 2 == 0 else -1.0
		for step in range(18):
			var t := float(step + 1) / 18.0
			_box("seats", Vector3(x, y + t * 3.15, direction * (-4.1 + t * 8.2)), Vector3(3.2, 0.12, 0.48))
		for dx in [-1.55, 1.55]:
			var a := Vector3(x + dx, y, direction * -4.3)
			var b := Vector3(x + dx, y + 3.15, direction * 4.3)
			_bar("steel", a, b, 0.16)
			_railing(a, b)
		_box("steel", Vector3(side * 23.7, y + 3.15, direction * 4.65), Vector3(4.4, 0.16, 1.5))
		_box("door", Vector3(side * 21.55, y + 1.2, direction * -4.6), Vector3(0.1, 2.4, 1.2))

func _railing(a: Vector3, b: Vector3) -> void:
	for height in [0.55, 1.1]:
		_bar("steel", a + Vector3.UP * height, b + Vector3.UP * height, 0.055)
	var count := maxi(1, ceili(a.distance_to(b) / 2.0))
	for i in range(count + 1):
		var base := a.lerp(b, float(i) / count)
		_bar("steel", base, base + Vector3.UP * 1.1, 0.06)

func _bar(key: String, a: Vector3, b: Vector3, width: float) -> void:
	var along := (b - a).normalized()
	var across := along.cross(Vector3.UP)
	if across.length_squared() < 0.01: across = along.cross(Vector3.RIGHT)
	across = across.normalized()
	_box(key, (a + b) / 2, Vector3(width, a.distance_to(b), width), Basis(across, along, across.cross(along)))

func _box(key: String, center: Vector3, size: Vector3, rotation := Basis.IDENTITY) -> void:
	if not _groups.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_groups[key] = surface
	var box := BoxMesh.new()
	box.size = size
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	_groups[key].append_from(mesh, 0, _placement * Transform3D(rotation, center))

func _v(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])
