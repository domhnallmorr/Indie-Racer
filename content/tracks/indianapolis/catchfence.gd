@tool
extends "res://content/tracks/mile_oval/grandstands/catchfence.gd"
## Reuse the Mile Oval steelwork and wire mesh over the entire Indianapolis outer wall.
const LAP := 4023.36
var _wall: Array = []

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var inner_wall: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall":
			_wall = strip.rows
		elif strip.name == "InnerWall":
			inner_wall = strip.rows
	if not _wall.is_empty():
		_build_fence(0.0,LAP,true)
	if not inner_wall.is_empty():
		_build_turn_four_fence(inner_wall)

func _build_turn_four_fence(rows: Array) -> void:
	# A low access fence behind the inner wall marks the road-course enclosure.
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("848b87")
	steel.roughness = .8
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/mile_oval/grandstands/catchfence.gdshader")
	var posts := SurfaceTool.new()
	posts.begin(Mesh.PRIMITIVE_TRIANGLES)
	posts.set_material(steel)
	var panels := SurfaceTool.new()
	panels.begin(Mesh.PRIMITIVE_TRIANGLES)
	panels.set_material(wire)
	var fence := Node3D.new()
	fence.name = "TurnFourInfieldFence"
	add_child(fence)
	const HEIGHT := 1.85
	var first := roundi(2942.0/LAP*(rows.size()-1))
	var last := roundi(3304.0/LAP*(rows.size()-1))
	var previous := Vector3.ZERO
	var length := 0.0
	for i in range(first,last+1,2):
		var front := _vertex(rows[i][0])
		var rear := _vertex(rows[i][1])
		var inward := (rear-front).slide(Vector3.UP).normalized()
		rear += inward*1.25
		rear.y = -.18
		_beam(posts,rear,rear+Vector3.UP*(HEIGHT+.06),.042)
		if i > first:
			var end := length+rear.distance_to(previous)
			var vertices := [previous,rear,previous+Vector3.UP*HEIGHT,rear+Vector3.UP*HEIGHT]
			var uv := [Vector2(length,0),Vector2(end,0),Vector2(length,HEIGHT),Vector2(end,HEIGHT)]
			for index in [0,2,1,1,2,3]:
				panels.set_uv(uv[index])
				panels.add_vertex(vertices[index])
			_beam(posts,vertices[2],vertices[3],.024)
			length = end
		previous = rear
	for surface in [posts,panels]:
		surface.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.name = "PostsAndRails" if surface == posts else "ChainLink"
		mesh.mesh = surface.commit()
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fence.add_child(mesh)

func _point(s: float, height: float) -> Vector3:
	var at := fposmod(s,LAP)/LAP*(_wall.size()-1)
	var i := int(at)
	var blend := at-i
	# OuterWall's top vertices are [2] (track side) and [3] (outside).
	var inner_top := _vertex(_wall[i][2]).lerp(_vertex(_wall[i+1][2]),blend)
	var outer_top := _vertex(_wall[i][3]).lerp(_vertex(_wall[i+1][3]),blend)
	var outward := outer_top-inner_top
	outward.y = 0
	outward = outward.normalized()
	var overhang := maxf(0.0,height-2.8)*.65
	return (inner_top+outer_top)*.5+Vector3.UP*height-outward*overhang

func _vertex(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

