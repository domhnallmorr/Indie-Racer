@tool
extends Node3D
## Early-2000s Richmond interpretation. See README.md for period evidence.
## Seating dimensions are authored; native road and pit data remain untouched.
var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _stand_offset := 12.0
var _stand_lift := 0.0

func build(data: Dictionary) -> void:
	var apron: Array = []
	var pits: Array = []
	for strip in data.strips:
		match str(strip.name):
			"OuterWall": _wall = strip.rows
			"Apron": apron = strip.rows
			"PitRoad": pits = strip.rows
	_distances.append(0.0)
	for i in range(1,_wall.size()):
		var delta := _v(_wall[i][0])-_v(_wall[i-1][0])
		_length += Vector2(delta.x,delta.z).length()
		_distances.append(_length)
	for pair in [["Concrete","7c817b"],
		["Steel","76817e"],["DarkSteel","4d5958"],["Cream","b7b6a7"],
		["Roof","8e9b98"],["Glass","344b55"],["White","d6d4c6"],
		["Blue","365b7b"],["Red","8d4340"],["Rubber","282e30"],
		["Foliage","354e33"],["Leaves","4c6341"],["Bark","615747"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 1.0
		material.metallic_specular = 0.05
		_materials[pair[0]] = material
	var bleachers := ShaderMaterial.new()
	bleachers.shader = preload("res://content/tracks/richmond/bleachers.gdshader")
	_materials["Seats"] = bleachers
	_materials["Grass"] = preload("res://content/tracks/richmond/surface_materials.gd").grounds()
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/richmond/catch_fence.gdshader")
	_materials["Wire"] = wire
	_build_infield(apron,pits,data.get("infield_boundary",[]))
	_build_paddock()
	# Distances follow the OUTSIDE wall from the imported finish line.
	# The finish line is offset toward turn four, not at the oval's midpoint.
	_build_stand("Capital",-120.0,-5.0,34)
	_build_stand("Commonwealth",0.0,155.0,36)
	_build_stand("Veranda",160.0,219.0,36)
	_build_stand("DogwoodTurnOne",225.0,376.0,44)
	_build_stand("DogwoodTurnTwo",381.0,533.0,44)
	_build_stand("HenricoBackstretch",539.0,862.0,36)
	_build_stand("OldDominionTurnThree",869.0,1040.0,32)
	_build_stand("ColonialTurnFour",1047.0,_length-126.0,30)
	# The demolished Henrico upper tier is retained for this period setting.
	_build_stand("HenricoTower",572.0,832.0,22,50.0,18.0)
	_build_suites("DogwoodSuites",258.0,480.0,52.0,20.0)
	_build_suites("OldVerandaPressBox",166.0,211.0,44.0,17.0)
	_build_suites("CapitalSuites",-110.0,-18.0,42.0,16.0)
	_build_fence()
	_build_outer_verge()
	_build_lights()
	_build_scoreboard()
	_build_trees()
	_builders.clear()
	_wall.clear()
	_distances.clear()

func _begin_group(title: String) -> void:
	_group = Node3D.new()
	_group.name = title
	add_child(_group)
	_builders.clear()

func _builder(key: String) -> SurfaceTool:
	if not _builders.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Keep the surface material as well as the instance override: the shared
		# static batcher appends mesh surfaces into its combined geometry.
		surface.set_material(_materials[key])
		_builders[key] = surface
	return _builders[key]

func _commit(collision_key := "") -> void:
	for key in _builders:
		var surface: SurfaceTool = _builders[key]
		surface.generate_normals()
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = surface.commit()
		instance.material_override = _materials[key]
		_group.add_child(instance)
		if key in ["Wire", "Grass"]:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key == collision_key and not Engine.is_editor_hint():
			instance.create_trimesh_collision()
	_builders.clear()

func _v(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])

func _quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uv0 := Vector2.ZERO, uv1 := Vector2.ONE) -> void:
	var builder := _builder(key)
	var points := [a, b, c, d]
	var uvs := [uv0, Vector2(uv1.x, uv0.y), uv1, Vector2(uv0.x, uv1.y)]
	for i in [0, 2, 1, 0, 3, 2]:
		builder.set_uv(uvs[i])
		builder.add_vertex(points[i])

func _triangle(key: String, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).y > 0.0:
		var swap := b
		b = c
		c = swap
	var builder := _builder(key)
	for p in [a, b, c]:
		builder.set_uv(Vector2(p.x, p.z))
		builder.add_vertex(p)

func _box(key: String, center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var x := basis.x * size.x * 0.5
	var y := basis.y * size.y * 0.5
	var z := basis.z * size.z * 0.5
	_quad(key, center-x+y-z, center-x+y+z, center+x+y+z, center+x+y-z)
	_quad(key, center-x-y+z, center-x-y-z, center+x-y-z, center+x-y+z)
	_quad(key, center-x-y-z, center-x+y-z, center+x+y-z, center+x-y-z)
	_quad(key, center+x-y+z, center+x+y+z, center-x+y+z, center-x-y+z)
	_quad(key, center-x-y+z, center-x+y+z, center-x+y-z, center-x-y-z)
	_quad(key, center+x-y-z, center+x+y-z, center+x+y+z, center+x-y+z)

func _beam(key: String, a: Vector3, b: Vector3, radius: float) -> void:
	var direction := (b - a).normalized()
	var across := direction.cross(Vector3.UP)
	if across.length_squared() < 0.01: across = direction.cross(Vector3.RIGHT)
	across = across.normalized() * radius
	var other := direction.cross(across).normalized() * radius
	var offsets := [across+other, -across+other, -across-other, across-other]
	for i in range(4):
		var j := (i + 1) % 4
		_quad(key, a+offsets[i], b+offsets[i], b+offsets[j], a+offsets[j])

func _frame(distance: float) -> Dictionary:
	var s := fposmod(distance, _length)
	var i := clampi(_distances.bsearch(s) - 1, 0, _wall.size() - 2)
	var t := (s - _distances[i]) / (_distances[i + 1] - _distances[i])
	var base := _v(_wall[i][0]).lerp(_v(_wall[i + 1][0]), t)
	var inside := _v(_wall[i][1]).lerp(_v(_wall[i + 1][1]), t)
	var outward := base - inside
	outward.y = 0.0
	outward = outward.normalized()
	return {"base": base, "out": outward}

func _stand_point(s: float, depth: float, height: float) -> Vector3:
	var frame := _frame(s)
	return frame.base + frame.out * (_stand_offset + depth) + Vector3.UP * (height + _stand_lift)

func _row_depth(row: int) -> float:
	return row*0.82 + (2.2 if row >= 18 else 0.0)

func _build_stand(title: String, start: float, end: float, rows: int,
		offset := 12.0, lift := 0.0) -> void:
	_begin_group(title)
	_stand_offset = offset
	_stand_lift = lift
	_group.set_meta("rows",rows)
	_group.set_meta("start_distance_m",start)
	_group.set_meta("end_distance_m",end)
	_group.set_meta("period","early_2000s")
	var bays := ceili((end-start)/11.0)
	var bay_width := (end-start)/bays
	var depth := _row_depth(rows)
	var top := 1.2+rows*0.40
	for bay in range(bays):
		var s0 := start+bay*bay_width
		var s1 := s0+bay_width
		for row in range(rows):
			var d0 := _row_depth(row)
			var d1 := d0+0.82
			var h := 1.2+row*0.40
			# Metered, filtered row bands keep aluminium bleachers readable from
			# the cockpit without thousands of shimmering thin bench edges.
			_quad("Seats",_stand_point(s0,d0,h),_stand_point(s0,d1,h+0.40),
				_stand_point(s1,d1,h+0.40),_stand_point(s1,d0,h),Vector2(row,0),Vector2(row+1,1))
			if row == 17:
				_quad("Concrete",_stand_point(s0,d1,h+0.40),_stand_point(s0,d1+2.2,h+0.40),
					_stand_point(s1,d1+2.2,h+0.40),_stand_point(s1,d1,h+0.40))
			if row%6 == 0:
				_beam("Steel",_stand_point(s0,d0,h),_stand_point(s0,d0,h+1.05),0.035)
		# A middle aisle, rear catwalk, perimeter rails and an exposed frame.
		_quad("Concrete",_stand_point(s0,depth,top),_stand_point(s0,depth+1.8,top),
			_stand_point(s1,depth+1.8,top),_stand_point(s1,depth,top))
		for d in [0.0,depth+1.8]:
			var h := 1.2 if d == 0.0 else top
			for rail in [0.6,1.05]:
				_beam("Steel",_stand_point(s0,d,h+rail),_stand_point(s1,d,h+rail),0.032)
			_beam("Steel",_stand_point(s0,d,h),_stand_point(s0,d,h+1.05),0.045)
		for d in [0.6,depth*0.5,depth+1.0]:
			var seating_depth: float = d-(2.2 if d > 18.0*0.82 else 0.0)
			var h := 1.2+minf(seating_depth/0.82,rows)*0.40-0.45
			var upper := _stand_point(s0,d,h)
			var foot := Vector3(upper.x,-0.12,upper.z)
			_beam("DarkSteel",foot,upper,0.13)
			_box("Concrete",foot+Vector3.UP*0.25,Vector3(1.0,0.5,1.0))
			_beam("Steel",foot+Vector3.UP*0.5,_stand_point(s1,d,h),0.06)
		_beam("DarkSteel",_stand_point(s0,0,0.7),_stand_point(s0,depth,top-0.6),0.12)
		_beam("Steel",_stand_point(s0,0,2.25),_stand_point(s0,depth,top+1.05),0.035)
	# Seal the end frames with rails instead of leaving unsupported last bays.
	for s in [start,end]:
		_beam("Steel",_stand_point(s,0,2.25),_stand_point(s,depth,top+1.05),0.04)
	_commit()

func _build_suites(title: String, start: float, end: float, offset: float, height: float) -> void:
	_begin_group(title)
	_stand_offset = offset
	_stand_lift = 0.0
	var bays := ceili((end-start)/10.0)
	var span := (end-start)/bays
	for bay in range(bays):
		var s := start+(bay+0.5)*span
		var frame := _frame(s)
		var out: Vector3 = frame.out
		var basis := Basis(Vector3(out.z,0,-out.x),Vector3.UP,out)
		var center := _stand_point(s,0,height+1.8)
		_box("Cream",center,Vector3(span+0.1,3.6,7.0),basis)
		_box("Glass",center-out*3.54+Vector3.UP*0.25,Vector3(span-0.6,1.8,0.08),basis)
		_box("DarkSteel",center+Vector3.UP*1.98,Vector3(span+0.4,0.35,7.6),basis)
		for d in [-2.4,2.4]:
			var upper: Vector3 = center+out*d-Vector3.UP*1.8
			_beam("DarkSteel",Vector3(upper.x,-0.1,upper.z),upper,0.19)
		for x in [-span*0.28,0.0,span*0.28]:
			_box("Cream",center+basis.x*x-out*3.59+Vector3.UP*0.25,Vector3(0.12,1.9,0.10),basis)
		if title == "OldVerandaPressBox":
			_beam("Steel",center+Vector3.UP*2.9-basis.x*span*0.5-out*3.4,
				center+Vector3.UP*2.9+basis.x*span*0.5-out*3.4,0.035)
	_commit()

func _label(text: String, position_: Vector3, pixels: float, yaw: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = pixels
	label.position = position_
	label.rotation.y = yaw
	label.modulate = Color("eee8cc")
	label.outline_size = 2
	_group.add_child(label)

func _build_fence() -> void:
	_begin_group("CatchFencing")
	var distance := 0.0
	var next_post := 0.0
	for i in range(_wall.size()-1):
		var a := (_v(_wall[i][2])+_v(_wall[i][3]))*0.5
		var b := (_v(_wall[i+1][2])+_v(_wall[i+1][3]))*0.5
		var segment := a.distance_to(b)
		var inward_a := (_v(_wall[i][1])-_v(_wall[i][0])).normalized()
		var inward_b := (_v(_wall[i+1][1])-_v(_wall[i+1][0])).normalized()
		var shoulder_a := a+Vector3.UP*2.7
		var shoulder_b := b+Vector3.UP*2.7
		var top_a := shoulder_a+Vector3.UP*0.9+inward_a*0.6
		var top_b := shoulder_b+Vector3.UP*0.9+inward_b*0.6
		_quad("Wire",a,b,shoulder_b,shoulder_a,Vector2(distance,0),Vector2(distance+segment,2.7))
		_quad("Wire",shoulder_a,shoulder_b,top_b,top_a,Vector2(distance,2.7),Vector2(distance+segment,3.78))
		for pair in [[a,b],[shoulder_a,shoulder_b],[top_a,top_b]]:
			_beam("Steel",pair[0],pair[1],0.022)
		while next_post < distance+segment:
			var t := (next_post-distance)/segment
			_beam("Steel",a.lerp(b,t),shoulder_a.lerp(shoulder_b,t),0.055)
			_beam("Steel",shoulder_a.lerp(shoulder_b,t),top_a.lerp(top_b,t),0.055)
			next_post += 4.0
		distance += segment
	_group.set_meta("post_spacing_m",4.0)
	_commit()

func _nearest_row(rows: Array, point: Vector3) -> int:
	var best := 0
	var distance := INF
	for i in range(rows.size()-1):
		var delta := _v(rows[i][-1])-point
		delta.y = 0
		if delta.length_squared() < distance:
			distance = delta.length_squared()
			best = i
	return best

func _build_infield(apron: Array, pits: Array, imported_boundary: Array = []) -> void:
	_begin_group("Infield")
	var boundary: Array[Vector3] = []
	# Use the back of pit road, then the apron around the rest of the oval.
	# This preserves both merge lanes and the full pit stall footprint.
	if not imported_boundary.is_empty():
		for p in imported_boundary: boundary.append(_v(p))
	else:
		for row in pits: boundary.append(_v(row[-1]))
		var first := _nearest_row(apron,_v(pits[0][0]))
		var last := _nearest_row(apron,_v(pits[-1][0]))
		var cursor := (last+1) % (apron.size()-1)
		while cursor != first:
			boundary.append(_v(apron[cursor][-1]))
			cursor = (cursor+1) % (apron.size()-1)
	var plateau: Array[Vector3] = []
	var polygon := PackedVector2Array()
	for p in boundary:
		var flat := p*0.89
		flat.y = 0.12
		plateau.append(flat)
		polygon.append(Vector2(flat.x,flat.z))
	for i in range(boundary.size()):
		var j := (i+1) % boundary.size()
		_triangle("Grass",boundary[i],boundary[j],plateau[j])
		_triangle("Grass",boundary[i],plateau[j],plateau[i])
	var indices := Geometry2D.triangulate_polygon(polygon)
	for i in range(0,indices.size(),3):
		_triangle("Grass",plateau[indices[i]],plateau[indices[i+1]],plateau[indices[i+2]])
	_commit("Grass")

func _garage(base: Vector3, width: float, depth: float) -> void:
	_box("Cream",base+Vector3.UP*2.2,Vector3(width,4.4,depth))
	for side in [-1.0,1.0]:
		var a := base+Vector3(-width*0.5-0.6,4.55,side*(depth*0.5+0.6))
		var b := base+Vector3(width*0.5+0.6,4.55,side*(depth*0.5+0.6))
		var c := base+Vector3(width*0.5+0.6,5.5,0)
		var d := base+Vector3(-width*0.5-0.6,5.5,0)
		if side < 0: _quad("Roof",a,d,c,b)
		else: _quad("Roof",a,b,c,d)
		_box("DarkSteel",base+Vector3(0,4.2,side*(depth*0.5+0.05)),Vector3(width,0.5,0.16))
		for i in range(int(width/6)):
			var x := -width*0.5+3+i*6
			_box("Glass",base+Vector3(x,1.65,side*(depth*0.5+0.025)),Vector3(4.3,3.3,0.06))

func _build_outer_verge() -> void:
	_begin_group("OuterVerge")
	for i in range(_wall.size()-1):
		var a := _v(_wall[i][0])
		var b := _v(_wall[i+1][0])
		var out_a := (a-_v(_wall[i][1])).normalized()
		var out_b := (b-_v(_wall[i+1][1])).normalized()
		var c := b+out_b*10
		var d := a+out_a*10
		c.y = -0.18
		d.y = -0.18
		_triangle("Grass",a,b,c)
		_triangle("Grass",a,c,d)
	_commit()

func _build_paddock() -> void:
	_begin_group("Paddock")
	# The old utilitarian infield predates the 2018 fan-zone redevelopment.
	_garage(Vector3(111,0.12,18),81.0,14.0)
	_garage(Vector3(111,0.12,52),81.0,14.0)
	_garage(Vector3(-125,0.12,27),52.0,16.0)
	_box("Cream",Vector3(26,3.2,15),Vector3(26,6.2,17))
	_box("Roof",Vector3(26,6.5,15),Vector3(27,0.3,18))
	for x in range(15,39,4):
		_box("Glass",Vector3(x,3.8,6.43),Vector3(2.8,2.1,0.08))
	_label("MEDIA CENTER",Vector3(26,5.8,6.35),0.011,PI)
	for row in range(2):
		for i in range(8):
			var center := Vector3(-69.0+i*13.0,0.12,-36.0+row*36.0)
			var colour: String = ["White","Blue","White","Red"][i%4]
			_box(colour,center+Vector3.UP*2.0,Vector3(3.0,3.7,14.0))
			_box("Roof",center+Vector3.UP*3.92,Vector3(3.1,0.16,14.1))
			_box("Cream",center+Vector3(0,1.6,9.5),Vector3(2.8,2.7,4.1))
			_box("Glass",center+Vector3(0,2.2,11.59),Vector3(2.35,0.85,0.07))
			for z in [-4.7,4.7,9.2]:
				for side in [-1.0,1.0]:
					_box("Rubber",center+Vector3(side*1.5,0.55,z),Vector3(0.28,1.0,1.1))
	# Fuel canopy, small utility tanks, and a modest victory-lane shelter.
	_box("Blue",Vector3(54,5.0,-51),Vector3(23,0.55,10))
	for x in [44.0,64.0]:
		for z in [-54.0,-48.0]:
			_beam("White",Vector3(x,0.12,z),Vector3(x,4.8,z),0.10)
	for x in [47.0,52.0,57.0]:
		_box("White",Vector3(x,1.2,-51),Vector3(1.1,2.1,0.7))
	_box("Cream",Vector3(-38,1.4,61),Vector3(17,2.6,8))
	_box("Roof",Vector3(-38,2.9,61),Vector3(18,0.35,9))
	_commit()

func _build_scoreboard() -> void:
	_begin_group("PeriodScoringPylon")
	var base := Vector3(-16,0.12,67)
	_box("DarkSteel",base+Vector3.UP*12.0,Vector3(2.3,24,2.3))
	_box("Blue",base+Vector3.UP*24.0,Vector3(5.2,2.0,3.7))
	for side in [-1.0,1.0]:
		var yaw := 0.0 if side > 0 else PI
		_label("RICHMOND",base+Vector3(0,24.1,side*1.91),0.007,yaw)
		_label("LAP  001\n\n01  01\n02  04\n03  08\n04  12\n05  21",base+Vector3(0,15.0,side*1.18),0.012,yaw)
	# Track name on the backstretch wall, facing approaching infield cameras.
	var frame := _frame(690.0)
	var wall_point: Vector3 = frame.base-frame.out*0.54+Vector3.UP*0.61
	_label("RICHMOND INTERNATIONAL RACEWAY",wall_point,0.014,atan2(-frame.out.x,-frame.out.z))
	_group.get_child(_group.get_child_count()-1).modulate = Color("244c74")
	_commit()

func _build_lights() -> void:
	_begin_group("TrackLighting")
	for i in range(24):
		var frame := _frame(float(i)/24.0*_length)
		var base: Vector3 = frame.base+frame.out*7.5
		base.y = -0.1
		var top := base+Vector3.UP*29
		_beam("Steel",base,top,0.16)
		_box("Concrete",base+Vector3.UP*0.5,Vector3(1.0,1.0,1.0))
		var out: Vector3 = frame.out
		var across := Vector3(out.z,0,-out.x)
		var basis := Basis(across,Vector3.UP,out)
		for row in range(2):
			_beam("DarkSteel",top-across*1.6+Vector3.UP*row,top+across*1.6+Vector3.UP*row,0.075)
			for col in [-1.1,0.0,1.1]:
				var lamp: Vector3 = top+across*col+Vector3.UP*row
				_box("DarkSteel",lamp,Vector3(0.8,0.6,0.65),basis)
				_box("White",lamp-out*0.34,Vector3(0.65,0.45,0.06),basis)
	_commit()

func _build_trees() -> void:
	var forest := Node3D.new()
	forest.name = "SurroundingWoodland"
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2001
	var poses: Array[Transform3D] = []
	for i in range(1400):
		var angle := rng.randf_range(-PI,PI)
		var spread := rng.randf_range(1.0,1.65)
		var p := Vector3(cos(angle)*385*spread,-0.15,sin(angle)*310*spread)
		# Keep a break for the entrance/fairground side of the facility.
		if p.z < -270 and absf(p.x) < 220: continue
		var height := rng.randf_range(8.0,17.0)
		poses.append(Transform3D(Basis.IDENTITY.scaled(Vector3(height*0.45,height,height*0.45)),p))
	for layer in range(3):
		var mesh: PrimitiveMesh
		if layer == 0:
			var trunk := CylinderMesh.new()
			trunk.top_radius = 0.035
			trunk.bottom_radius = 0.06
			trunk.height = 0.5
			trunk.radial_segments = 5
			mesh = trunk
		else:
			var crown := SphereMesh.new()
			crown.radius = 0.58 if layer == 1 else 0.44
			crown.height = 0.62 if layer == 1 else 0.53
			crown.radial_segments = 7
			crown.rings = 3
			mesh = crown
		mesh.material = _materials[["Bark","Foliage","Leaves"][layer]]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = poses.size()
		for i in range(poses.size()):
			var pose := poses[i]
			pose.origin += Vector3.UP*pose.basis.y.length()*[0.25,0.57,0.80][layer]
			multimesh.set_instance_transform(i,pose)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		forest.add_child(instance)

