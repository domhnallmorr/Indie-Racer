extends Node3D
## Race-day picnic groups on the infield viewing banks.

# Track station and depth into the bank, both in metres.
const SITES := [
	Vector2(2182,19), Vector2(2195,23), Vector2(2221,16), Vector2(2236,21),
	Vector2(2272,19), Vector2(2298,16), Vector2(2321,20),
	Vector2(2174,17), Vector2(2248,19.5), Vector2(2262,22.5),
	Vector2(2284,17.5), Vector2(2311,19.5),
	Vector2(2346,17), Vector2(2365,21), Vector2(2390,18), Vector2(2411,16),
	Vector2(2430,22), Vector2(2460,19), Vector2(2481,16), Vector2(2502,21),
	Vector2(2531,17), Vector2(2552,20), Vector2(2576,18), Vector2(2600,21),
]
const SHIRTS := ["bf4634","426fa3","e2d9c2","ce9c39","467b70","912d46","878e91"]
const SKIN := ["76472e","ad7852","d59a70","e7b08b"]
const FABRIC := ["9a3e34","3c668a","aa803c","356d63"]
const FRAME := "a2a29a"

var _bank: Dictionary
var _mesh: SurfaceTool
var _mesh_origin := Vector3.ZERO
var _pose := Transform3D.IDENTITY
var _box_arrays: Array
var _head_arrays: Array
var _rng := RandomNumberGenerator.new()

func _prepare(bank: Dictionary,seed_value: int) -> StandardMaterial3D:
	_bank = bank
	_rng.seed = seed_value
	_box_arrays = BoxMesh.new().surface_get_arrays(0)
	var head := SphereMesh.new()
	head.radius = .5
	head.height = 1.0
	head.radial_segments = 8
	head.rings = 4
	_head_arrays = head.surface_get_arrays(0)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = .92
	return material

func build(bank: Dictionary, sites: Array = SITES) -> void:
	var material := _prepare(bank,20010527)
	for i in range(sites.size()):
		_mesh = SurfaceTool.new()
		_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		_mesh.set_material(material)
		_mesh_origin = _sample(sites[i])
		_group(sites[i],i)
		var group := MeshInstance3D.new()
		group.name = "Group%d" % (i+1)
		group.mesh = _mesh.commit()
		group.position = _mesh_origin
		add_child(group)
	_mesh = null
	_bank = {}

# Additional groups use shared meshes, so the bank can fill on race day
# without creating a node per person or putting a blanket on the footpath.
func build_crowd(bank: Dictionary,fill: float) -> void:
	var material := _prepare(bank,19880529)
	var poses := [[],[],[],[],[],[],[],[]]
	for i in range(160):
		var s := 2165.0+i*3.48+_rng.randf_range(-.37,.37)
		for depth in [10.1,12.7,15.2,17.8,20.5,23.1,25.9,28.5]:
			if _rng.randf() > fill: continue
			if depth > 13 and depth < 24:
				var taken := false
				for picnic in SITES:
					if absf(s-picnic.x) < 5 and absf(depth-picnic.y) < 4: taken = true
				if taken or _rng.randf() < .24: continue
			if depth > 24 and (i%6 == 0 or s > 2615): continue
			if depth > 24:
				var path := false
				for crossing in [2189,2225,2263,2308,2378,2462,2557]:
					if absf(s-crossing) < 3: path = true
				if path: continue
			_place(Vector2(s+_rng.randf_range(-.26,.26),depth+_rng.randf_range(-.74,.74)),_rng.randf_range(-.28,.28))
			poses[_rng.randi_range(0,7)].append(_pose)
	for group in range(poses.size()):
		if poses[group].is_empty(): continue
		_mesh = SurfaceTool.new()
		_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		_mesh.set_material(material)
		for i in range(2+group%2):
			_pose = Transform3D(Basis(Vector3.UP,_rng.randf_range(-.25,.25)),Vector3((i-1)*.84,0,_rng.randf_range(-.15,.15)))
			var seated := (group+i)%3 == 0
			if seated: _chair(FABRIC[group%4])
			_fan(seated)
		if group == 2:
			_pose = Transform3D.IDENTITY
			_box(Vector3(.73,.18,.1),Vector3(.51,.36,.33),"b83a33")
			_box(Vector3(.73,.38,.1),Vector3(.54,.075,.36),"eee6da")
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = _mesh.commit()
		instances.instance_count = poses[group].size()
		for i in range(instances.instance_count): instances.set_instance_transform(i,poses[group][i])
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
	_mesh = null
	_bank = {}

func _group(site: Vector2, index: int) -> void:
	var side := 1.0 if index%2 == 0 else -1.0
	var blanket := site+Vector2(-side*1.35,1.4)
	var blanket_size := Vector2(_rng.randf_range(1.7,2.4),_rng.randf_range(1.4,1.9))
	_blanket(blanket,blanket_size,_rng.randf_range(-.45,.45),FABRIC[index%FABRIC.size()])
	if index%3 == 0:
		_blanket(site+Vector2(side*2.85,2.1),Vector2(1.75,1.45),-.26,FABRIC[(index+1)%FABRIC.size()])
	for i in range(1+index%3):
		var seat := site+Vector2(side*(.15+i*.95),_rng.randf_range(-.05,.60))
		_place(seat,_rng.randf_range(-.39,.39))
		_chair(FABRIC[(index+i)%FABRIC.size()])
		if i == 0 or index%3 != 1:
			_fan(true)
	var standing := [Vector2(-2.10,-.85),Vector2(-.95,-.6),Vector2(2.85,-.35),Vector2(-2.8,1.7)]
	for i in range(3+index%2):
		var spot: Vector2 = standing[i]
		var feet := site+Vector2(side*spot.x+_rng.randf_range(-.24,.24),spot.y+_rng.randf_range(-.26,.26))
		_place(feet,_rng.randf_range(-.60,.60))
		_fan(false)

func _place(at: Vector2, angle: float) -> void:
	var ground := _sample(at)
	var toward_track := ground-_sample(at+Vector2(0,1))
	toward_track.y = 0.0
	_pose = Transform3D(Basis.looking_at(toward_track).rotated(Vector3.UP,angle),ground)

func _chair(fabric: String) -> void:
	for side in [-.27,.27]:
		_bar(Vector3(side,-.025,-.27),Vector3(side,.46,.24),.036,FRAME)
		_bar(Vector3(side,-.025,.26),Vector3(side,.48,-.23),.036,FRAME)
		_bar(Vector3(side,.43,.20),Vector3(side,.97,.33),.036,FRAME)
		_bar(Vector3(side,.61,-.22),Vector3(side,.63,.24),.047,FRAME)
	_box(Vector3(0,.44,0),Vector3(.51,.033,.46),fabric)
	_bar(Vector3(0,.47,.21),Vector3(0,.94,.33),.50,fabric,.035)

func _fan(seated: bool) -> void:
	var shirt: String = SHIRTS[_rng.randi_range(0,SHIRTS.size()-1)]
	var skin: String = SKIN[_rng.randi_range(0,SKIN.size()-1)]
	var trousers := "34445a" if _rng.randf() < .62 else "8a785f"
	var size := _rng.randf_range(.89,1.08)
	var torso_y := .75 if seated else 1.14
	var head_y := 1.15 if seated else 1.58
	var head_z := .11 if seated else 0.0
	_pose.basis = _pose.basis.scaled_local(Vector3(size,1.0 if seated else size,size))
	_box(Vector3(0,torso_y,head_z),Vector3(.38,.47,.23),shirt)
	_primitive(_head_arrays,Transform3D(Basis.from_scale(Vector3(.23,.27,.22)),
		Vector3(0,head_y,head_z)),skin)
	if _rng.randf() < .45:
		_box(Vector3(0,head_y+.105,head_z-.038),Vector3(.25,.07,.29),shirt)
	else:
		_box(Vector3(0,head_y+.106,head_z+.016),Vector3(.19,.064,.175),"3b3028")
	for side in [-1.0,1.0]:
		var x: float = side*.108
		var knee := Vector3(x,.45,-.28) if seated else Vector3(x,.48,-.025)
		var hip := Vector3(x,.48,.10) if seated else Vector3(x,.95,.015)
		var ankle := Vector3(x,.08,-.32 if seated else .03*side)
		_bar(hip,knee,.16,trousers)
		_bar(knee,ankle,.13,trousers)
		_box(ankle+Vector3(0,-.035,-.054),Vector3(.142,.09,.22),"373733")
		var shoulder := Vector3(side*.22,torso_y+.17,head_z)
		var elbow := Vector3(side*.248,torso_y-.045,head_z)
		var hand := Vector3(side*.21,torso_y-.18,-.21 if seated else -.055)
		_bar(shoulder,elbow,.115,shirt)
		_bar(elbow,hand,.085,skin)

func _blanket(at: Vector2, size: Vector2, angle: float, fabric: String) -> void:
	# Small strips follow the rendered bank and put the pattern above the turf.
	var stripes := [0.0,.07,.16,.50,.84,.93,1.0]
	for i in range(stripes.size()-1):
		var left: float = (stripes[i]-.5)*size.x
		var right: float = (stripes[i+1]-.5)*size.x
		var colour := Color("ddd1b1") if i in [1,4] else Color(fabric)
		for row in range(3):
			var front := (row/3.0-.5)*size.y
			var back := ((row+1)/3.0-.5)*size.y
			var corners := [Vector2(left,front),Vector2(right,front),
				Vector2(right,back),Vector2(left,back)]
			for corner in [0,2,1,0,3,2]:
				_mesh.set_color(colour.srgb_to_linear())
				_mesh.set_normal(Vector3.UP)
				_mesh.add_vertex(_sample(at+corners[corner].rotated(angle))-_mesh_origin+Vector3.UP*.021)

func _sample(at: Vector2) -> Vector3:
	# Match the diagonal used by track.gd's rendered and collidable bank strip.
	var rows: Array = _bank.rows
	var row := inverse_lerp(_bank.start_m,_bank.end_m,at.x)*(rows.size()-1)
	var i := floori(row)
	var j := floori(at.y)
	var along := row-i
	var depth := at.y-j
	var a := _v(rows[i][j])
	var c := _v(rows[i+1][j+1])
	if along >= depth:
		return a*(1.0-along)+_v(rows[i+1][j])*(along-depth)+c*depth
	return a*(1.0-depth)+_v(rows[i][j+1])*(depth-along)+c*along

func _v(point: Array) -> Vector3:
	return Vector3(point[0],point[1],point[2])

func _box(center: Vector3, size: Vector3, colour: String) -> void:
	_primitive(_box_arrays,Transform3D(Basis.from_scale(size),center),colour)

func _bar(a: Vector3, b: Vector3, width: float, colour: String, depth: float = -1.0) -> void:
	var axis := (b-a).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	var basis := Basis(side,axis,side.cross(axis)).scaled_local(Vector3(width,a.distance_to(b),width if depth < 0 else depth))
	_primitive(_box_arrays,Transform3D(basis,(a+b)*.5),colour)

func _primitive(arrays: Array, local_pose: Transform3D, colour: String) -> void:
	var transform := _pose*local_pose
	transform.origin -= _mesh_origin
	var normals := transform.basis.inverse().transposed()
	var tint := Color(colour).srgb_to_linear()
	for index in arrays[Mesh.ARRAY_INDEX]:
		_mesh.set_color(tint)
		_mesh.set_normal((normals*arrays[Mesh.ARRAY_NORMAL][index]).normalized())
		_mesh.add_vertex(transform*arrays[Mesh.ARRAY_VERTEX][index])
