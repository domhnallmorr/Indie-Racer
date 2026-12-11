@tool
extends "res://content/tracks/mile_oval/trees/trees.gd"
## Branching woodland groves on the open ends of Atlanta.

func _ready() -> void:
	pass

func build(data: Dictionary, ground_y: float) -> void:
	var east_groves: Array[Array] = []
	var west_groves: Array[Array] = []
	for variant in TREE_NAMES:
		east_groves.append([])
		west_groves.append([])
	for strip in data.strips:
		if strip.name == "OuterWall":
			_plant_groves(strip.rows, ground_y, east_groves, west_groves)
			break
	# Share the meshes but cull the two ends of the oval independently.
	for i in range(TREE_NAMES.size()):
		var mesh := make_tree(i, true)
		_add_grove_batch("East"+TREE_NAMES[i], mesh, east_groves[i])
		_add_grove_batch("West"+TREE_NAMES[i], mesh, west_groves[i])

func _plant_groves(wall: Array, ground_y: float, east_groves: Array[Array], west_groves: Array[Array]) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 41963
	var occupied: Array[Vector3] = []
	var distance := 0.0
	var next_grove := 0.0
	var previous := _flat_point(wall[0][0])
	for row in wall:
		var edge := _flat_point(row[0])
		distance += edge.distance_to(previous)
		previous = edge
		# Keep the west grove clear of the Elliott stand and Turn 4 suites.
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
			if occupied.any(func(point: Vector3) -> bool: return point.distance_squared_to(origin) < 16.0):
				continue
			occupied.append(origin)
			var variant := random.randi_range(0, TREE_NAMES.size()-1)
			var height := random.randf_range(.88, 1.20) + depth*.003
			var width := height * random.randf_range(.88, 1.14)
			var basis := Basis(Vector3.UP, random.randf_range(0.0, TAU)).scaled(Vector3(width,height,width))
			var pose := Transform3D(basis, origin)
			var groves := east_groves if east else west_groves
			groves[variant].append(pose)
			placements.append(pose)

func _add_grove_batch(label: String, mesh: ArrayMesh, poses: Array) -> void:
	if poses.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = poses.size()
	for i in range(poses.size()):
		multi.set_instance_transform(i, poses[i])
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = multi
	add_child(batch)

func _flat_point(point: Array) -> Vector3:
	return Vector3(point[0], 0.0, point[2])
