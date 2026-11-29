@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Former Elliott grandstand, approximated from the supplied 2008 reference.
## Sample the actual outer wall so the seating and suite band wrap Turn 3.
const BAY_WIDTH := 14.0
const BASE_HEIGHT := 8.8
var floodlight_mounts: Array[Transform3D] = []
var _frames: Array[Transform3D] = []

func build(data: Dictionary) -> void:
	for entry in [["deck","929996"],["seats","c4c8c5"],["steel","a6aeaa"],
		["supports","68746f"],["cream","c5bca4"],["glass","2e4143"],
		["roof","aaa99d"],["lamps","dedecb"]]:
		_material(entry[0],entry[1])
	_materials.glass.roughness = .35
	var wall: Array = []
	for strip in data.strips:
		if strip.name != "OuterWall": continue
		for row in strip.rows:
			var p := _v(row[0])
			if p.x < -258.0 and p.z < 10.0: wall.append(row)
	if wall.size() < 2: return
	var distances := PackedFloat32Array([0.0])
	for i in range(1,wall.size()):
		distances.append(distances[-1]+_v(wall[i][0]).distance_to(_v(wall[i-1][0])))
	var count := maxi(1,roundi(distances[-1]/BAY_WIDTH))
	for i in range(count+1):
		_frames.append(_frame_at(wall,distances,distances[-1]*float(i)/count))
	for bay in range(count): _bay(bay)
	_finish()

func _frame_at(wall: Array,distances: PackedFloat32Array,distance: float) -> Transform3D:
	var index := 0
	while index < wall.size()-2 and distances[index+1] < distance: index += 1
	var blend := inverse_lerp(distances[index],distances[index+1],distance)
	var outer := _v(wall[index][0]).lerp(_v(wall[index+1][0]),blend)
	var inner := _v(wall[index][1]).lerp(_v(wall[index+1][1]),blend)
	var outward := (outer-inner)*Vector3(1,0,1)
	outward = outward.normalized()
	var origin := outer+outward*9.0
	origin.y = BASE_HEIGHT
	return Transform3D(Basis(Vector3.UP.cross(outward),Vector3.UP,outward),origin)

func _bay(bay: int) -> void:
	var a := _frames[bay]
	var b := _frames[bay+1]
	var outward := (a.basis.z+b.basis.z).normalized()
	_placement = Transform3D(Basis(Vector3.UP.cross(outward),Vector3.UP,outward),(a.origin+b.origin)*.5)
	# Shared end frames keep neighboring curved decks and roofs flush.
	for row in range(48):
		var z := row*.85+(2.8 if row >= 24 else 0.0)
		var y := row*.48
		_arc_box("deck",a,b,y,z,.85,.14)
		_arc_box("deck",a,b,y-.24,z-.425,.10,.48)
		_arc_box("seats",a,b,y+.34,z+.14,.42,.12,.75)
		_arc_box("seats",a,b,y+.57,z+.38,.08,.21,.75)
		var edge := a.origin+a.basis.z*(z-.22)+a.basis.x*.38
		_box("deck",_placement.affine_inverse()*edge+Vector3.UP*(y-.21),Vector3(.75,.12,.42))
	_arc_box("deck",a,b,11.3,21.375,3.65,.22)
	_arc_box("deck",a,b,23.0,44.0,3.0,.22)
	var half_width := a.origin.distance_to(b.origin)*.5
	_rail(Vector3(-half_width,0,-.5),Vector3(half_width,0,-.5))
	# Aisle handrails follow the splayed bay edge rather than a straight grid.
	for ends in [[Vector3(0,0,0),Vector3(0,11.1,19.55)],
		[Vector3(0,11.5,23.2),Vector3(0,22.6,42.75)]]:
		var p: Vector3 = _placement.affine_inverse()*(a.origin+a.basis.z*ends[0].z+a.basis.x*.35)+Vector3.UP*ends[0].y
		var q: Vector3 = _placement.affine_inverse()*(a.origin+a.basis.z*ends[1].z+a.basis.x*.35)+Vector3.UP*ends[1].y
		_rail(p,q)
	# Open steelwork is particularly prominent from the banked racing line.
	for z in [0.0,20.5,44.0]:
		var left: Vector3 = _placement.affine_inverse()*(a.origin+a.basis.z*z)
		var right: Vector3 = _placement.affine_inverse()*(b.origin+b.basis.z*z)
		var height: float = z*.52
		for point in [left,right]:
			_beam("steel",point+Vector3.DOWN*(BASE_HEIGHT+.2),point+Vector3.UP*height,.25)
		_beam("supports",left-Vector3.UP*(BASE_HEIGHT-.2),right+Vector3.UP*height,.17)
		_beam("supports",right-Vector3.UP*(BASE_HEIGHT-.2),left+Vector3.UP*height,.17)
		_beam("steel",left+Vector3.UP*height,right+Vector3.UP*height,.22)
	for edge in [a,b]:
		var low: Vector3 = _placement.affine_inverse()*edge.origin
		var high: Vector3 = _placement.affine_inverse()*(edge.origin+edge.basis.z*44)+Vector3.UP*23
		_beam("supports",low,high,.30)
	# Single glazed suite tier, elevated above the rear seating on slender posts.
	for x in [-half_width,half_width]:
		_beam("steel",Vector3(x,20.8,38),Vector3(x,28,38),.28)
		_beam("steel",Vector3(x,-BASE_HEIGHT,51),Vector3(x,35,51),.32)
	_arc_box("supports",a,b,27.7,45,16,.40)
	_arc_box("cream",a,b,31.6,45,14,7.4)
	_arc_box("glass",a,b,30.5,37.88,.16,4.5)
	_arc_box("cream",a,b,28.2,37.64,.48,.24)
	_arc_box("cream",a,b,34.0,37.70,.60,2.2)
	_arc_box("roof",a,b,35.5,45,15,.25)
	for mullion in range(9):
		var blend := float(mullion)/8.0
		var direction := a.basis.z.lerp(b.basis.z,blend)
		var p := a.origin.lerp(b.origin,blend)+direction*37.70
		var local := _placement.affine_inverse()*p
		_box("steel",local+Vector3.UP*30.5,Vector3(.08,4.6,.22))
	if bay % 4 == 0:
		# A rear stair tower and roof fixtures break up the long curved silhouette.
		for step in range(48):
			_box("deck",Vector3(-5.5+step*.23,step*.48,48),Vector3(.25,.13,2.5))
		_rail(Vector3(-5.5,0,46.85),Vector3(5.3,22.56,46.85))
	if bay % 2 == 0:
		var mount := _placement
		mount.origin = _placement*Vector3(0,35.625,39)
		floodlight_mounts.append(mount)
	var center := (_frames.size()-1)/2
	var words := ["SPEEDWAY","MOTOR","ATLANTA"]
	if bay >= center-1 and bay <= center+1:
		var sign := Label3D.new()
		sign.name = "ElliottFasciaLettering"+str(bay)
		sign.text = words[bay-center+1]
		sign.font_size = 128
		sign.pixel_size = .017
		sign.outline_size = 0
		sign.modulate = Color("8e342d")
		sign.transform = _placement*Transform3D(Basis(Vector3.UP,PI),Vector3(0,34.05,37.25))
		add_child(sign)

func _arc_box(key: String,a: Transform3D,b: Transform3D,y: float,z: float,depth: float,height: float,inset := 0.0) -> void:
	# Warp a box between the two wall-normal frames. The rear edge widens with
	# the bend, avoiding overlapping rectangular seating bays and roof seams.
	var box := BoxMesh.new()
	box.size = Vector3(1,height,depth)
	var arrays := box.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var margin := inset/a.origin.distance_to(b.origin)
	for i in range(vertices.size()):
		var p := vertices[i]
		var blend := lerpf(margin,1.0-margin,p.x+.5)
		var outward := a.basis.z.lerp(b.basis.z,blend)
		vertices[i] = a.origin.lerp(b.origin,blend)+outward*(z+p.z)+Vector3.UP*(y+p.y)
		var basis := Basis(Vector3.UP.cross(outward).normalized(),Vector3.UP,outward.normalized())
		normals[i] = basis*normals[i]
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_surface(key).append_from(mesh,0,Transform3D.IDENTITY)

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
