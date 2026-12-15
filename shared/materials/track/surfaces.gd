@tool
extends RefCounted
## Visual attributes for oval strips. Rows run from the outer to the inner edge.
## The source positions stay untouched, including on variable-width banking.
const STONE = preload("res://content/tracks/kansas/textures/asphalt.png")
const CONCRETE = preload("res://content/tracks/kansas/textures/concrete.png")
const GRASS = preload("res://content/tracks/kansas/textures/grass.png")
const QUAD := [
	Vector2i(0,0), Vector2i(1,1), Vector2i(1,0),
	Vector2i(0,0), Vector2i(0,1), Vector2i(1,1),
]

static func point(p: Array) -> Vector2:
	return Vector2(p[0],p[2])

static func stations(rows: Array, column := 0) -> PackedFloat32Array:
	var result := PackedFloat32Array([0.0])
	for i in range(1,rows.size()):
		result.append(result[-1]+point(rows[i][column]).distance_to(point(rows[i-1][column])))
	return result

static func turn_weight(rows: Array, i: int, radius: float) -> float:
	var count := rows.size()-1
	var center := point(rows[i][0])
	var a := center-point(rows[posmod(i-8,count)][0])
	var b := point(rows[(i+8)%count][0])-center
	return clampf(absf(a.angle_to(b))*radius/maxf((a.length()+b.length())*.5,.01),0.0,1.0)

# The recorded line and road have different sampling intervals. Project once
# at construction, then interpolate fractions in the existing road triangles.
static func groove_fractions(rows: Array, track_id: String) -> PackedFloat32Array:
	var lap: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/%s/ai/race_line.json" % track_id))
	var line := Curve2D.new()
	for sample in lap.points:
		line.add_point(point(sample))
	var result := PackedFloat32Array()
	for row in rows:
		var inner := point(row[-1])
		var across := point(row[0])-inner
		var groove := line.get_closest_point(inner+across*.5)
		result.append(clampf((groove-inner).dot(across)/across.length_squared(),0.0,1.0))
	return result

# UV2 on the track-facing wall quad only. One plus curvature distinguishes a
# clean straight from a cap, rear face or pit wall (all zero).
static func wall_profile(rows: Array, material: ShaderMaterial, distance := PackedFloat32Array()) -> PackedVector2Array:
	if distance.is_empty(): distance = stations(rows,1)
	var length := distance[-1]
	var result := PackedVector2Array()
	material.set_shader_parameter("contact_cells",Vector2(roundf(length/20.7),roundf(length/12.65)))
	for i in range(rows.size()):
		result.append(Vector2(distance[i]/length,1.0+turn_weight(rows,i,length*.08)))
	return result

static func turf(base: Color, dry: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/homestead/ground_surface.gdshader")
	material.set_shader_parameter("surface_kind", 1)
	material.set_shader_parameter("turf_detail", GRASS)
	material.set_shader_parameter("base_color", base)
	material.set_shader_parameter("secondary_color", dry)
	return material

static func painted_wall(tint: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shared/materials/track/painted_wall.gdshader")
	material.set_shader_parameter("wall_paint",tint)
	material.set_shader_parameter("concrete",CONCRETE)
	return material

static func paving(tone: Vector3, racing: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shared/materials/track/oval_asphalt.gdshader")
	material.set_shader_parameter("aggregate",STONE)
	material.set_shader_parameter("road_tone" if racing else "apron_tone",tone)
	material.set_shader_parameter("racing_surface",racing)
	return material

# Draw only existing strip triangles. Stations and groove positions are material
# inputs, never a replacement for the source road or its collision surface.
static func build_strip(builder: SurfaceTool, data: Dictionary, track_id: String, material: ShaderMaterial) -> void:
	var rows: Array = data.rows
	var racing: bool = data.name == "RacingSurface"
	var outer: bool = data.name == "OuterWall"
	var wall: bool = outer or str(data.name).begins_with("PitWall") or data.name == "InnerWall"
	builder.set_material(material)
	var distance := stations(rows,1 if outer else 0) if wall or racing else PackedFloat32Array()
	var profile := wall_profile(rows,material,distance) if outer else PackedVector2Array()
	var groove := groove_fractions(rows,track_id) if racing else PackedFloat32Array()
	var turns := PackedFloat32Array()
	if racing:
		for i in range(rows.size()):
			turns.append(turn_weight(rows,i,distance[-1]*.08))
	for i in range(rows.size()-1):
		for j in range(rows[i].size()-1):
			for corner: Vector2i in QUAD:
				var k := i+corner.x
				var row: Array = rows[k]
				var v: Array = row[j+corner.y]
				if racing:
					var inner := point(row[-1])
					var across := point(row[0])-inner
					builder.set_uv(Vector2(distance[k],(point(v)-inner).dot(across.normalized())))
					builder.set_uv2(Vector2(turns[k],across.length()))
					builder.set_color(Color(0,groove[k],0))
				elif wall:
					builder.set_uv(Vector2(distance[k],v[1]-row[1 if outer else 0][1]))
					builder.set_uv2(profile[k] if outer and j == 1 else Vector2.ZERO)
				else:
					builder.set_uv(point(v))
				builder.add_vertex(Vector3(v[0],v[1],v[2]))
