@tool
extends "res://content/tracks/phoenix/front_grandstands.gd"
## Approximate pre-2006 Bobby Allison stand: curved bleachers, upper suites,
## broad projecting roof and exposed end stair/steelwork from the 2001 reference.
## Reuses the batched box/beam helpers; no collision on spectator scenery.
var _wall: Array = []
var _banking: Array = []
var _left := Transform3D.IDENTITY
var _right := Transform3D.IDENTITY
const BAY_COUNT := 8
const BAY_LENGTH := 13.5
const START_STATION := 347.5
const SUITE_BAYS := 4

func build(data: Dictionary) -> void:
	var wall: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall": wall = strip.rows
	for entry in [["deck","9b9c95"],["red","a83c34"],["yellow","dbb83e"],["blue","397ca8"],["steel","626a69"],
		["cladding","c6c3b0"],["glass","263b46"],["trim","81918e"],["roof","adae9f"]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(entry[1])
		mat.roughness = 0.85
		if entry[0] == "glass":
			mat.roughness = 0.3
			mat.metallic = 0.25
		_materials[entry[0]] = mat
	# Use source stations for placement so the stand tracks the Turn 2 curve.
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/banking.json"))
	_wall = wall
	_banking = banking.samples
	for bay in range(BAY_COUNT):
		var station := START_STATION + (bay+0.5) * BAY_LENGTH
		_placement = _station_pose(station)
		_left = _station_pose(station-BAY_LENGTH/2)
		_right = _station_pose(station+BAY_LENGTH/2)
		_bay(bay)
	for key in _groups:
		var instance := MeshInstance3D.new()
		instance.name = "Turn2_"+str(key)
		_groups[key].generate_normals()
		instance.mesh = _groups[key].commit()
		instance.material_override = _materials[key]
		add_child(instance)
	_groups.clear()

func _station_pose(station: float) -> Transform3D:
	var index := 0
	while index < _banking.size()-2 and float(_banking[index+1].distance_m) < station:
		index += 1
	var t := inverse_lerp(float(_banking[index].distance_m),float(_banking[index+1].distance_m),station)
	var edge := _v(_wall[index][0]).lerp(_v(_wall[index+1][0]),t)
	var inside := _v(_wall[index][1]).lerp(_v(_wall[index+1][1]),t)
	var outward := edge-inside
	outward.y = 0.0
	outward = outward.normalized()
	var origin := edge+outward*11.0
	origin.y = 3.8
	return Transform3D(Basis(Vector3.UP.cross(outward),Vector3.UP,outward),origin)

func _span_box(key: String, y: float, z: float, height: float, depth: float, inset := 0.0) -> void:
	# Shared bay boundaries make a continuous curved deck without overlapping
	# coplanar boxes or gaps as the stand crosses the curve/straight transition.
	var box := BoxMesh.new()
	box.size = Vector3(1,height,depth)
	var arrays := box.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index in range(vertices.size()):
		var p := vertices[index]
		var t := lerpf(inset,1.0-inset,p.x+0.5)
		var local := Vector3(0,y+p.y,z+p.z)
		vertices[index] = (_left*local).lerp(_right*local,t)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	# Keep all contributions indexed, like the inherited _box helper. Mixing
	# add_vertex with append_from left the swept decks out of the index buffer.
	_surface(key).append_from(mesh,0,Transform3D.IDENTITY)

func _bay(number: int) -> void:
	for row in range(36):
		var z := row*0.95
		var y := 1.0+row*0.61
		var width := 15.5+z*0.10
		# Bottom nine red, middle eighteen yellow, upper nine blue.
		var colour := "red" if row < 9 else ("yellow" if row < 27 else "blue")
		_span_box("deck",y,z,0.18,0.95)
		_span_box(colour,y-0.305,z-0.475,0.61,0.08)
		_span_box(colour,y+0.40,z+0.12,0.12,0.42,0.05)
		_span_box(colour,y+0.64,z+0.32,0.40,0.08,0.05)
		_box("deck",Vector3(width/2-0.6,y-0.28,z-0.24),Vector3(1.2,0.13,0.48))
	_span_box("deck",22.8,35.5,0.3,3.3)
	# Suites occupy the first half, nearest Turn 1; the far half is open seating.
	if number < SUITE_BAYS:
		_span_box("cladding",28.0,36.4,9.8,10.5)
		for floor_index in range(2):
			var y := 25.4+floor_index*4.4
			_span_box("glass",y,31.08,2.8,0.12,0.012)
			_span_box("trim",y-1.55,30.95,0.28,0.35)
			for x in [-6.0,-3.0,0.0,3.0,6.0]:
				_box("trim",Vector3(x,y,30.95),Vector3(0.12,2.85,0.3))
		_span_box("roof",33.2,34.5,0.65,16.0)
		_span_box("trim",32.5,26.7,1.2,0.35)
	else:
		_rail(Vector3(-9,23,36.8),Vector3(9,23,36.8))
	for x in [-7.0,7.0]:
		_bar(Vector3(x,-3.7,33.5),Vector3(x,23.3,33.5),0.3)
		_bar(Vector3(x,0.0,0.0),Vector3(x,22.8,35),0.24)
		_bar(Vector3(x,-3.7,16),Vector3(x,11.0,16),0.22)
	_bar(Vector3(-8,-3.7,40),Vector3(8,23,40),0.18)
	_bar(Vector3(8,-3.7,40),Vector3(-8,23,40),0.18)
	_rail(Vector3(-8,1.2,-0.7),Vector3(8,1.2,-0.7))
	if number == 0 or number == BAY_COUNT-1:
		var side := -1.0 if number == 0 else 1.0
		_rail(Vector3(side*9,1,0),Vector3(side*11,23,35))
		# Open end stair tower, with alternating flights and landings.
		var flights := 8 if number == 0 else 6
		var rise := 4.55 if number == 0 else 4.4
		for flight in range(flights):
			var bottom := -3.6+flight*rise
			var direction := 1.0 if flight%2 == 0 else -1.0
			for step in range(14):
				_box("deck",Vector3(side*13,bottom+step*rise/14.0,36+direction*(step*0.35-2.3)),Vector3(2.5,0.13,0.36))
			_box("deck",Vector3(side*13,bottom+rise,36+direction*2.6),Vector3(3.5,0.2,1.8))
			_rail(Vector3(side*14.3,bottom,36-direction*2.3),Vector3(side*14.3,bottom+rise,36+direction*2.6))
		for z in [32.5,39.5]:
			_bar(Vector3(side*14.5,-3.7,z),Vector3(side*14.5,-3.6+flights*rise,z),0.25)
