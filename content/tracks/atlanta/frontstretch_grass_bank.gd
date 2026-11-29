@tool
extends Node3D
## Earth continuation after the main stand, measured along the outside wall.
const LENGTH_M := 180.0
const START_HEIGHT_M := 23.3 * .5 # Half the grandstand's upper seating deck.
const GROUND_Y := -.16
var wall_points: Array[Vector3] = []
var outward_vectors: Array[Vector3] = []
var crest_points: Array[Vector3] = []
var floodlight_points: Array[Vector3] = []

func build(data: Dictionary, start_x: float) -> void:
	var wall: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall": wall = strip.rows
	var route := Curve3D.new()
	route.bake_interval = 1.0
	var started := false
	var length := 0.0
	var previous := Vector3.ZERO
	for i in range(wall.size()-1):
		var a := _v(wall[i][0])
		var b := _v(wall[i+1][0])
		if not started:
			if a.z < 50 or a.x > start_x or b.x < start_x: continue
			previous = a.lerp(b,inverse_lerp(a.x,b.x,start_x))
			route.add_point(previous)
			started = true
		length += Vector2(b.x-previous.x,b.z-previous.z).length()
		route.add_point(b)
		previous = b
		if length > LENGTH_M+4: break
	# Use horizontal distance so banking height does not shorten the bank.
	var base_height := route.get_point_position(0).y
	for i in range(route.point_count):
		var p := route.get_point_position(i)
		p.y = 0
		route.set_point_position(i,p)
	var profile := [Vector2(0,0),Vector2(12,.45),Vector2(28,1),
		Vector2(42,1),Vector2(58,.5),Vector2(76,0)]
	var rows: Array = []
	for i in range(91):
		var distance := LENGTH_M*i/90.0
		var p := route.sample_baked(distance)
		var direction := (route.sample_baked(distance+.2)-route.sample_baked(maxf(0,distance-.2))).normalized()
		var outward := Vector3(-direction.z,0,direction.x)
		wall_points.append(p)
		outward_vectors.append(outward)
		var height := (base_height+START_HEIGHT_M-GROUND_Y)*(1.0-distance/LENGTH_M)
		# Narrow the earthwork toward the outside wall as its height falls.
		# Keep the starting cross-section flush with the grandstand end.
		var progress := distance/LENGTH_M
		var setback := lerpf(7.0,3.0,progress)
		var width_scale := lerpf(1.0,.2,progress)
		var row: Array[Vector3] = []
		for section in profile:
			var vertex: Vector3 = p+outward*(setback+section.x*width_scale)
			vertex.y = GROUND_Y+height*section.y
			row.append(vertex)
		rows.append(row)
		crest_points.append(row[2])
		floodlight_points.append((row[2]+row[3])*.5)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rows.size()-1):
		for j in range(profile.size()-1):
			for vertex in [rows[i][j],rows[i+1][j],rows[i+1][j+1],rows[i][j],rows[i+1][j+1],rows[i][j+1]]:
				surface.set_smooth_group(0)
				surface.add_vertex(vertex)
	# Close the exposed starting face alongside the grandstand.
	for j in range(profile.size()-1):
		var a: Vector3 = rows[0][j]
		var b: Vector3 = rows[0][j+1]
		var c := Vector3(a.x,GROUND_Y,a.z)
		var d := Vector3(b.x,GROUND_Y,b.z)
		for vertex in [a,b,c,b,d,c]:
			surface.set_smooth_group(-1)
			surface.add_vertex(vertex)
	surface.generate_normals()
	var bank := MeshInstance3D.new()
	bank.name = "GrassBank"
	bank.mesh = surface.commit()
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/homestead/ground_surface.gdshader")
	grass.set_shader_parameter("base_color",Color("697648"))
	grass.set_shader_parameter("secondary_color",Color("85835b"))
	bank.material_override = grass
	add_child(bank)
	if not Engine.is_editor_hint(): bank.create_trimesh_collision()

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
