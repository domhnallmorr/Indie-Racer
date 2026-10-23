@tool
extends Node3D
## Authored scenery follows the imported apron, pit pavement and outer wall.

func build(data: Dictionary) -> void:
	var apron: Array = []
	var pits: Array = []
	var outside: Array = []
	for strip in data.strips:
		match str(strip.name):
			"Apron": apron = strip.rows
			"PitRoad": pits = strip.rows
			"OuterWall": outside = strip.rows
	var boundary: Array[Vector3] = []
	# Replace the frontstraight apron boundary with the back of the pit lane.
	# This leaves both merge lanes open and keeps the stall outside the wall.
	var first := _nearest_row(apron, _v(pits[0][0]))
	var last := _nearest_row(apron, _v(pits[-1][0]))
	if data.has("pit_inner_boundary"):
		for p in data.pit_inner_boundary: boundary.append(_v(p))
	else:
		for row in pits: boundary.append(_v(row[-1]))
	boundary.append_array(_build_backstretch_verge(apron, pits, first, last))
	_build_infield(boundary)
	_build_walls(boundary)
	_build_fence(outside)

func _build_backstretch_verge(apron: Array, pits: Array, first: int, last: int) -> Array[Vector3]:
	# Follow the apron from the pit-out merge to pit-in. The wall and infield
	# use the same inner edge, so the new grass replaces pavement without overlap.
	var edges: Array[Vector3] = [_v(pits[-1][-1])]
	var initial_inward := _v(apron[last][-1]) - _v(apron[last][0])
	initial_inward.y = 0.0
	var directions: Array[Vector3] = [initial_inward.normalized()]
	var cursor := (last + 1) % (apron.size() - 1)
	while cursor != first:
		var edge := _v(apron[cursor][-1])
		var inward := edge - _v(apron[cursor][0])
		inward.y = 0.0
		edges.append(edge)
		directions.append(inward.normalized())
		cursor = (cursor + 1) % (apron.size() - 1)
	edges.append(_v(pits[0][0]))
	directions.append(Vector3.ZERO)
	var distances: Array[float] = [0.0]
	for i in range(1, edges.size()):
		distances.append(distances[-1] + Vector2(edges[i].x - edges[i-1].x, edges[i].z - edges[i-1].z).length())
	var inner: Array[Vector3] = []
	for i in range(edges.size()):
		var width := 13.0 * _verge_ease((distances[-1] - distances[i]) / 85.0)
		inner.append(edges[i] + directions[i] * width)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(edges.size() - 1):
		_tarmac_triangle(surface, edges[i], edges[i+1], inner[i+1])
		_tarmac_triangle(surface, edges[i], inner[i+1], inner[i])
	_finish(surface, "BackstretchGrassVerge", _material(Color("52663a")), true)
	var wall_edge: Array[Vector3] = []
	for i in range(1, inner.size() - 1): wall_edge.append(inner[i])
	return wall_edge

func _verge_ease(value: float) -> float:
	var t := clampf(value, 0.0, 1.0)
	return t * t * t * (10.0 + t * (-15.0 + 6.0 * t))

func _nearest_row(rows: Array, point: Vector3) -> int:
	var best := 0
	var distance := INF
	for i in range(rows.size() - 1):
		var delta := _v(rows[i][-1]) - point
		delta.y = 0.0
		if delta.length_squared() < distance:
			distance = delta.length_squared()
			best = i
	return best

func _build_infield(boundary: Array[Vector3]) -> void:
	var center := Vector3.ZERO
	var floor_height := INF
	for p in boundary:
		center += p
		floor_height = minf(floor_height, p.y)
	center /= boundary.size()
	center.y = floor_height
	var plateau: Array[Vector3] = []
	var polygon := PackedVector2Array()
	for p in boundary:
		var flat := p.lerp(center, 0.18)
		flat.y = floor_height
		plateau.append(flat)
		polygon.append(Vector2(flat.x, flat.z))
	var indices := Geometry2D.triangulate_polygon(polygon)
	if indices.is_empty():
		push_error("Phoenix infield boundary could not be triangulated")
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A broad graded verge joins the imported elevations to a level interior.
	# Avoid long, skinny non-planar triangles spanning the whole infield.
	for i in range(boundary.size()):
		var j := (i + 1) % boundary.size()
		for step in range(8):
			var t0 := float(step) / 8.0
			var t1 := float(step + 1) / 8.0
			var a := boundary[i].lerp(plateau[i], t0)
			var b := boundary[j].lerp(plateau[j], t0)
			var c := boundary[j].lerp(plateau[j], t1)
			var d := boundary[i].lerp(plateau[i], t1)
			a.y = lerpf(boundary[i].y, floor_height, smoothstep(0.0, 1.0, t0))
			b.y = lerpf(boundary[j].y, floor_height, smoothstep(0.0, 1.0, t0))
			c.y = lerpf(boundary[j].y, floor_height, smoothstep(0.0, 1.0, t1))
			d.y = lerpf(boundary[i].y, floor_height, smoothstep(0.0, 1.0, t1))
			for triangle in [[a, b, c], [a, c, d]]:
				_tarmac_triangle(surface, triangle[0], triangle[1], triangle[2])
	for i in range(0, indices.size(), 3):
		_tarmac_triangle(surface, plateau[indices[i]], plateau[indices[i + 1]], plateau[indices[i + 2]])
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://content/tracks/phoenix/infield_asphalt.gdshader")
	_finish(surface, "InfieldTarmac", asphalt, true)

func _tarmac_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).y > 0.0:
		var swap := b
		b = c
		c = swap
	for p in [a, b, c]:
		surface.set_uv(Vector2(p.x, p.z))
		surface.add_vertex(p)

func _build_walls(boundary: Array[Vector3]) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3.ZERO
	for p in boundary: center += p
	center /= boundary.size()
	var inner: Array[Vector3] = []
	var back: Array[Vector3] = []
	for i in range(boundary.size()):
		var tangent := boundary[(i + 1) % boundary.size()] - boundary[posmod(i - 1, boundary.size())]
		var inward := Vector3(-tangent.z, 0, tangent.x).normalized()
		if inward.dot(center - boundary[i]) < 0.0: inward = -inward
		inner.append(boundary[i] + inward * 0.35)
		back.append(boundary[i] + inward * 0.85)
	for i in range(boundary.size()):
		var j := (i + 1) % boundary.size()
		var up := Vector3.UP * 1.05
		_quad(surface, inner[i], inner[j], inner[j] + up, inner[i] + up)
		_quad(surface, back[j], back[i], back[i] + up, back[j] + up)
		_quad(surface, inner[i] + up, inner[j] + up, back[j] + up, back[i] + up)
	var concrete := _material(Color("d6cec0"))
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED
	_finish(surface, "InteriorWalls", concrete, true)

func _build_fence(rows: Array) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := SurfaceTool.new()
	steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distance := 0.0
	var next_post := 0.0
	for i in range(rows.size() - 1):
		var a := (_v(rows[i][2]) + _v(rows[i][3])) * 0.5
		var b := (_v(rows[i + 1][2]) + _v(rows[i + 1][3])) * 0.5
		var segment := a.distance_to(b)
		var inward_a := (_v(rows[i][1]) - _v(rows[i][0])).normalized()
		var inward_b := (_v(rows[i + 1][1]) - _v(rows[i + 1][0])).normalized()
		var shoulder_a := a + Vector3.UP * 2.6
		var shoulder_b := b + Vector3.UP * 2.6
		var top_a := shoulder_a + Vector3.UP * 0.8 + inward_a * 0.55
		var top_b := shoulder_b + Vector3.UP * 0.8 + inward_b * 0.55
		_quad(mesh, a, b, shoulder_b, shoulder_a, Vector2(distance, 0), Vector2(distance + segment, 2.6))
		_quad(mesh, shoulder_a, shoulder_b, top_b, top_a, Vector2(distance, 2.6), Vector2(distance + segment, 3.57))
		for pair in [[a, b], [shoulder_a, shoulder_b], [top_a, top_b]]:
			_beam(steel, pair[0], pair[1], 0.025)
		while next_post < distance + segment:
			var t := (next_post - distance) / segment
			var base := a.lerp(b, t)
			var shoulder := shoulder_a.lerp(shoulder_b, t)
			_beam(steel, base, shoulder, 0.065)
			_beam(steel, shoulder, top_a.lerp(top_b, t), 0.065)
			next_post += 4.0
		distance += segment
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/phoenix/catch_fence.gdshader")
	_finish(mesh, "OutsideCatchFence", wire)
	_finish(steel, "FencePostsAndRails", _material(Color("727b80")))

func _beam(surface: SurfaceTool, a: Vector3, b: Vector3, radius: float) -> void:
	var direction := (b - a).normalized()
	var across := direction.cross(Vector3.UP)
	if across.length_squared() < 0.01: across = direction.cross(Vector3.RIGHT)
	across = across.normalized() * radius
	var other := direction.cross(across).normalized() * radius
	var offsets := [across + other, -across + other, -across - other, across - other]
	for i in range(4):
		var j := (i + 1) % 4
		_quad(surface, a + offsets[i], b + offsets[i], b + offsets[j], a + offsets[j])

func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv0 := Vector2.ZERO, uv1 := Vector2.ONE) -> void:
	var points := [a, b, c, d]
	var uvs := [uv0, Vector2(uv1.x, uv0.y), uv1, Vector2(uv0.x, uv1.y)]
	for i in [0, 2, 1, 0, 3, 2]:
		surface.set_uv(uvs[i])
		surface.add_vertex(points[i])

func _finish(surface: SurfaceTool, title: String, material: Material, collision := false) -> void:
	surface.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.mesh = surface.commit()
	instance.material_override = material
	add_child(instance)
	if collision and not Engine.is_editor_hint():
		instance.create_trimesh_collision()
		var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
		shape.backface_collision = true
		if title == "InfieldTarmac": instance.get_child(0).set_meta("drivable_surface", true)

func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.9
	return material

func _v(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])
