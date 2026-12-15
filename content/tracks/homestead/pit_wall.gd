@tool
extends Node3D
## Main-straight separator: distances are measured inward from the outer wall.
const OFFSET := 30.0
const WIDTH := .45
const HEIGHT := 0.55
const GRASS_START := 24.0
const START_X := -210.0
const END_X := 195.0
var track_faces: Array[Vector3] = []
var outer_points: Array[Vector3] = []

func build(data: Dictionary, verge_material: Material, turf_blades: Node3D) -> void:
	var rows: Array = []
	for strip in data.strips:
		if strip.name != "OuterWall": continue
		for row in strip.rows:
			var p := _v(row[1])
			if p.z > 190 and p.x >= START_X and p.x <= END_X:
				rows.append(row)
	rows.sort_custom(func(a: Array,b: Array) -> bool: return float(a[1][0]) < float(b[1][0]))
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://content/tracks/homestead/wall.gdshader")
	paint.set_shader_parameter("concrete",preload("res://content/tracks/kansas/textures/concrete.png"))
	wall.set_material(paint)
	var grass := SurfaceTool.new()
	grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	grass.set_material(verge_material)
	var sections: Array = []
	var verge: Array = []
	for row in rows:
		var outer := _v(row[1])
		if not outer_points.is_empty() and outer.distance_to(outer_points[-1]) < .01: continue
		var inward := outer-_v(row[0])
		inward.y = 0
		inward = inward.normalized()
		var front := outer+inward*OFFSET
		# The imported frontstraight pit paving is flat at 0.25 m.
		front.y = .25
		var back := front+inward*WIDTH
		sections.append([front,front+Vector3.UP*HEIGHT,back+Vector3.UP*HEIGHT,back])
		track_faces.append(front)
		outer_points.append(outer)
		# Feather the grass to a narrow tip at each open pit-access end.
		var taper := smoothstep(0,14,minf(outer.x-START_X,END_X-outer.x))
		var edge := outer+inward*lerpf(OFFSET-.12,GRASS_START,taper)
		edge.y = .29
		verge.append([edge,Vector3(front.x,.29,front.z)])
	for i in range(sections.size()-1):
		for j in range(4):
			_quad(wall,sections[i][j],sections[i+1][j],sections[i+1][(j+1)%4],sections[i][(j+1)%4],false)
		_quad(grass,verge[i][0],verge[i+1][0],verge[i+1][1],verge[i][1],true)
		turf_blades.add_verge(verge[i][0], verge[i+1][0], verge[i+1][1], verge[i][1])
	for index in [0,sections.size()-1]:
		var ring: Array = sections[index]
		_quad(wall,ring[0],ring[1],ring[2],ring[3],false)
	for entry in [["ConcretePitWall",wall],["GrassVerge",grass]]:
		var mesh := MeshInstance3D.new()
		mesh.name = entry[0]
		entry[1].generate_normals()
		mesh.mesh = entry[1].commit()
		add_child(mesh)
		if entry[0] == "ConcretePitWall" and not Engine.is_editor_hint():
			mesh.create_trimesh_collision()
			var shape: ConcavePolygonShape3D = mesh.get_child(0).get_child(0).shape
			shape.backface_collision = true
		if entry[0] == "GrassVerge":
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _quad(builder: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3, turf: bool) -> void:
	for p in [a,c,b,a,d,c]:
		builder.set_uv(Vector2(p.x,p.z) if turf else Vector2(p.x,p.y-.25))
		builder.add_vertex(p)

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
