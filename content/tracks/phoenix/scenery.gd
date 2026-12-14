@tool
extends Node3D
## Authored scenery follows the imported apron, pit pavement and outer wall.
const PIT_WALL_START := 1450.0
const PIT_WALL_END := 190.0 # Also the grass start in tools/phoenix_pit_out.py.
const PIT_WALL_LATERAL := 0.5 # Track-facing side is 0.25 m inside the white line.
const PIT_WALL_HEIGHT := 0.525
var _stations: Array[float] = []
var _lap := 0.0

func build(data: Dictionary) -> void:
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/banking.json"))
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/source.json"))
	_lap = float(source.source_reference_length_m)
	_stations.clear()
	for sample in banking.samples: _stations.append(float(sample.distance_m))
	_stations.append(_lap)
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
	var pit_rear_segments := 0
	for i in range(boundary.size()-1):
		var station := _stations[_nearest_row(apron,boundary[i])]
		# The supplied rear boundary continues around the pit-exit lane in
		# Turns 1–2; keep that fence beyond the frontstretch pit area.
		if station > PIT_WALL_END and station < _lap*.5: break
		pit_rear_segments = i+1
	boundary.append_array(_build_backstretch_verge(apron, pits, first, last))
	_reprofile_turn4(boundary,apron)
	_build_infield(boundary)
	_build_walls(boundary,pit_rear_segments)
	_build_pit_wall(apron)
	_build_fence(outside)
	var advertising := Node3D.new()
	advertising.name = "Advertising"
	advertising.set_script(preload("res://content/tracks/phoenix/advertising.gd"))
	add_child(advertising)
	advertising.build(data,self)

func _build_backstretch_verge(apron: Array, pits: Array, first: int, last: int) -> Array[Vector3]:
	# Follow the apron from the pit-out merge to pit-in. The wall and infield
	# use the same inner edge, so the new grass replaces pavement without overlap.
	var edges: Array[Vector3] = [_v(pits[-1][-1])]
	var stations: Array[float] = [_stations[last]]
	var initial_inward := _v(apron[last][-1]) - _v(apron[last][0])
	initial_inward.y = 0.0
	var directions: Array[Vector3] = [initial_inward.normalized()]
	var cursor := (last + 1) % (apron.size() - 1)
	while cursor != first:
		var edge := _v(apron[cursor][-1])
		var inward := edge - _v(apron[cursor][0])
		inward.y = 0.0
		edges.append(edge)
		stations.append(_stations[cursor])
		directions.append(inward.normalized())
		cursor = (cursor + 1) % (apron.size() - 1)
	edges.append(_v(pits[0][0]))
	stations.append(_stations[first])
	var pit_entry_inward := _v(pits[0][-1])-_v(pits[0][0])
	pit_entry_inward.y = 0.0
	directions.append(pit_entry_inward.normalized())
	var distances: Array[float] = [0.0]
	for i in range(1, edges.size()):
		distances.append(distances[-1] + Vector2(edges[i].x - edges[i-1].x, edges[i].z - edges[i-1].z).length())
	var inner: Array[Vector3] = []
	for i in range(edges.size()):
		var width := 13.0 * _verge_ease((distances[-1] - distances[i]) / 85.0)
		# Orange reference line: draw the T4 wall toward the apron before the
		# bridge, then retain the smooth taper into the existing pit-entry edge.
		if stations[i] >= 1220.0:
			width *= 1.0 - 0.72 * _verge_ease((stations[i]-1220.0)/140.0)
		# Join the rear edge of pit paving rather than stepping sideways from
		# the apron to the pit boundary at the last row.
		width += pit_entry_inward.length() * (1.0-_verge_ease((distances[-1]-distances[i])/40.0))
		inner.append(edges[i] + directions[i] * width)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(edges.size() - 1):
		_tarmac_triangle(surface, edges[i], edges[i+1], inner[i+1])
		_tarmac_triangle(surface, edges[i], inner[i+1], inner[i])
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/phoenix/grass.gdshader")
	grass.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	_finish(surface, "BackstretchGrassVerge", grass, true)
	var wall_edge: Array[Vector3] = []
	for i in range(1, inner.size() - 1): wall_edge.append(inner[i])
	return wall_edge

func _reprofile_turn4(boundary: Array[Vector3], apron: Array) -> void:
	# Replace the outward bow between the bridge and pit-entry rear boundary
	# with a smooth, nearly straight sweep following the revised orange mark.
	var start := 0
	var finish := 0
	var start_error := INF
	var end_error := INF
	for i in range(boundary.size()):
		var station := _stations[_nearest_row(apron,boundary[i])]
		if absf(station-1350.0) < start_error:
			start_error = absf(station-1350.0)
			start = i
		if absf(station-1475.0) < end_error:
			end_error = absf(station-1475.0)
			finish = i
	var indices: Array[int] = [start]
	var lengths: Array[float] = [0.0]
	var cursor := start
	while cursor != finish:
		var next := (cursor+1)%boundary.size()
		lengths.append(lengths[-1]+boundary[cursor].distance_to(boundary[next]))
		indices.append(next)
		cursor = next
	var a := boundary[start]
	var d := boundary[finish]
	var handle := a.distance_to(d)*0.25
	var b := a+(boundary[(start+1)%boundary.size()]-boundary[posmod(start-1,boundary.size())]).normalized()*handle
	var c := d-(boundary[(finish+1)%boundary.size()]-boundary[posmod(finish-1,boundary.size())]).normalized()*handle
	var paving := SurfaceTool.new()
	paving.begin(Mesh.PRIMITIVE_TRIANGLES)
	var original := boundary.duplicate()
	for i in range(indices.size()-1):
		var j := i+1
		var old_a: Vector3 = original[indices[i]]
		var old_b: Vector3 = original[indices[j]]
		var p := a.bezier_interpolate(b,c,d,lengths[i]/lengths[-1])
		var q := a.bezier_interpolate(b,c,d,lengths[j]/lengths[-1])
		# Match pavement height at both edges of the added apron.
		p.y = old_a.y
		q.y = old_b.y
		_tarmac_triangle(paving,old_a,old_b,q)
		_tarmac_triangle(paving,old_a,q,p)
		boundary[indices[i]] = p
		boundary[indices[j]] = q
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://content/tracks/phoenix/road_asphalt.gdshader")
	_finish(paving,"Turn4PitEntryPaving",asphalt,true)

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
	var dressing := Node3D.new()
	dressing.name = "PeriodInfield"
	dressing.set_script(preload("res://content/tracks/phoenix/infield.gd"))
	add_child(dressing)
	dressing.build(plateau, floor_height, boundary, get_node("InfieldTarmac").mesh.get_faces())
	asphalt.shader = preload("res://content/tracks/phoenix/infield_surface.gdshader")
	asphalt.set_shader_parameter("layout_mask",dressing.surface_mask)

func _tarmac_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).y > 0.0:
		var swap := b
		b = c
		c = swap
	for p in [a, b, c]:
		surface.set_uv(Vector2(p.x, p.z))
		surface.add_vertex(p)

func _build_walls(boundary: Array[Vector3], pit_rear_segments: int) -> void:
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
	var distance := 0.0
	for i in range(boundary.size()):
		var j := (i + 1) % boundary.size()
		var up := Vector3.UP * 1.05
		var end := distance + inner[i].distance_to(inner[j])
		_quad(surface, inner[i], inner[j], inner[j] + up, inner[i] + up, Vector2(distance,0),Vector2(end,1.05))
		_quad(surface, back[j], back[i], back[i] + up, back[j] + up, Vector2(end,0),Vector2(distance,1.05))
		_quad(surface, inner[i] + up, inner[j] + up, back[j] + up, back[i] + up,Vector2(distance,1.05),Vector2(end,1.55))
		distance = end
	_finish(surface, "InteriorWalls", _white_concrete(), true)
	_build_inner_fence(inner,back,pit_rear_segments)

func _build_inner_fence(front: Array[Vector3], back: Array[Vector3], pit_rear_segments: int) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := SurfaceTool.new()
	steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distance := 0.0
	var next_post := 0.0
	for i in range(front.size()):
		# Keep the concrete rear pit wall, without mesh, rails or posts above
		# the pit-lane section. The rest of the interior fence is retained.
		if i < pit_rear_segments: continue
		var j := (i+1)%front.size()
		var a := (front[i]+back[i])*.5+Vector3.UP*1.05
		var b := (front[j]+back[j])*.5+Vector3.UP*1.05
		var shoulder_a := a+Vector3.UP*2.1
		var shoulder_b := b+Vector3.UP*2.1
		var top_a := shoulder_a+Vector3.UP*.6+(front[i]-back[i]).normalized()*.4
		var top_b := shoulder_b+Vector3.UP*.6+(front[j]-back[j]).normalized()*.4
		var length := a.distance_to(b)
		_quad(mesh,a,b,shoulder_b,shoulder_a,Vector2(distance,0),Vector2(distance+length,2.1))
		_quad(mesh,shoulder_a,shoulder_b,top_b,top_a,Vector2(distance,2.1),Vector2(distance+length,2.82))
		for pair in [[a,b],[shoulder_a,shoulder_b],[top_a,top_b]]: _beam(steel,pair[0],pair[1],.022)
		while next_post < distance+length:
			var t := (next_post-distance)/length
			_beam(steel,a.lerp(b,t),shoulder_a.lerp(shoulder_b,t),.055)
			_beam(steel,shoulder_a.lerp(shoulder_b,t),top_a.lerp(top_b,t),.055)
			next_post += 4.0
		distance += length
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/phoenix/catch_fence.gdshader")
	_finish(mesh,"InnerCatchFence",wire)
	_finish(steel,"InnerFencePostsAndRails",_material(Color("727b80")))

func _white_concrete() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/phoenix/white_concrete.gdshader")
	return material

func _pit_wall_point(apron: Array, station: float) -> Vector3:
	var s := fposmod(station,_lap)
	var i := 0
	while i < _stations.size()-2 and _stations[i+1] < s: i += 1
	var t := inverse_lerp(_stations[i],_stations[i+1],s)
	var inside := _v(apron[i][0]).lerp(_v(apron[i+1][0]),t)
	var edge := _v(apron[i][-1]).lerp(_v(apron[i+1][-1]),t)
	# Interpolate the actual apron skin so the wall foot follows its crossfall.
	var previous := inside
	var previous_distance := 0.0
	for column in range(1,apron[i].size()):
		var point := _v(apron[i][column]).lerp(_v(apron[i+1][column]),t)
		var distance := Vector2(point.x-inside.x,point.z-inside.z).length()
		if distance >= PIT_WALL_LATERAL:
			return previous.lerp(point,inverse_lerp(previous_distance,distance,PIT_WALL_LATERAL))
		previous = point
		previous_distance = distance
	return edge

func _build_pit_wall(apron: Array) -> void:
	var points: Array[Vector3] = []
	var end := _lap+PIT_WALL_END
	var station := PIT_WALL_START
	while station < end:
		points.append(_pit_wall_point(apron,station))
		station += 2.0
	points.append(_pit_wall_point(apron,end))
	var front: Array[Vector3] = []
	var back: Array[Vector3] = []
	for i in range(points.size()):
		var tangent := points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]
		var side := Vector3(-tangent.z,0,tangent.x).normalized()*0.25
		front.append(points[i]-side)
		back.append(points[i]+side)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distance := 0.0
	var up := Vector3.UP*PIT_WALL_HEIGHT
	for i in range(points.size()-1):
		var j := i+1
		var next := distance+points[i].distance_to(points[j])
		_quad(surface,front[i],front[j],front[j]+up,front[i]+up,Vector2(distance,0),Vector2(next,PIT_WALL_HEIGHT))
		_quad(surface,back[j],back[i],back[i]+up,back[j]+up,Vector2(next,0),Vector2(distance,PIT_WALL_HEIGHT))
		_quad(surface,front[i]+up,front[j]+up,back[j]+up,back[i]+up,Vector2(distance,PIT_WALL_HEIGHT),Vector2(next,PIT_WALL_HEIGHT+.5))
		distance = next
	# Close both exposed noses; collision and visual use this same mesh.
	_quad(surface,front[0],front[0]+up,back[0]+up,back[0],Vector2(0,0),Vector2(0.5,PIT_WALL_HEIGHT))
	_quad(surface,back[-1],back[-1]+up,front[-1]+up,front[-1],Vector2(0,0),Vector2(0.5,PIT_WALL_HEIGHT))
	_finish(surface,"PitWall",_white_concrete(),true)

func _build_fence(rows: Array) -> void:
	var caution_lights := preload("res://content/tracks/caution_lights.gd").new()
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
			caution_lights.mount_at_post(next_post, base + Vector3.UP * 2.4, inward_a.lerp(inward_b, t))
			next_post += 4.0
		distance += segment
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/phoenix/catch_fence.gdshader")
	wire.set_shader_parameter("outer_fence", true)
	_finish(mesh, "OutsideCatchFence", wire)
	_finish(steel, "FencePostsAndRails", _material(Color("727b80")))
	caution_lights.build(self)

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
		if title in ["InfieldTarmac","Turn4PitEntryPaving"]: instance.get_child(0).set_meta("drivable_surface", true)

func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.9
	return material

func _v(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])
