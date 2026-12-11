@tool
extends Node3D
## Early-2000s Richmond interpretation. See README.md for period evidence.
## Seating dimensions are authored; native road and pit data remain untouched.
const CROWD_SHIRTS := ["9a4239", "48648a", "c0b49a", "b39759", "48635c", "4b4851", "9ea5a8", "a66b42"]
const STARTER := preload("res://content/tracks/phoenix/textures/track_marshal.png")
const SURFACE_MATERIALS := preload("res://content/tracks/richmond/surface_materials.gd")
const TRANSPORTERS := preload("res://content/tracks/mile_oval/transporters/transporters.gd")
const UTILITY_CARTS := preload("res://content/tracks/homestead/paddock_vehicles.gd")
const WOODLAND_TREE := preload("res://content/tracks/mile_oval/trees/trees.gd")
const WOODLAND_VARIANTS := [0, 1, 2, 5, 7, 8]
const ACCESS_AREAS := [
	{"station": 23.0, "half_width": 42.0, "depth": 75.0},
	{"station": 454.0, "half_width": 27.0, "depth": 55.0},
	{"station": 760.0, "half_width": 50.0, "depth": 98.0},
	{"station": 1185.0, "half_width": 25.0, "depth": 43.0},
]

var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _stand_offset := 12.0
var _stand_lift := 0.0
var _crowd_material: ShaderMaterial
var _starter_light: OmniLight3D

func build(data: Dictionary, lighting: Node3D) -> void:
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
		["PitPaint","a49161"],["DarkBlue","243940"],["GarageInterior","242a2b"],
		["LitGlass","4e5658"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 1.0
		material.metallic_specular = 0.05
		_materials[pair[0]] = material
	var bleachers := ShaderMaterial.new()
	bleachers.shader = preload("res://content/tracks/richmond/bleachers.gdshader")
	_materials["Seats"] = bleachers
	_materials["Grass"] = SURFACE_MATERIALS.grounds()
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/richmond/catch_fence.gdshader")
	_materials["Wire"] = wire
	_materials["LitGlass"].emission_enabled = true
	_materials["LitGlass"].emission = Color("d9b685")
	_materials["LitGlass"].emission_energy_multiplier = 0.0
	for pair in [["LandmarkNavy", "1a344f"], ["LandmarkIvory", "e5dfc8"],
			["LandmarkAmber", "e6a14e"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 0.9
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 0.0
		_materials[pair[0]] = material
	_materials["LampFaces"] = lighting.lamp_faces
	_materials["ServicePaving"] = SURFACE_MATERIALS.paving(false,0.96)
	_materials["ConcourseAsphalt"] = SURFACE_MATERIALS.paving(false,1.08)
	var concourse_concrete := SURFACE_MATERIALS.grounds(false)
	concourse_concrete.set_shader_parameter("all_concrete",true)
	_materials["ConcourseConcrete"] = concourse_concrete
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
	_build_lights(lighting.sources)
	_build_flag_stand()
	_build_suntrust_sign()
	_build_signs()
	_build_scoreboard()
	_build_service_roads()
	_build_trees()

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

func show_race_crowd() -> void:
	_crowd_material = ShaderMaterial.new()
	_crowd_material.shader = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
	var sections := {
		"Capital": 0.58, "Commonwealth": 0.82, "Veranda": 0.60, "DogwoodTurnOne": 0.65,
		"DogwoodTurnTwo": 0.58, "HenricoBackstretch": 0.29, "OldDominionTurnThree": 0.24,
		"ColonialTurnFour": 0.37,
	}
	for section in sections:
		_build_crowd(get_node(section), sections[section])

func set_race_light(night: float) -> void:
	var exposure := 1.0 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0.76
	_crowd_material.set_shader_parameter("light_level", lerpf(0.78, 0.51, night) * exposure)
	_materials["Seats"].set_shader_parameter("race_light", lerpf(0.22, 0.15, night))
	_materials["LitGlass"].emission_energy_multiplier = lerpf(0.30, 0.48, night)
	_materials["LandmarkNavy"].emission_energy_multiplier = lerpf(0.16, 0.38, night)
	_materials["LandmarkIvory"].emission_energy_multiplier = lerpf(0.11, 0.23, night)
	_materials["LandmarkAmber"].emission_energy_multiplier = lerpf(0.26, 0.46, night)
	_starter_light.light_energy = lerpf(0.45, 0.85, night)

func _build_crowd(stand: Node3D, fill: float) -> void:
	var rng := RandomNumberGenerator.new()
	var start: float = stand.get_meta("start_distance_m")
	var end: float = stand.get_meta("end_distance_m")
	var rows: int = stand.get_meta("rows")
	rng.seed = 2001 + roundi(start * 191)
	_stand_offset = 12.0
	_stand_lift = 0.0
	var bays := ceili((end - start) / 11.0)
	var bay_width := (end - start) / bays
	var seats := floori((bay_width - 1.65) / 0.86)
	var poses: Array[Transform3D] = []
	for bay in range(bays):
		var section_fill := fill * rng.randf_range(0.40, 1.18)
		for row in range(rows):
			var row_fill := section_fill * lerpf(1.0, 0.55, float(row) / rows)
			for seat in range(seats):
				if rng.randf() > row_fill:
					continue
				var station := start + (bay + 0.5) * bay_width + (seat - (seats - 1) * 0.5) * 0.86
				var out: Vector3 = _frame(station).out
				var basis := Basis(out.cross(Vector3.UP), Vector3.UP, -out)
				basis = basis.scaled_local(Vector3(rng.randf_range(0.92, 1.06), rng.randf_range(0.90, 1.10), 1.0))
				var center := _stand_point(station, _row_depth(row) + 0.25, 1.91 + row * 0.40)
				poses.append(Transform3D(basis, center))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.74, 1.38)
	quad.material = _crowd_material
	var people := MultiMesh.new()
	people.transform_format = MultiMesh.TRANSFORM_3D
	people.use_colors = true
	people.use_custom_data = true
	people.mesh = quad
	people.instance_count = poses.size()
	for i in range(poses.size()):
		people.set_instance_transform(i, poses[i])
		people.set_instance_color(i, Color(CROWD_SHIRTS[rng.randi_range(0, CROWD_SHIRTS.size() - 1)]))
		people.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "RaceCrowd"
	crowd.multimesh = people
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(crowd)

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
		if bay % 3 != 1:
			var window: Vector3 = center-out*3.60+basis.x*span*0.15+Vector3.UP*0.37
			_box("LitGlass",window,Vector3(span*0.23,1.26,0.05),basis)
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

func _label(text: String, position_: Vector3, pixels: float, yaw: float,
		tint := Color("eee8cc"), outline := 2) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = pixels
	label.position = position_
	label.rotation.y = yaw
	label.modulate = tint
	label.outline_size = outline
	_group.add_child(label)
	return label

func _build_fence() -> void:
	_begin_group("CatchFencing")
	var caution_lights := preload("res://content/tracks/caution_lights.gd").new()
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
			_beam("DarkSteel",pair[0],pair[1],0.024)
		while next_post < distance+segment:
			var t := (next_post-distance)/segment
			_beam("DarkSteel",a.lerp(b,t),shoulder_a.lerp(shoulder_b,t),0.062)
			_beam("DarkSteel",shoulder_a.lerp(shoulder_b,t),top_a.lerp(top_b,t),0.062)
			caution_lights.mount_at_post(next_post, a.lerp(b, t) + Vector3.UP * 2.4, inward_a.lerp(inward_b, t))
			next_post += 4.0
		distance += segment
	_group.set_meta("post_spacing_m",4.0)
	_commit()
	caution_lights.build(_group)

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
	var bays := floori(width / 6.0)
	var span := width / bays
	_box("Cream",base+Vector3.UP*4.27,Vector3(width,0.42,depth))
	for side in [-1.0,1.0]:
		_box("Cream",base+Vector3(side*width*0.5,2.1,0),Vector3(0.27,4.2,depth))
	_box("GarageInterior",base+Vector3.UP*2.1,Vector3(width-0.25,4.2,0.25))
	for side in [-1.0,1.0]:
		var a := base+Vector3(-width*0.5-0.6,4.55,side*(depth*0.5+0.6))
		var b := base+Vector3(width*0.5+0.6,4.55,side*(depth*0.5+0.6))
		var c := base+Vector3(width*0.5+0.6,5.5,0)
		var d := base+Vector3(-width*0.5-0.6,5.5,0)
		if side < 0: _quad("Roof",a,d,c,b)
		else: _quad("Roof",a,b,c,d)
		_box("DarkSteel",base+Vector3(0,4.2,side*(depth*0.5+0.05)),Vector3(width,0.5,0.16))
		for i in range(bays):
			var x := -width*0.5+(i+0.5)*span
			var face: float = side*depth*0.5
			var opened: bool = side < 0 and i % 4 in [0,1]
			var door_height := 0.62 if opened else 3.65
			var door_y := 3.65 - door_height * 0.5
			_box("Cream",base+Vector3(x-span*0.5,2.0,face),Vector3(0.36,4.0,0.38))
			_box("Steel",base+Vector3(x,door_y,face),Vector3(span-0.34,door_height,0.12))
			for line in range(1, floori(door_height/0.29)):
				_box("DarkSteel",base+Vector3(x,3.65-line*0.29,face+side*0.065),
					Vector3(span-0.39,0.024,0.024))
			_box("White",base+Vector3(x,3.93,face+side*0.09),Vector3(0.42,0.29,0.07))
			if opened:
				_box("Red",base+Vector3(x+1.35,0.63,face+1.45),Vector3(1.0,1.26,0.59))
				_box("DarkSteel",base+Vector3(x-1.42,0.51,face+1.05),Vector3(1.15,1.02,0.60))
				_box("LitGlass",base+Vector3(x,3.17,face+1.0),Vector3(2.24,0.07,0.22))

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
	_build_paddock_service_equipment()
	# Fuel service sits across the access lane from the team canopies.
	_box("Blue",Vector3(54,5.0,-28),Vector3(23,0.55,10))
	_label("FUEL SERVICE",Vector3(54,5.0,-22.96),0.009,0.0,Color("f2ead8"),0)
	_label("FUEL SERVICE",Vector3(54,5.0,-33.04),0.009,PI,Color("f2ead8"),0)
	for x in [46.0,54.0,62.0]:
		_box("LitGlass",Vector3(x,4.70,-28),Vector3(2.7,0.09,0.28))
	for x in [44.0,64.0]:
		for z in [-31.0,-25.0]:
			_beam("White",Vector3(x,0.12,z),Vector3(x,4.8,z),0.10)
	for x in [47.0,52.0,57.0]:
		_box("White",Vector3(x,1.2,-28),Vector3(1.1,2.1,0.7))
	for x in [45.5,49.5,54.5,58.5]:
		_beam("PitPaint",Vector3(x,0.12,-26.4),Vector3(x,0.96,-26.4),0.055)
	_box("Cream",Vector3(-38,1.4,61),Vector3(17,2.6,8))
	_box("Roof",Vector3(-38,2.9,61),Vector3(18,0.35,9))
	_commit()

func _build_paddock_service_equipment() -> void:
	var transporters := TRANSPORTERS.new()
	transporters.name = "ParkedTransporters"
	transporters.parking_liveries = [
		["PENNZOIL","dfb21c"],["TEAM MENARD","dc233b"],["DELPHI","29507a"],
		["TREADWAY","575961"],["HOLLYWOOD","3e6883"],["WALKER RACING","44654c"],
		["HAR-TECH","b5513f"],["G FORCE","4d5964"],
	]
	for row in range(2):
		var basis := Basis(Vector3.UP,PI if row == 0 else 0.0)
		for slot in range(8):
			var position_ := Vector3(-69.0+slot*13.0,0.12,-34.0+row*35.0)
			transporters.placements.append(Transform3D(basis,position_))
	_group.add_child(transporters)

	var utility_carts := UTILITY_CARTS.new()
	utility_carts.name = "ServiceCarts"
	_group.add_child(utility_carts)
	var teal: Array[Transform3D] = [
		Transform3D(Basis(Vector3.UP,PI*0.5),Vector3(-102,0.12,-35)),
		Transform3D(Basis(Vector3.UP,-PI*0.5),Vector3(84,0.12,-29)),
	]
	var gold: Array[Transform3D] = [
		Transform3D(Basis(Vector3.UP,PI*0.5),Vector3(-95,0.12,-35)),
		Transform3D(Basis(Vector3.UP,-PI*0.5),Vector3(89,0.12,-31)),
	]
	utility_carts.build_utility_carts(teal,gold)
	for spot in [Vector3(-103,0.12,-29),Vector3(-99,0.12,-29),Vector3(77,0.12,-30),Vector3(96,0.12,-29)]:
		_box("DarkBlue",spot+Vector3.UP*0.52,Vector3(1.48,0.85,0.88))
		_box("Rubber",spot+Vector3.UP*0.1,Vector3(1.51,0.19,0.91))
		_box("Steel",spot+Vector3.UP*0.98,Vector3(1.52,0.09,0.92))
		for side in [-0.46,0.46]:
			_box("White",spot+Vector3(side,0.59,-0.46),Vector3(0.13,0.15,0.035))

func _build_flag_stand() -> void:
	_begin_group("StarterStand")
	var frame := _frame(0.0)
	var out: Vector3 = frame.out
	var along := Vector3.UP.cross(out)
	var basis := Basis(along,Vector3.UP,out)
	var deck: Vector3 = frame.base+out*2.35+Vector3.UP*3.85
	for x in [-1.94,1.94]:
		for z in [-1.04,1.04]:
			var post: Vector3 = deck+along*x+out*z
			var foot := Vector3(post.x,-0.13,post.z)
			_beam("DarkSteel",foot,post+Vector3.UP*2.42,0.12)
			_box("Concrete",foot+Vector3.UP*0.24,Vector3(0.61,0.48,0.61),basis)
		_beam("Steel",deck+along*x-out*1.10+Vector3.UP,deck+along*x+out*1.10+Vector3.UP,0.05)
	_box("DarkSteel",deck-Vector3.UP*0.11,Vector3(4.24,0.22,2.43),basis)
	_box("LandmarkNavy",deck-out*1.24+Vector3.UP*0.36,Vector3(4.24,0.74,0.12),basis)
	_box("LandmarkNavy",deck-along*2.14+Vector3.UP*0.36,Vector3(0.11,0.74,2.40),basis)
	_box("LandmarkIvory",deck+Vector3.UP*2.71,Vector3(4.94,0.16,3.06),basis)
	_box("LandmarkNavy",deck+Vector3.UP*2.40,Vector3(4.85,0.48,2.96),basis)
	_box("LandmarkAmber",deck-out*1.49+Vector3.UP*2.18,Vector3(4.74,0.06,0.03),basis)
	_box("LandmarkAmber",deck-along*2.43+Vector3.UP*2.18,Vector3(0.03,0.06,2.94),basis)
	_label("START / FINISH",deck-out*1.51+Vector3.UP*2.41,0.0085,atan2(-out.x,-out.z),Color("fff0d0"),0)
	_beam("Steel",deck-along*1.94-out*1.19+Vector3.UP,deck+along*1.94-out*1.19+Vector3.UP,0.052)
	for step in range(ceili(deck.y/0.32)):
		var rung := deck+out*1.05-Vector3.UP*(step*0.32)
		_beam("Steel",rung-along*0.34,rung+along*0.34,0.04)
	for x in [-0.36,0.36]:
		var rail: Vector3 = deck+out*1.05+along*x
		_beam("DarkSteel",Vector3(rail.x,-0.13,rail.z),rail+Vector3.UP*0.90,0.06)
	for i in range(12):
		for j in range(2):
			var material := "LandmarkIvory" if (i+j)%2 == 0 else "LandmarkNavy"
			var height := Vector3.UP*(0.19+j*0.34)
			_box(material,deck-out*1.31+along*(i-5.5)*0.34+height,Vector3(0.34,0.34,0.02),basis)
			if i < 7:
				_box(material,deck-along*2.21+out*(i-3)*0.33+height,Vector3(0.02,0.34,0.33),basis)
	var starter := Sprite3D.new()
	starter.name = "Starter"
	starter.texture = STARTER
	starter.pixel_size = 1.78 / STARTER.get_height()
	starter.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	starter.shaded = true
	starter.double_sided = false
	starter.position = deck-out*0.27+Vector3.UP*0.89
	starter.rotation.y = atan2(-out.x,-out.z)
	_group.add_child(starter)
	_starter_light = OmniLight3D.new()
	_starter_light.name = "CanopyLight"
	_starter_light.position = deck-out*0.9+Vector3.UP*2.07
	_starter_light.light_color = Color("ffe6bc")
	_starter_light.light_energy = 0.0
	_starter_light.omni_range = 4.2
	_group.add_child(_starter_light)
	_commit()

func _build_suntrust_sign() -> void:
	_begin_group("SunTrustSign")
	var frame := _frame(28.0)
	var out: Vector3 = frame.out
	# Face the Turn 4 approach and clear the fence from cockpit height.
	var sign_out := out.rotated(Vector3.UP, deg_to_rad(25.0))
	var along := Vector3.UP.cross(sign_out)
	var basis := Basis(along, Vector3.UP, sign_out)
	var center: Vector3 = frame.base+out*4.8+Vector3.UP*9.15
	for side in [-1.0, 1.0]:
		var top: Vector3 = center+along*(6.8*side)+sign_out*0.24
		_beam("DarkSteel",Vector3(top.x,-0.13,top.z),top+Vector3.UP*0.82,0.14)
	_box("DarkSteel",center,Vector3(18.9,3.26,0.48),basis)
	_box("LandmarkNavy",center-sign_out*0.24,Vector3(18.5,3.02,0.10),basis)
	_box("LandmarkAmber",center-sign_out*0.30+Vector3.UP*1.40,Vector3(18.1,0.17,0.04),basis)
	_box("LandmarkIvory",center-sign_out*0.30-Vector3.UP*1.41,Vector3(18.1,0.08,0.04),basis)
	var type := FontVariation.new()
	type.base_font = ThemeDB.fallback_font
	type.variation_embolden = 0.75
	var face := center-sign_out*0.34
	var yaw := atan2(-sign_out.x,-sign_out.z)
	_label("SUNTRUST",face+Vector3.UP*0.49,0.034,yaw,Color("fff0d0"),0).font = type
	_label("INDY CHALLENGE",face-Vector3.UP*0.73,0.023,yaw,Color("ffcc83"),0).font = type
	_commit()

func _build_signs() -> void:
	_begin_group("TrackSigns")
	var back := _frame(709.0)
	var outward: Vector3 = back.out
	var wall_face: Vector3 = back.base-outward*0.56+Vector3.UP*0.61
	_label("RICHMOND INTERNATIONAL RACEWAY",wall_face,0.024,
		atan2(-outward.x,-outward.z),Color("142b45"),0)
	for sign in [[299.0,"DOGWOOD",7.5],[947.0,"OLD DOMINION",9.6]]:
		var frame := _frame(sign[0])
		var out: Vector3 = frame.out
		var along := Vector3.UP.cross(out)
		var basis := Basis(along,Vector3.UP,out)
		var center: Vector3 = frame.base+out*1.42+Vector3.UP*5.56
		for side in [-1.0,1.0]:
			var top: Vector3 = center+along*(sign[2]*0.44*side)
			_beam("DarkSteel",Vector3(top.x,-0.13,top.z),top,0.09)
		_box("DarkBlue",center,Vector3(sign[2],1.22,0.21),basis)
		_box("White",center-out*0.108-Vector3.UP*0.49,Vector3(sign[2]-0.36,0.06,0.025),basis)
		_label(sign[1],center-out*0.18+Vector3.UP*0.065,0.016,atan2(-out.x,-out.z))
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
	_commit()

func _build_lights(sources: Array[Dictionary]) -> void:
	_begin_group("TrackLighting")
	for source in sources:
		var base: Vector3 = source.base
		var top: Vector3 = source.head
		var out: Vector3 = source.outward
		var pit: bool = source.pit
		_beam("Steel",base,top,0.10 if pit else 0.16)
		_box("Concrete",base+Vector3.UP*0.5,Vector3(1.0,1.0,1.0))
		var across := Vector3.UP.cross(out)
		var beam := (top-Vector3(source.target)).normalized()
		var lamp_basis := Basis(across,beam.cross(across).normalized(),beam).orthonormalized()
		var width := 0.82 if pit else 1.67
		for row in range(1 if pit else 2):
			_beam("DarkSteel",top-across*width+Vector3.UP*row,top+across*width+Vector3.UP*row,0.075)
			for col in ([-0.40,0.40] if pit else [-1.1,0.0,1.1]):
				var lamp: Vector3 = top+across*col+Vector3.UP*row
				_box("DarkSteel",lamp,Vector3(0.75,0.56,0.59),lamp_basis)
				_box("LampFaces",lamp-beam*0.315,Vector3(0.63,0.44,0.06),lamp_basis)
	_commit()

func _service_offset(station: float) -> float:
	var backstretch := smoothstep(528.0,574.0,station)*(1.0-smoothstep(830.0,887.0,station))
	return 64.0+15.0*backstretch

func _rear_concourse_depth(station: float) -> float:
	# The elevated Henrico tier is open underneath and exposes the ground beyond the road.
	return 15.0*smoothstep(530.0,572.0,station)*(1.0-smoothstep(832.0,880.0,station))

func _perimeter_point(station: float, offset: float, height := -0.15) -> Vector3:
	var frame := _frame(station)
	var point: Vector3 = frame.base+frame.out*offset
	point.y = height
	return point

func _build_service_roads() -> void:
	_begin_group("PerimeterServiceRoads")
	_build_grandstand_paving()
	for area in ACCESS_AREAS:
		var station: float = area.station
		var half_width: float = area.half_width
		var depth: float = area.depth
		_pave_perimeter(station-half_width,station+half_width,20.0,depth)
		for side in [-1.0,1.0]:
			var entrance: float = station+side*(half_width-8.0)
			_pave_perimeter(entrance-3.1,entrance+3.1,3.4,20.0)
		var slots := floori((half_width-12.0)/2.8)
		for slot in range(-slots,slots+1):
			var s := station+slot*2.8
			var out: Vector3 = _frame(s).out
			var basis := Basis(Vector3.UP.cross(out),Vector3.UP,out)
			for row in range(floori((depth-28.0)/13.0)+1):
				var parking_depth := 24.0+row*13.0
				var mark := _perimeter_point(s,_service_offset(s)+parking_depth,-0.128)
				var half_width_mark := basis.x*0.12
				var half_length_mark := out*2.3
				var a := mark-half_width_mark-half_length_mark
				var b := mark+half_width_mark-half_length_mark
				var c := mark+half_width_mark+half_length_mark
				var d := mark-half_width_mark+half_length_mark
				_triangle("White",a,b,c)
				_triangle("White",a,c,d)
	_commit()

func _build_grandstand_paving() -> void:
	# All bands use the wall samples so the joins stay closed through the turns
	# and the concourse continues across every gap in the seats.
	const SURFACES := ["ConcourseConcrete","ConcourseConcrete","ConcourseAsphalt","ServicePaving"]
	var previous := _grandstand_paving_profile(0)
	for i in range(1,_wall.size()):
		var current := _grandstand_paving_profile(i)
		for band in range(SURFACES.size()):
			_triangle(SURFACES[band],previous[band],current[band],current[band+1])
			_triangle(SURFACES[band],previous[band],current[band+1],previous[band+1])
		previous = current

func _grandstand_paving_profile(index: int) -> PackedVector3Array:
	var edge := _v(_wall[index][0])
	var outward := ((edge-_v(_wall[index][1]))*Vector3(1,0,1)).normalized()
	var grade := Vector3(edge.x,-0.15,edge.z)
	var station := _distances[index]
	var service_center := _service_offset(station)
	return PackedVector3Array([
		edge, grade+outward*10.0, grade+outward*15.0,
		grade+outward*(service_center-3.4),
		grade+outward*(service_center+3.4+_rear_concourse_depth(station)),
	])

func _pave_perimeter(start: float, end: float, near_depth: float, far_depth: float) -> void:
	var sections := ceili((end-start)/5.0)
	for i in range(sections):
		var s0 := lerpf(start,end,float(i)/sections)
		var s1 := lerpf(start,end,float(i+1)/sections)
		var d0 := _service_offset(s0)
		var d1 := _service_offset(s1)
		var a := _perimeter_point(s0,d0+near_depth)
		var b := _perimeter_point(s1,d1+near_depth)
		var c := _perimeter_point(s1,d1+far_depth)
		var d := _perimeter_point(s0,d0+far_depth)
		_triangle("ServicePaving",a,b,c)
		_triangle("ServicePaving",a,c,d)

func _build_trees() -> void:
	var forest := Node3D.new()
	forest.name = "SurroundingWoodland"
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2001
	var model := WOODLAND_TREE.new()
	var meshes: Array[ArrayMesh] = []
	for variant in WOODLAND_VARIANTS:
		meshes.append(model.make_tree(variant,true))
	model.free()
	# Batch each sector separately for culling. Smaller edge trees give way
	# to the taller canopy and the groves farther behind it.
	const SECTOR_COUNT := 6
	var sector_width := _length/SECTOR_COUNT
	for sector in range(SECTOR_COUNT):
		var groups: Array[Array] = []
		for i in range(meshes.size()):
			groups.append([])
		for layer in range(3):
			var count: int = [24,64,51][layer]
			for i in range(count):
				var station := fposmod((sector+(i+0.5)/count)*sector_width+rng.randf_range(-12.0,12.0),_length)
				var contour := sin(station*0.012+layer)*13.0+sin(station*0.034)*9.0
				var setback := maxf(10.0,7.4+_rear_concourse_depth(station))
				var depth := maxf(setback,[20.0,51.0,121.0][layer]+contour+rng.randf_range(-1.0,1.0)*[9.0,23.0,44.0][layer])
				if _woodland_in_access(station,depth):
					continue
				var scale_factor: float = rng.randf_range(0.73,1.32)*[0.87,1.32,1.14][layer]
				var width := scale_factor*rng.randf_range(0.87,1.22)
				var basis := Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3(width,scale_factor,width))
				var point := _perimeter_point(station,_service_offset(station)+depth,-0.19)
				groups[rng.randi_range(0,groups.size()-1)].append(Transform3D(basis,point))
		for variant in range(meshes.size()):
			var poses: Array = groups[variant]
			if poses.is_empty():
				continue
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = meshes[variant]
			multimesh.instance_count = poses.size()
			for i in range(poses.size()):
				multimesh.set_instance_transform(i,poses[i])
			var batch := MultiMeshInstance3D.new()
			batch.name = "%s%d" % [WOODLAND_TREE.TREE_NAMES[WOODLAND_VARIANTS[variant]],sector]
			batch.multimesh = multimesh
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			forest.add_child(batch)

func _woodland_in_access(station: float, depth: float) -> bool:
	for area in ACCESS_AREAS:
		var separation := absf(station-float(area.station))
		if minf(separation,_length-separation) < float(area.half_width)+10.0 and depth < float(area.depth)+10.0:
			return true
	return false

