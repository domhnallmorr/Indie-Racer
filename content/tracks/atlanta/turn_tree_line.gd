@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Low-detail woodland silhouettes for the open ends of the oval.

const LEAF_COLOURS := ["455d3a", "526742", "3e563d", "5f6940"]

func build(data: Dictionary, ground_y: float) -> void:
	_material("bark", "625845")
	for index in range(LEAF_COLOURS.size()):
		_material("foliage_%d" % index, LEAF_COLOURS[index])

	var crown := SphereMesh.new()
	crown.radius = 1.0
	crown.height = 2.0
	crown.radial_segments = 8
	crown.rings = 4
	var crown_mesh := ArrayMesh.new()
	crown_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, crown.get_mesh_arrays())

	var random := RandomNumberGenerator.new()
	random.seed = 41963
	for strip in data.strips:
		if strip.name == "OuterWall":
			_plant_groves(strip.rows, ground_y, crown_mesh, random)
			break
	_finish()

func _plant_groves(wall: Array, ground_y: float, crown: ArrayMesh, random: RandomNumberGenerator) -> void:
	var distance := 0.0
	var next_grove := 0.0
	var previous := _flat_point(wall[0][0])
	for row in wall:
		var edge := _flat_point(row[0])
		distance += edge.distance_to(previous)
		previous = edge
		# The east end is open. At the west end, fill the gap between Elliott
		# and the Turn 4 suites and let the grove taper behind the structures.
		var east := edge.x > 345.0
		var west := edge.x < -438.0 and edge.z > -60.0 and edge.z < 135.0
		if distance < next_grove or not (east or west):
			continue
		next_grove = distance + random.randf_range(12.0, 24.0)
		var outward := (edge - _flat_point(row[1])).normalized()
		var tangent := Vector3.UP.cross(outward)
		var setback := 68.0 if east else 105.0
		var count := random.randi_range(6, 9)
		for tree in range(count):
			var depth := random.randf_range(0.0, 62.0)
			var origin := edge + outward * (setback + depth)
			origin += tangent * random.randf_range(-18.0, 18.0)
			origin.y = ground_y
			var height := random.randf_range(10.0, 20.0) + depth * .08
			_plant_tree(origin, height, crown, random)

func _plant_tree(origin: Vector3, height: float, crown: ArrayMesh, random: RandomNumberGenerator) -> void:
	var lean := Vector3(random.randf_range(-1.3, 1.3), 0.0, random.randf_range(-1.3, 1.3))
	var top := origin + Vector3.UP * height + lean
	_beam("bark", origin, origin.lerp(top, .77), height * .028)
	var foliage := _surface("foliage_%d" % random.randi_range(0, LEAF_COLOURS.size() - 1))
	var narrow := random.randf() < .38
	var spread := height * (random.randf_range(.15, .20) if narrow else random.randf_range(.22, .30))
	var upper := Vector3(spread * .78, height * .25, spread * .78)
	foliage.append_from(crown, 0, Transform3D(Basis.from_scale(upper), origin.lerp(top, .74)))
	var phase := random.randf_range(0.0, TAU)
	for lobe in range(3):
		var angle := phase + TAU * lobe / 3.0
		var branch := Vector3(cos(angle), 0.0, sin(angle))
		var center := origin.lerp(top, random.randf_range(.52, .68)) + branch * spread * .60
		var size := Vector3(spread * .72, height * random.randf_range(.15, .23), spread * .72)
		foliage.append_from(crown, 0, Transform3D(Basis.from_scale(size), center))

func _flat_point(point: Array) -> Vector3:
	return Vector3(point[0], 0.0, point[2])
