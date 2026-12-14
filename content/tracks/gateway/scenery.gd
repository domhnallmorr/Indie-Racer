@tool
extends Node3D
## Early-2000s Gateway: silver stands, original roval, drag strip and flat industrial setting.
## Seating dimensions are authored; infield grading follows the pit perimeter.
const StarterStand = preload("res://content/tracks/kansas/frontstretch.gd")
const SpectatorShader = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
const Floodlights = preload("res://content/tracks/gateway/floodlights.gd")
const SHIRT_COLOURS := ["7890a2", "c5bc9f", "a7a8a2", "476c86", "987c62", "8c554b", "576b55", "d3c6af"]

var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _stand_offset := 12.0
var _stand_lift := 0.0
var _stands: Array[Node3D] = []
var _crowd_material: ShaderMaterial
var floodlights: Floodlights

func build(data: Dictionary, pit_boxes: Array) -> void:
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
		["Steel","76817e"],["DarkSteel","4d5958"],["Cream","b5b5a9"],
		["Roof","8b3933"],["GarageRoof","a6a69d"],["Glass","243843"],["White","d6d4c6"],
		["Blue","355980"],["Gold","b9b8a7"],["Asphalt","464b48"],
		["Red","8d4340"],["Rubber","282e30"],
		["Foliage","354e33"],["Leaves","4c6341"],["Bark","615747"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 1.0
		material.metallic_specular = 0.05
		_materials[pair[0]] = material
	var bleachers := ShaderMaterial.new()
	bleachers.shader = preload("res://content/tracks/gateway/bleachers.gdshader")
	_materials["Seats"] = bleachers
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/gateway/grounds.gdshader")
	grass.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	grass.set_shader_parameter("infield_layout",preload("res://content/tracks/gateway/infield_layout.svg"))
	_materials["Grass"] = grass
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/gateway/catch_fence.gdshader")
	_materials["Wire"] = wire
	_build_infield(apron,pits,data.get("infield_boundary",[]))
	_build_perimeter()
	_build_paddock()
	# Signed distances follow the imported wall; T1/T2 is the negative-X end.
	_build_stand("MainFrontstretch",-130.0,290.0,52,14.0)
	_build_stand("TurnOneGrandstand",320.0,447.0,45,16.0,2.0)
	_build_stand("TurnTwoGrandstand",454.0,635.0,45,16.0,2.0)
	_build_press_box()
	_build_fence()
	_build_start_finish()
	_build_lights(pit_boxes)
	_build_scoreboard()
	_build_camping()
	_build_dragstrip()
	_build_surroundings()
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
	return row*0.84+(2.8 if row >= 23 else 0.0)+(2.8 if row >= 44 else 0.0)

func _build_stand(title: String, start: float, end: float, rows: int,
		offset := 12.0, lift := 0.0) -> void:
	_begin_group(title)
	_stand_offset = offset
	_stand_lift = lift
	_group.set_meta("rows",rows)
	_group.set_meta("start_distance_m",start)
	_group.set_meta("end_distance_m",end)
	_group.set_meta("period","early_2000s")
	_group.set_meta("offset_m", offset)
	_group.set_meta("lift_m", lift)
	_stands.append(_group)
	var bays := ceili((end-start)/11.0)
	var bay_width := (end-start)/bays
	var depth := _row_depth(rows)
	var top := 1.2+rows*0.42
	for bay in range(bays):
		var s0 := start+bay*bay_width
		var s1 := s0+bay_width
		for row in range(rows):
			var d0 := _row_depth(row)
			var d1 := d0+0.84
			var h := 1.2+row*0.42
			# Metered, filtered row bands keep aluminium bleachers readable from
			# the cockpit without thousands of shimmering thin bench edges.
			_quad("Seats",_stand_point(s0,d0,h),_stand_point(s0,d1,h+0.42),
				_stand_point(s1,d1,h+0.42),_stand_point(s1,d0,h),Vector2(row,0),Vector2(row+1,1))
			if row in [22,43] and row < rows-1:
				_quad("Concrete",_stand_point(s0,d1,h+0.42),_stand_point(s0,d1+2.8,h+0.42),
					_stand_point(s1,d1+2.8,h+0.42),_stand_point(s1,d1,h+0.42))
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
			var seating_depth: float = d-(2.8 if d > 23.0*0.84 else 0.0)-(2.8 if d > 44.0*0.84+2.8 else 0.0)
			var h := 1.2+minf(seating_depth/0.84,rows)*0.42-0.45
			var upper := _stand_point(s0,d,h)
			var foot := Vector3(upper.x,_bank_point(s0,offset+d).y,upper.z)
			_beam("DarkSteel",foot,upper,0.13)
			_box("Concrete",foot+Vector3.UP*0.25,Vector3(1.0,0.5,1.0))
			_beam("Steel",foot+Vector3.UP*0.5,_stand_point(s1,d,h),0.06)
		_beam("DarkSteel",_stand_point(s0,0,0.7),_stand_point(s0,depth,top-0.6),0.12)
		_beam("Steel",_stand_point(s0,0,2.25),_stand_point(s0,depth,top+1.05),0.035)
	# Seal the end frames with rails instead of leaving unsupported last bays.
	for s in [start,end]:
		_beam("Steel",_stand_point(s,0,2.25),_stand_point(s,depth,top+1.05),0.04)
	_commit()

func show_race_crowd() -> void:
	if _crowd_material != null:
		return
	_crowd_material = ShaderMaterial.new()
	_crowd_material.shader = SpectatorShader
	var person := QuadMesh.new()
	person.size = Vector2(0.66, 1.24)
	person.material = _crowd_material
	var random := RandomNumberGenerator.new()
	random.seed = 20010826
	for stand in _stands:
		var start: float = stand.get_meta("start_distance_m")
		var length: float = stand.get_meta("end_distance_m") - start
		var bays := ceili(length / 11.0)
		var bay_width := length / bays
		for first in range(0, bays, 5):
			_add_crowd_batch(stand, person, random, start, bay_width, first, mini(first + 5, bays))

func _add_crowd_batch(stand: Node3D, person: QuadMesh, random: RandomNumberGenerator,
		start: float, bay_width: float, first: int, end: int) -> void:
	var rows: int = stand.get_meta("rows")
	var stand_offset: float = stand.get_meta("offset_m")
	var lift: float = stand.get_meta("lift_m")
	var seats_per_row := floori((bay_width - 1.2) / 0.68)
	var seats_left := (end - first) * seats_per_row * rows
	var crowd := MultiMesh.new()
	crowd.transform_format = MultiMesh.TRANSFORM_3D
	crowd.use_colors = true
	crowd.use_custom_data = true
	crowd.mesh = person
	crowd.instance_count = roundi(seats_left * (0.50 if stand == _stands[0] else 0.36))
	var index := 0
	for bay in range(first, end):
		for seat in range(seats_per_row):
			var station := start + bay * bay_width + 0.60 + (seat + 0.5) * (bay_width - 1.2) / seats_per_row
			var frame := _frame(station)
			var outward: Vector3 = frame.out
			var basis := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
			for row in range(rows):
				var occupied := random.randi_range(1, seats_left) <= crowd.instance_count - index
				seats_left -= 1
				if not occupied:
					continue
				var point: Vector3 = frame.base + outward * (stand_offset + _row_depth(row) + 0.42)
				point += Vector3.UP * (lift + 1.93 + row * 0.42)
				point += basis.x * random.randf_range(-0.09, 0.09)
				var size := random.randf_range(0.92, 1.06)
				crowd.set_instance_transform(index, Transform3D(basis.scaled(Vector3.ONE * size), point))
				crowd.set_instance_color(index, Color(SHIRT_COLOURS[random.randi_range(0, SHIRT_COLOURS.size() - 1)]))
				crowd.set_instance_custom_data(index, Color(random.randf(), random.randf(), random.randf(), random.randf()))
				index += 1
	var batch := MultiMeshInstance3D.new()
	batch.name = "RaceCrowd%02d" % (first + 1)
	batch.multimesh = crowd
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(batch)

func _build_start_finish() -> void:
	_begin_group("StartFinish")
	var frame := _frame(0.0)
	var outward: Vector3 = frame.out
	var wall_top := _v(_wall[0][3])
	var starter := StarterStand.new()
	starter.name = "FlagStand"
	_group.add_child(starter)
	starter.build(wall_top, outward, _bank_point(0.0, 2.45).y)
	# The thin venue panel sits on the face of the existing concrete barrier.
	_arc_box("Blue", -9.0, 9.0, -0.529, -0.501, 0.12, 1.05)
	_arc_box("Red", -9.0, 9.0, -0.536, -0.530, 0.12, 0.23)
	var lettering := _v(_wall[0][1]) - outward * 0.045 + Vector3.UP * 0.65
	_label("GATEWAY INTERNATIONAL RACEWAY", lettering, 0.014, atan2(-outward.x, -outward.z))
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
			_beam("Steel",pair[0],pair[1],0.022)
		while next_post < distance+segment:
			var t := (next_post-distance)/segment
			_beam("Steel",a.lerp(b,t),shoulder_a.lerp(shoulder_b,t),0.055)
			_beam("Steel",shoulder_a.lerp(shoulder_b,t),top_a.lerp(top_b,t),0.055)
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
	# Follow the decoded pit perimeter, including both separate access lanes.
	# Keep the original placeholder fallback for builds without NR2003 data.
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

func _garage(base: Vector3, width: float, depth: float, roof := "Roof") -> void:
	_box("Cream",base+Vector3.UP*2.2,Vector3(width,4.4,depth))
	for side in [-1.0,1.0]:
		var a := base+Vector3(-width*0.5-0.6,4.55,side*(depth*0.5+0.6))
		var b := base+Vector3(width*0.5+0.6,4.55,side*(depth*0.5+0.6))
		var c := base+Vector3(width*0.5+0.6,5.5,0)
		var d := base+Vector3(-width*0.5-0.6,5.5,0)
		if side < 0: _quad(roof,a,d,c,b)
		else: _quad(roof,a,b,c,d)
		_box("DarkSteel",base+Vector3(0,4.2,side*(depth*0.5+0.05)),Vector3(width,0.5,0.16))
		for i in range(int(width/6)):
			var x := -width*0.5+3+i*6
			_box("Glass",base+Vector3(x,1.65,side*(depth*0.5+0.025)),Vector3(4.3,3.3,0.06))

func _bank_point(s: float, offset: float) -> Vector3:
	var frame := _frame(s)
	var p: Vector3 = frame.base+frame.out*offset
	# Gateway lies on the flat Mississippi floodplain; only the road embankment rises.
	p.y = lerpf(float(frame.base.y),-0.18,clampf((offset-6.0)/30.0,0.0,1.0))
	return p

func _build_perimeter() -> void:
	_begin_group("PerimeterVerge")
	var offsets := [0.0,6.0,18.0,36.0,45.0,70.0,100.0]
	var segments := ceili(_length/7.0)
	for i in range(segments):
		var a := float(i)/segments*_length
		var b := float(i+1)/segments*_length
		for j in range(offsets.size()-1):
			var front := a < 650.0 or a > _length-160.0
			var material := "Asphalt" if j == 3 or (front and j >= 2) else "Grass"
			_triangle(material,_bank_point(a,offsets[j]),_bank_point(b,offsets[j]),_bank_point(b,offsets[j+1]))
			_triangle(material,_bank_point(a,offsets[j]),_bank_point(b,offsets[j+1]),_bank_point(a,offsets[j+1]))
	_group.set_meta("validation_profiles",[[_bank_point(900,12),_bank_point(900,30),_bank_point(900,70)],[_bank_point(1400,12),_bank_point(1400,30),_bank_point(1400,70)]])
	_commit("Grass")
	if not Engine.is_editor_hint(): _group.get_node("Asphalt").create_trimesh_collision()

func _arc_box(key: String, s0: float, s1: float, inner: float, outer: float, bottom: float, top: float) -> void:
	var f0 := _frame(s0)
	var f1 := _frame(s1)
	var a: Vector3 = f0.base+f0.out*inner+Vector3.UP*bottom
	var b: Vector3 = f0.base+f0.out*outer+Vector3.UP*bottom
	var c: Vector3 = f1.base+f1.out*outer+Vector3.UP*bottom
	var d: Vector3 = f1.base+f1.out*inner+Vector3.UP*bottom
	var rise := Vector3.UP*(top-bottom)
	_quad(key,a+rise,b+rise,c+rise,d+rise)
	_quad(key,b,a,d,c)
	_quad(key,a,a+rise,d+rise,d)
	_quad(key,c,c+rise,b+rise,b)
	_quad(key,b,b+rise,a+rise,a)
	_quad(key,d,d+rise,c+rise,c)

func _build_press_box() -> void:
	_begin_group("MainPressBox")
	# Modest original frontstretch press box, distinct from the curved T1/T2 suites.
	for i in range(6):
		var s := 40.0+i*10.0
		_arc_box("Cream",s,s+10,65,77,22.6,30.4)
		for floor_index in range(2):
			var h := 23.2+floor_index*3.7
			_arc_box("Glass",s+0.3,s+9.7,64.91,65.03,h,h+2.3)
		_arc_box("White",s,s+10,63.8,78.2,30.4,30.9)
		for d in [66.0,75.0]:
			var frame := _frame(s)
			_beam("Steel",_bank_point(s,d),frame.base+frame.out*d+Vector3.UP*22.6,0.22)
	var sign_frame := _frame(70)
	_label("GATEWAY INTERNATIONAL RACEWAY",sign_frame.base+sign_frame.out*64.7+Vector3.UP*30.7,0.022,atan2(-sign_frame.out.x,-sign_frame.out.z))
	_commit()
	_begin_group("TurnOneTwoSuites")
	# The builder records a 1999 T2 expansion with raised concrete mezzanine and lifts.
	for i in range(27):
		var s := 331.0+i*11.0
		_arc_box("Cream",s,s+11,61,75,23.8,34.0)
		for floor_index in range(3):
			var h := 24.2+floor_index*3.25
			_arc_box("Glass",s+0.3,s+10.7,60.91,61.03,h+0.5,h+2.6)
		_arc_box("White",s,s+11,59.8,76.2,34.0,34.6)
		_arc_box("Concrete",s,s+11,57,78,6.8,7.5)
		for d in [62.0,74.0]:
			var frame := _frame(s)
			_beam("Concrete",_bank_point(s,d),frame.base+frame.out*d+Vector3.UP*24,0.4)
	for s in [338.0,478.0,620.0]:
		var frame := _frame(s)
		var out: Vector3 = frame.out
		var basis := Basis(Vector3(out.z,0,-out.x),Vector3.UP,out)
		var base := _bank_point(s,79)
		_box("Cream",base+Vector3.UP*19,Vector3(9,38,10),basis)
		_box("White",base+Vector3.UP*38.3,Vector3(10,0.6,11),basis)
	_commit()

func _hauler(center: Vector3, index: int) -> void:
	var colour: String = ["White","Blue","White","Red"][index%4]
	_box(colour,center+Vector3.UP*2.0,Vector3(3.1,3.8,15.0))
	_box("White",center+Vector3.UP*3.96,Vector3(3.15,0.13,15.1))
	_box(colour,center+Vector3(0,1.6,10),Vector3(2.8,2.8,4.4))
	_box("Glass",center+Vector3(0,2.2,12.24),Vector3(2.4,0.85,0.06))
	for z in [-5.0,5.0,10.0]:
		for side in [-1.0,1.0]:
			_box("Rubber",center+Vector3(side*1.52,0.55,z),Vector3(0.25,1.0,1.1))

func _build_paddock() -> void:
	_begin_group("Paddock")
	# One long original garage/paddock block, not a modern Cup garage campus.
	_garage(Vector3(-58,0.12,-65),105,15,"GarageRoof")
	_garage(Vector3(-245,0.12,-33),42,14)
	for i in range(16):
		_hauler(Vector3(-180+i*15,0.12,-35),i)
	for i in range(8):
		_hauler(Vector3(-220+i*14,0.12,-80),i+2)
	_box("Cream",Vector3(40,2.3,-78),Vector3(25,4.4,13))
	_box("Roof",Vector3(40,4.7,-78),Vector3(26,0.4,14))
	for x in range(30,53,6):
		_box("Glass",Vector3(x,2.8,-84.54),Vector3(4.2,1.6,0.08))
	_box("Blue",Vector3(-12,4.3,-96),Vector3(17,0.4,9))
	for x in [-19.0,-5.0]:
		for z in [-99.0,-93.0]:
			_beam("White",Vector3(x,0.12,z),Vector3(x,4.2,z),0.08)
	_label("GATEWAY",Vector3(40,4.0,-84.61),0.018,PI)
	_commit()

func _camper(center: Vector3, basis: Basis, index: int) -> void:
	_box("White",center+Vector3.UP*1.9,Vector3(3.2,3.2,10.0),basis)
	_box("Cream",center+Vector3.UP*0.7,Vector3(3.25,0.7,10.1),basis)
	_box("Glass",center+basis.z*5.05+Vector3.UP*2.3,Vector3(2.65,1.0,0.08),basis)
	for side in [-1.0,1.0]:
		_box("Blue" if index%3 == 0 else "Glass",center+basis.x*side*1.64+Vector3.UP*2.1,Vector3(0.06,0.8,7),basis)
	for z in [-3.1,3.1]:
		for side in [-1.0,1.0]:
			_box("Rubber",center+basis.x*side*1.6+basis.z*z+Vector3.UP*0.55,Vector3(0.24,1.0,1.1),basis)

func _build_camping() -> void:
	_begin_group("InfieldCamping")
	# Motorhomes line the inside of the broad T3/T4 roval loop in period aerials.
	for i in range(27):
		var angle := -1.25+float(i)/26.0*3.0
		var p := Vector3(235+cos(angle)*87,0.12,12+sin(angle)*65)
		_camper(p,Basis(Vector3.UP,-angle),i)
	for i in range(8):
		_camper(Vector3(-280+i*30,0.12,37),Basis.IDENTITY,i)
	_commit()

func _build_scoreboard() -> void:
	_begin_group("ScoringPylon")
	var base := Vector3(-175,0.12,-102)
	_box("DarkSteel",base+Vector3.UP*16,Vector3(2.4,32,2.4))
	_box("Blue",base+Vector3.UP*31,Vector3(7,4,4))
	for side in [-1.0,1.0]:
		var yaw := 0.0 if side > 0 else PI
		_label("GATEWAY",base+Vector3(0,31,side*2.06),0.014,yaw)
		_label("LAP\n001\n\n01  01\n02  04\n03  08\n04  12",base+Vector3(0,19,side*1.25),0.016,yaw)
	# Low signs along the open backstretch; no present-day WWT/Bommarito branding.
	for s in range(800,1500,95):
		var frame := _frame(s)
		var out: Vector3 = frame.out
		var basis := Basis(Vector3(out.z,0,-out.x),Vector3.UP,out)
		var center := _bank_point(s,7.0)+Vector3.UP*2.0
		_box("Blue" if s%2 == 0 else "Red",center,Vector3(24,3.0,0.25),basis)
		_label("GATEWAY",center-out*0.15,0.022,atan2(-out.x,-out.z))
	_commit()

func set_race_light(night: float) -> void:
	floodlights.set_intensity(night)
	if _crowd_material != null:
		_crowd_material.set_shader_parameter("light_level", lerpf(1.0, 0.53, night))

func _build_lights(pit_boxes: Array) -> void:
	_begin_group("TrackLighting")
	floodlights = Floodlights.new()
	floodlights.name = "FloodlightBanks"
	_group.add_child(floodlights)
	_materials["LampFaces"] = floodlights.lamp_faces
	for i in range(36):
		var s := float(i)/36.0*_length
		var frame := _frame(s)
		var base := _bank_point(s,15.0)
		var top := base+Vector3.UP*32
		_beam("Steel",base,top,0.16)
		_box("Concrete",base+Vector3.UP*0.5,Vector3(1.0,1.0,1.0))
		var out: Vector3 = frame.out
		floodlights.add_bank(top + Vector3.UP * 0.5, frame.base - out * 10.0, out, false)
		var across := Vector3(out.z,0,-out.x)
		var basis := Basis(across,Vector3.UP,out)
		for row in range(2):
			_beam("DarkSteel",top-across*1.6+Vector3.UP*row,top+across*1.6+Vector3.UP*row,0.075)
			for col in [-1.1,0.0,1.1]:
				var lamp: Vector3 = top+across*col+Vector3.UP*row
				_box("DarkSteel",lamp,Vector3(0.8,0.6,0.65),basis)
				_box("LampFaces",lamp-out*0.34,Vector3(0.65,0.45,0.06),basis)
	for i in range(2, pit_boxes.size(), 4):
		var box: Dictionary = pit_boxes[i]
		var stall := _v(box.position)
		var outward := Basis(Vector3.UP, deg_to_rad(box.heading_deg)).x
		var base := stall - outward * 11.6
		base.y = 0.25
		var head := base + Vector3.UP * 12.5
		var mount := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
		_beam("Steel", base, head, 0.13)
		_box("Concrete", base + Vector3.UP * 0.20, Vector3(0.54, 0.40, 0.54))
		_box("DarkSteel", head, Vector3(1.65, 0.39, 0.39), mount)
		_box("LampFaces", head + outward * 0.21, Vector3(1.43, 0.30, 0.04), mount)
		floodlights.add_bank(head, stall + outward * 4.0, outward, true)
	_commit()

func _build_trees() -> void:
	var forest := Node3D.new()
	forest.name = "DistantTrees"
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2001
	var poses: Array[Transform3D] = []
	for i in range(280):
		var angle := rng.randf_range(-PI,PI)
		var spread := rng.randf_range(1.0,1.65)
		var p := Vector3(cos(angle)*1050*spread,-0.15,sin(angle)*630*spread)
		# Leave the drag strip and freeway corridor open.
		if p.z < -250 or (p.z > 250 and absf(p.x) < 800): continue
		var height := rng.randf_range(7.0,14.0)
		poses.append(Transform3D(Basis.IDENTITY.scaled(Vector3(height*0.53,height,height*0.53)),p))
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

func _linear_stand(center: Vector3, length_: float, rows: int, yaw: float) -> void:
	var basis := Basis(Vector3.UP,yaw)
	var bays := ceili(length_/12.0)
	for bay in range(bays):
		var x0 := -length_*0.5+bay*length_/bays
		var x1 := x0+length_/bays
		for row in range(rows):
			var z := row*0.84
			var y := 1.0+row*0.42
			_quad("Seats",center+basis*Vector3(x0,y,z),center+basis*Vector3(x0,y+0.42,z+0.84),center+basis*Vector3(x1,y+0.42,z+0.84),center+basis*Vector3(x1,y,z),Vector2(row,0),Vector2(row+1,1))
		var rear := center+basis*Vector3(x0,0,rows*0.84)
		_beam("Steel",rear,rear+Vector3.UP*(1.0+rows*0.42),0.12)
		_beam("Steel",center+basis*Vector3(x0,0,0),rear+Vector3.UP*(1.0+rows*0.42),0.12)

func _build_dragstrip() -> void:
	_begin_group("AdjacentDragStrip")
	# Parallel strip, staging apron, shutdown area and small independent grandstands.
	for z in [-354.0,-332.0]:
		_box("White",Vector3(365,0.48,z),Vector3(1450,0.9,0.4))
	_box("Concrete",Vector3(-160,0.01,-343),Vector3(400,0.12,21))
	_box("White",Vector3(365,0.28,-343),Vector3(1450,0.5,0.25))
	for x in [-348.0,54.0]:
		_box("White",Vector3(x,0.09,-343),Vector3(0.28,0.05,21))
	_linear_stand(Vector3(-180,0,-370),250,18,PI)
	_linear_stand(Vector3(-180,0,-315),250,18,0)
	_box("Cream",Vector3(-370,7,-382),Vector3(20,14,17))
	_box("Glass",Vector3(-359.94,11,-382),Vector3(0.1,3.2,15))
	_box("Roof",Vector3(-370,14.4,-382),Vector3(23,0.8,20))
	_label("GATEWAY",Vector3(-359.85,13.2,-382),0.022,PI*0.5)
	for x in [-330.0,55.0,450.0]:
		for z in [-361.0,-325.0]:
			_beam("Steel",Vector3(x,0,z),Vector3(x,19,z),0.14)
			_box("White",Vector3(x,19,z),Vector3(2.5,0.5,1.0))
	_group.set_meta("visual_only",true)
	_commit()

func _build_surroundings() -> void:
	_begin_group("IndustrialSurroundings")
	# Parallel divided highway beyond the backstretch, with a low median barrier.
	var direction := Vector3(1,0,0.16).normalized()
	var basis := Basis(direction,Vector3.UP,direction.cross(Vector3.UP))
	_box("Concrete",Vector3(50,0.4,300),Vector3(2300,0.9,0.65),basis)
	for side in [-1.0,1.0]:
		for x in range(-1000,1100,18):
			_box("White",Vector3(x,0.03,300+x*0.16+side*8),Vector3(6,0.04,0.13),basis)
	# Simple distant warehouses approximate the scale of the industrial horizon.
	for item in [[-660,610,160,70,13],[-390,660,210,90,15],[110,740,260,110,17],[600,690,150,75,12],[920,480,180,90,15],[-1050,-90,150,90,12]]:
		var p := Vector3(item[0],-0.18,item[1])
		var width: float = item[2]
		var depth: float = item[3]
		var height: float = item[4]
		_box("Cream",p+Vector3.UP*height*0.5,Vector3(width,height,depth))
		_box("White",p+Vector3.UP*(height+0.2),Vector3(width+2,0.4,depth+2))
		var dock := p + Vector3(0, 0, -depth * 0.5)
		_box("Asphalt", dock + Vector3(0, 0.025, -20.0), Vector3(width + 16.0, 0.04, 40.0))
		_box("Steel", dock + Vector3(0, 5.9, -1.7), Vector3(width * 0.78, 0.42, 4.0))
		for i in range(5):
			var door := dock + Vector3((i - 2) * width * 0.17, 0, -0.04)
			_box("DarkSteel", door + Vector3.UP * 2.7, Vector3(5.2, 5.4, 0.10))
			_box("Concrete", door + Vector3(0, 0.51, -0.65), Vector3(6.7, 1.02, 1.3))
			for edge in [-3.6, 3.6]:
				_box("Gold", door + Vector3(edge, 0.045, -9.0), Vector3(0.13, 0.03, 17.0))
		for x in [-0.28, 0.18]:
			_box("Steel", p + Vector3(x * width, height + 1.08, -0.14 * depth), Vector3(8, 1.75, 4))
	for station in [941.0, 1126.0]:
		var frame := _frame(station)
		var outward: Vector3 = frame.out
		var gate_basis := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
		var base := _bank_point(station, 30.0)
		_quad("Asphalt", _bank_point(station - 4.2, 25.0) + Vector3.UP * 0.035,
			_bank_point(station + 4.2, 25.0) + Vector3.UP * 0.035,
			_bank_point(station + 4.2, 36.0) + Vector3.UP * 0.035,
			_bank_point(station - 4.2, 36.0) + Vector3.UP * 0.035)
		for side in [-1.0, 1.0]:
			var post: Vector3 = base + gate_basis.x * (side * 3.7)
			_box("Concrete", post + Vector3.UP * 0.17, Vector3(0.55, 0.34, 0.55), gate_basis)
			_beam("Steel", post, post + Vector3.UP * 2.6, 0.105)
			var gate: Vector3 = base + gate_basis.x * (side * 1.83) + Vector3.UP * 1.12
			for height in [-0.85, 0.0, 0.85]:
				_box("Steel", gate + Vector3.UP * height, Vector3(3.60, 0.09, 0.08), gate_basis)
			for picket in [-1.70, -0.85, 0.0, 0.85, 1.70]:
				_box("Steel", gate + gate_basis.x * picket, Vector3(0.055, 1.70, 0.06), gate_basis)
		_box("Blue", base + Vector3.UP * 2.35, Vector3(3.2, 0.63, 0.09), gate_basis)
		_label("SERVICE ACCESS", base + Vector3.UP * 2.35 - outward * 0.07, 0.0058,
			atan2(-outward.x, -outward.z))
	_commit()
