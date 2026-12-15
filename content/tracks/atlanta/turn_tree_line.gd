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
	_build_woodland(ground_y)

# Two undulating ridges carry a continuous canopy beyond the detailed trees.
# Keep the distant scenery out of collision and the directional shadow maps.
func _build_woodland(ground_y: float) -> void:
	const SECTIONS := 384
	var rng := RandomNumberGenerator.new()
	rng.seed = 73491
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var terrain := SurfaceTool.new()
	terrain.begin(Mesh.PRIMITIVE_TRIANGLES)
	terrain.set_material(material)
	var crown := SphereMesh.new()
	crown.radial_segments = 7
	crown.rings = 3
	crown.material = material
	var canopy := MultiMesh.new()
	canopy.transform_format = MultiMesh.TRANSFORM_3D
	canopy.use_colors = true
	canopy.mesh = crown
	canopy.instance_count = SECTIONS * 2 * 4
	var index := 0
	for layer in range(2):
		var radius := Vector2(810,640) + Vector2(345,345) * layer
		var previous: Array[Vector3] = []
		for i in range(SECTIONS+1):
			var angle := TAU * (i % SECTIONS) / SECTIONS
			var direction := Vector2.from_angle(angle)
			var relief := sin(5*angle+layer*2.7)*.5 + sin(9*angle+layer)*.32 + cos(19*angle)*.18
			var height := 18.0 + layer*23.0 + relief*(13.0+layer*12.0)
			var section: Array[Vector3] = []
			for offset in [-135.0,0.0,155.0]:
				var pos: Vector2 = direction * (radius + Vector2.ONE*(offset+relief*35.0))
				section.append(Vector3(pos.x,height if offset == 0.0 else ground_y-.5,pos.y))
			if i > 0:
				for j in range(2):
					for vertex in [previous[j],section[j+1],section[j],previous[j],previous[j+1],section[j+1]]:
						var tint := Color("637744").lerp(Color("354c36"),clampf(vertex.y/height,0,1))
						terrain.set_color(tint.srgb_to_linear())
						terrain.add_vertex(vertex)
				for k in range(4):
					var pos := previous[1].lerp(section[1], k*.25)
					var depth := rng.randf_range(-14,14)
					var width := rng.randf_range(10,21)
					pos += Vector3(direction.x*depth,-height*absf(depth)/140.0,direction.y*depth)
					var size := Vector3(width,rng.randf_range(6,14),width)
					canopy.set_instance_transform(index,Transform3D(Basis.from_scale(size),pos))
					canopy.set_instance_color(index,Color("304632").lerp(Color("687a47"),rng.randf()).srgb_to_linear())
					index += 1
			previous = section
	terrain.generate_normals()
	terrain.index()
	var hills := MeshInstance3D.new()
	hills.name = "WoodedRidges"
	hills.mesh = terrain.commit()
	hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hills)
	var trees := MultiMeshInstance3D.new()
	trees.name = "DistantCanopy"
	trees.multimesh = canopy
	trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trees)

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
