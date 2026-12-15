@tool
extends Node3D
## Early-2000s Kansas: frontstretch seating, blue-roof garages and earth banks.
## Seating dimensions are authored; native road and pit data remain untouched.
var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _stand_offset := 12.0
var _stand_lift := 0.0
const SurfaceMaterials = preload("res://content/tracks/kansas/surface_materials.gd")
const CROWD_BAYS_PER_BATCH := 5
const SHIRT_COLORS := ["768795", "aaa28c", "939387", "526779",
	"876f5e", "795344", "586851", "b3a68e"]
const BACKSTRETCH_ACCESS := [995.0, 1202.0, 1408.0]
const ACCESS_HALF_WIDTH := 5.0
const ACCESS_SHOULDER := 17.0
const CAMP_START := -7.0
const CAMP_END := 77.0
const BANK_OFFSETS := [0.0, 6.0, 12.0, 28.0, 48.0, 62.0, 69.0, 85.0, 100.0,
	107.0, 135.0, 180.0, 210.0]
var _crowd_quad: QuadMesh
var _crowd_random := RandomNumberGenerator.new()
var _wheel_mesh: CylinderMesh

func build(data: Dictionary, infield_fence: Array) -> void:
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
		["Steel","76817e"],["DarkSteel","4d5958"],["Cream","b9ad7a"],
		["Roof","477db7"],["Glass","243843"],["White","d6d4c6"],
		["Blue","3567af"],["Gold","c7b772"],["Asphalt","464b48"],
		["Red","8d4340"],["Rubber","282e30"],["CampGravel","817a69"],
		["RVWhite","e3e1d4"],["RVSand","c1b29a"],["RVSilver","aeb3b1"],
		["RVTeal","416767"],["RVMaroon","744449"],["VehicleTrim","3e4242"],
		["WheelHub","9a9d96"],["Door","858984"],["BayInterior","333b3d"],
		["RoadPaint","afab96"],["GaragePaint","b29b58"],["SignalAmber","e7ae65"],
		["Foliage","354e33"],["Leaves","4c6341"],["Bark","615747"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 1.0
		material.metallic_specular = 0.05
		_materials[pair[0]] = material
	_materials["Glass"].roughness = 0.46
	_materials["Glass"].metallic_specular = 0.25
	_wheel_mesh = CylinderMesh.new()
	_wheel_mesh.top_radius = 1.0
	_wheel_mesh.bottom_radius = 1.0
	_wheel_mesh.height = 1.0
	_wheel_mesh.radial_segments = 12
	_wheel_mesh.rings = 0
	var bleachers := ShaderMaterial.new()
	bleachers.shader = preload("res://content/tracks/kansas/bleachers.gdshader")
	bleachers.set_shader_parameter("lettering",preload("res://content/tracks/kansas/seat_lettering.svg"))
	_materials["Seats"] = bleachers
	_materials["Grass"] = SurfaceMaterials.grounds()
	_materials["Asphalt"] = SurfaceMaterials.paving()
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/kansas/catch_fence.gdshader")
	_materials["Wire"] = wire
	_build_infield(apron,pits,data.get("infield_boundary",[]))
	_build_earth_banks()
	_build_paddock()
	if not Engine.is_editor_hint() and get_tree().root.get_meta("roster_selection", {}).get("session_mode") == "race":
		_crowd_random.seed = 20010708
		var material := preload("res://shared/materials/grandstand_crowd.gd").create()
		material.set_shader_parameter("distance_softening", 0.7)
		_crowd_quad = QuadMesh.new()
		_crowd_quad.size = Vector2(0.66, 1.24)
		_crowd_quad.material = material
	# Signed distances along the outside wall, centred on start/finish.
	_build_stand("MainFrontstretch",-265.0,265.0,65,10.0)
	_build_stand("TurnOneWing",272.0,475.0,58,10.0)
	_build_stand("TurnFourWing",-475.0,-272.0,58,10.0)
	_build_stand("TurnOneEnd",482.0,540.0,42,10.0)
	_build_stand("TurnFourEnd",-540.0,-482.0,42,10.0)
	_build_press_box()
	_build_fence()
	_build_infield_fence(infield_fence)
	_build_frontstretch()
	_build_lights()
	_build_scoreboard()
	_build_camping()
	_build_venue_approaches()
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
	return row*0.84+(2.8 if row >= 23 else 0.0)+(2.8 if row >= 44 else 0.0)

func _build_frontstretch() -> void:
	_begin_group("StartFinish")
	var row: Array = _wall[0]
	var flagstand := preload("res://content/tracks/kansas/frontstretch.gd").new()
	flagstand.name = "Flagstand"
	_group.add_child(flagstand)
	flagstand.build(_v(row[3]), _frame(0.0).out, _bank_point(0.0, 2.0).y)

	# Follow the dogleg one glyph at a time so paint stays on the wall face.
	const TEXT := "KANSAS SPEEDWAY"
	const FONT_SIZE := 64
	const PIXEL_SIZE := 0.013
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.1
	var cursor := font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * PIXEL_SIZE * 0.5
	for character in TEXT:
		var advance := font.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * PIXEL_SIZE
		var station := cursor - advance * 0.5
		cursor -= advance
		if character == " ":
			continue
		var wrapped := fposmod(station, _length)
		var i := clampi(_distances.bsearch(wrapped) - 1, 0, _wall.size() - 2)
		var t := inverse_lerp(_distances[i], _distances[i + 1], wrapped)
		var outward: Vector3 = _frame(station).out
		var label := Label3D.new()
		label.text = character
		label.font = font
		label.font_size = FONT_SIZE
		label.pixel_size = PIXEL_SIZE
		label.outline_size = 0
		label.shaded = true
		label.modulate = Color("eee9d9")
		label.position = _v(_wall[i][1]).lerp(_v(_wall[i + 1][1]), t) + Vector3.UP * 0.63 - outward * 0.02
		label.rotation.y = atan2(-outward.x, -outward.z)
		_group.add_child(label)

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
	if _crowd_quad != null:
		for first_bay in range(0, bays, CROWD_BAYS_PER_BATCH):
			var end_bay := mini(first_bay + CROWD_BAYS_PER_BATCH, bays)
			_build_crowd_batch(start, bay_width, first_bay, end_bay, rows)

func _build_crowd_batch(start: float, bay_width: float, first_bay: int, end_bay: int, rows: int) -> void:
	# Keep the vertical rails between bays and the cross-aisles between rows clear.
	var seat_width := bay_width - 1.2
	var seats_per_row := floori(seat_width / 0.68)
	var capacity := (end_bay - first_bay) * seats_per_row * rows
	var section_position := absf(start + (first_bay + end_bay) * 0.5 * bay_width)
	var fill := lerpf(0.82, 0.44, smoothstep(120.0, 545.0, section_position))
	fill += 0.07 * sin(section_position * 0.054)
	var sprites := MultiMesh.new()
	sprites.transform_format = MultiMesh.TRANSFORM_3D
	sprites.use_colors = true
	sprites.use_custom_data = true
	sprites.mesh = _crowd_quad
	sprites.instance_count = roundi(capacity * fill)
	var seats_left := capacity
	var spectator := 0
	for bay in range(first_bay, end_bay):
		for seat in range(seats_per_row):
			var s := start + bay * bay_width + 0.6 + (seat + 0.5) * seat_width / seats_per_row
			var frame := _frame(s)
			var outward: Vector3 = frame.out
			var basis := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
			var base: Vector3 = frame.base + outward * _stand_offset + Vector3.UP * _stand_lift
			for row in range(rows):
				var occupied := _crowd_random.randi_range(1, seats_left) <= sprites.instance_count - spectator
				seats_left -= 1
				if not occupied:
					continue
				var position := base + outward * (_row_depth(row) + 0.42)
				position += Vector3.UP * (1.2 + row * 0.42 + 0.21 + 0.52)
				position += basis.x * _crowd_random.randf_range(-0.09, 0.09)
				var size := _crowd_random.randf_range(0.92, 1.05)
				sprites.set_instance_transform(spectator, Transform3D(basis.scaled(Vector3.ONE * size), position))
				sprites.set_instance_color(spectator, Color(SHIRT_COLORS[_crowd_random.randi_range(0, SHIRT_COLORS.size() - 1)]))
				sprites.set_instance_custom_data(spectator, Color(_crowd_random.randf(), _crowd_random.randf(),
					_crowd_random.randf(), _crowd_random.randf()))
				spectator += 1
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "RaceCrowd%d" % (first_bay + 1)
	crowd.multimesh = sprites
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crowd.set_meta("seat_capacity", capacity)
	_group.add_child(crowd)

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

func _build_infield_fence(strips: Array) -> void:
	_begin_group("InfieldCatchFence")
	var distance := 0.0
	var next_post := 0.0
	var previous_end := Vector3.INF
	for rows in strips:
		var start := (_v(rows[0][0]) + _v(rows[0][3])) * 0.5
		if not start.is_equal_approx(previous_end):
			distance = 0.0
			next_post = 0.0
		for i in range(rows.size() - 1):
			var a := (_v(rows[i][0]) + _v(rows[i][3])) * 0.5
			var b := (_v(rows[i + 1][0]) + _v(rows[i + 1][3])) * 0.5
			var top_a := (_v(rows[i][1]) + _v(rows[i][2])) * 0.5
			var top_b := (_v(rows[i + 1][1]) + _v(rows[i + 1][2])) * 0.5
			var length := a.distance_to(b)
			if length <= 0.001:
				continue
			_quad("Wire", a, b, top_b, top_a, Vector2(distance, 0), Vector2(distance + length, top_b.y - b.y))
			_beam("Steel", top_a, top_b, 0.022)
			while next_post < distance + length:
				var t := (next_post - distance) / length
				_beam("Steel", a.lerp(b, t), top_a.lerp(top_b, t), 0.055)
				next_post += 4.0
			distance += length
		previous_end = (_v(rows[-1][0]) + _v(rows[-1][3])) * 0.5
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
	_box("BayInterior", base + Vector3.UP * 2.2, Vector3(width - 0.68, 4.4, depth - 3.8))
	for x in [-width * 0.5 + 0.18, width * 0.5 - 0.18]:
		_box("Cream", base + Vector3(x, 2.2, 0), Vector3(0.36, 4.4, depth))
		var gable_x: float = base.x + x + signf(x) * 0.181
		_triangle("Cream", Vector3(gable_x, base.y + 4.4, base.z + signf(x) * depth * 0.5),
			Vector3(gable_x, base.y + 5.48, base.z), Vector3(gable_x, base.y + 4.4, base.z - signf(x) * depth * 0.5))
	for x in range(-48, 49, 24):
		_box("RVSilver", base + Vector3(x, 5.59, 0), Vector3(2.2, 0.35, 1.1))
	for side in [-1.0,1.0]:
		var a := base+Vector3(-width*0.5-0.6,4.55,side*(depth*0.5+0.6))
		var b := base+Vector3(width*0.5+0.6,4.55,side*(depth*0.5+0.6))
		var c := base+Vector3(width*0.5+0.6,5.5,0)
		var d := base+Vector3(-width*0.5-0.6,5.5,0)
		if side < 0: _quad("Roof",a,d,c,b)
		else: _quad("Roof",a,b,c,d)
		var facade: float = side * depth * 0.5
		_box("Cream", base + Vector3(0, 3.98, facade), Vector3(width, 1.0, 0.28))
		_box("DarkSteel", base + Vector3(0, 4.44, facade + side * 0.18), Vector3(width, 0.19, 0.3))
		var bays := floori(width / 6.0)
		var bay_width := width / bays
		for i in range(bays):
			var x := -width * 0.5 + (i + 0.5) * bay_width
			var is_open := posmod(i + roundi(base.z) + int(side), 8) in [0, 3]
			_box("Cream", base + Vector3(x - bay_width * 0.5 + 0.42, 1.75, facade), Vector3(0.84, 3.5, 0.28))
			var door_bottom := 2.72 if is_open else 0.04
			_box("Door", base + Vector3(x + 0.42, (3.53 + door_bottom) * 0.5, facade - side * 0.15),
				Vector3(bay_width - 0.83, 3.53 - door_bottom, 0.11))
			for height in [0.65, 1.19, 1.73, 2.27, 2.81, 3.35]:
				if height > door_bottom:
					_box("DarkSteel", base + Vector3(x + 0.42, height, facade - side * 0.089), Vector3(bay_width - 0.91, 0.032, 0.014))
			if is_open:
				_box("Red", base + Vector3(x - 1.29, 0.58, facade + side * 0.85), Vector3(0.72, 1.16, 0.53))
				_box("DarkSteel", base + Vector3(x - 1.29, 1.17, facade + side * 0.85), Vector3(0.75, 0.08, 0.56))
				_box("GaragePaint", base + Vector3(x + 2.4, 0.025, facade + side * 1.85), Vector3(0.11, 0.016, 2.9))

# Broad earthwork slopes, not a flat plane with green colouring. The profile
# follows the outside wall but never changes the source road or wall heights.
func _bank_point(s: float, offset: float) -> Vector3:
	var frame := _frame(s)
	var p: Vector3 = frame.base+frame.out*offset
	var base: float = frame.base.y
	var wave := sin(s*0.003)*0.5+sin(s*0.009)*0.25
	var heights := [base,base,base+0.2,base+3.3,base+7.0+wave,base+8.0+wave,
		base+8.0+wave,base+7.6+wave,base+7.6+wave,base+7.6+wave,base+4.0,base+0.5,-0.18]
	p.y = heights[-1]
	for i in range(BANK_OFFSETS.size()-1):
		if offset <= BANK_OFFSETS[i+1]:
			p.y = lerpf(heights[i], heights[i+1], clampf(inverse_lerp(BANK_OFFSETS[i], BANK_OFFSETS[i+1], offset), 0.0, 1.0))
			break
	if offset > 12.0 and offset < 62.0:
		var gap := _access_distance(s)
		var blend := 1.0 - smoothstep(ACCESS_HALF_WIDTH, ACCESS_SHOULDER, gap)
		var ramp := lerpf(heights[2], heights[5], inverse_lerp(12.0, 62.0, offset))
		p.y = lerpf(p.y, ramp, blend)
	return p

func _access_distance(s: float) -> float:
	var distance := INF
	for access in BACKSTRETCH_ACCESS:
		distance = minf(distance, absf(s - access))
	return distance

func _build_earth_banks() -> void:
	_begin_group("GrassBanks")
	var segments := ceili(_length/8.0)
	var stations: Array[float] = []
	for i in range(segments + 1):
		stations.append(float(i) / segments * _length)
	# Mesh the exact edges so paving and collision follow the same cut profile.
	for access in BACKSTRETCH_ACCESS:
		for offset in [-ACCESS_SHOULDER, CAMP_START, -ACCESS_HALF_WIDTH,
				ACCESS_HALF_WIDTH, ACCESS_SHOULDER, CAMP_END]:
			stations.append(access + offset)
	stations.sort()
	for i in range(stations.size() - 1):
		var a := stations[i]
		var b := stations[i + 1]
		if a == b:
			continue
		var middle := (a + b) * 0.5
		var on_access := _access_distance(middle) < ACCESS_HALF_WIDTH
		var on_campsite := false
		for access in BACKSTRETCH_ACCESS:
			if middle > access + CAMP_START and middle < access + CAMP_END:
				on_campsite = true
				break
		for j in range(BANK_OFFSETS.size() - 1):
			var material := "Grass"
			if j in [1, 5, 8] or (on_access and j in [2, 3, 4]):
				material = "Asphalt"
			elif on_campsite and j == 6:
				material = "CampGravel"
			var inner: float = BANK_OFFSETS[j]
			var outer: float = BANK_OFFSETS[j + 1]
			_triangle(material, _bank_point(a, inner), _bank_point(b, inner), _bank_point(b, outer))
			_triangle(material, _bank_point(a, inner), _bank_point(b, outer), _bank_point(a, outer))
	var profiles: Array = []
	for s in [700.0,1220.0,1750.0]:
		# Probe inside faces, clear of the exact asphalt/grass shared edge.
		profiles.append([_bank_point(s,16.0),_bank_point(s,65.0),_bank_point(s,210.0)])
	_group.set_meta("validation_profiles",profiles)
	_commit("Grass")
	if not Engine.is_editor_hint():
		_group.get_node("Asphalt").create_trimesh_collision()
		_group.get_node("CampGravel").create_trimesh_collision()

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
	_begin_group("FrontstretchSuites")
	# Kansas's long cream/yellow facade, dark glazing and blue stair towers.
	for i in range(26):
		var s := -182.0+(i+0.5)*14.0
		var frame := _frame(s)
		var out: Vector3 = frame.out
		var across := Vector3(out.z,0,-out.x)
		var basis := Basis(across,Vector3.UP,out)
		var base: Vector3 = frame.base+out*78.0
		_arc_box("Cream",s-7.0,s+7.0,70.0,86.0,29.0,40.4)
		for floor_index in range(3):
			var h := 29.0+floor_index*3.8
			_arc_box("Glass",s-6.8,s+6.8,69.90,70.03,h+0.8,h+3.2)
			_arc_box("Glass",s-6.8,s+6.8,85.97,86.10,h+0.8,h+3.2)
			_arc_box("Gold",s-7.0,s+7.0,69.8,70.1,h,h+0.8)
			_arc_box("Gold",s-7.0,s+7.0,85.9,86.2,h,h+0.8)
			for mullion in [-4.6, 0.0, 4.6]:
				_arc_box("Steel", s + mullion - 0.095, s + mullion + 0.095, 69.78, 70.0, h + 0.78, h + 3.25)
				_arc_box("Steel", s + mullion - 0.095, s + mullion + 0.095, 85.94, 86.17, h + 0.78, h + 3.25)
			_arc_box("Cream", s - 6.95, s + 6.95, 69.52, 70.05, h + 0.71, h + 0.89)
		if i % 4 == 0:
			_arc_box("DarkSteel", s - 1.55, s + 1.55, 85.96, 86.12, 29.12, 31.7)
			_arc_box("Cream", s - 1.9, s + 1.9, 85.93, 87.6, 31.68, 31.9)
		_arc_box("Gold",s-7.0,s+7.0,68.8,87.2,40.4,41.1)
		for d in [-6.0,6.0]:
			var foot := _bank_point(s,78.0+d)
			_beam("DarkSteel",foot,base+out*d+Vector3.UP*29.0,0.34)
	for s in [-188.0,0.0,188.0]:
		var frame := _frame(s)
		var out: Vector3 = frame.out
		var basis := Basis(Vector3(out.z,0,-out.x),Vector3.UP,out)
		var foot := _bank_point(s,89.0)
		var top: float = frame.base.y+43.5
		_box("Blue",Vector3(foot.x,(foot.y+top)*0.5,foot.z),Vector3(10.0,top-foot.y,13.0),basis)
		for h in range(16,43,4):
			_box("Glass",Vector3(foot.x,float(h),foot.z)+out*6.54,Vector3(5.5,1.8,0.08),basis)
	# Period-style open steel lift/communications tower behind the centre.
	var center := _bank_point(0.0,111.0)
	for side in [-1.0,1.0]:
		_beam("White",center+Vector3(side*3,0,0),center+Vector3(side*3,51,0),0.16)
	for h in range(0,48,6):
		_beam("White",center+Vector3(-3,h,0),center+Vector3(3,h+6,0),0.08)
		_beam("White",center+Vector3(3,h,0),center+Vector3(-3,h+6,0),0.08)
	var sign_frame := _frame(0)
	var sign_base: Vector3 = sign_frame.base+sign_frame.out*68.7+Vector3.UP*40.7
	_label("KANSAS SPEEDWAY",sign_base,0.047,PI)
	_commit()

func _vehicle_box(material: String, origin: Vector3, basis: Basis, offset: Vector3, size: Vector3) -> void:
	_box(material, origin + basis * offset, size, basis)

func _vehicle_shell(material: String, origin: Vector3, basis: Basis, width: float,
		length: float, sill: float, roof: float, bevel: float) -> void:
	# A short roof chamfer catches light across the body and rounds the corners.
	var half_width := width * 0.5
	var half_length := length * 0.5
	var outline := [Vector2(-half_width, -half_length + bevel), Vector2(-half_width, half_length - bevel),
		Vector2(-half_width + bevel, half_length), Vector2(half_width - bevel, half_length),
		Vector2(half_width, half_length - bevel), Vector2(half_width, -half_length + bevel),
		Vector2(half_width - bevel, -half_length), Vector2(-half_width + bevel, -half_length)]
	var rails: Array[PackedVector3Array] = []
	for height in [sill, roof - bevel, roof]:
		var rail := PackedVector3Array()
		var inset := 0.89 if height == roof else 1.0
		for point in outline:
			rail.append(origin + basis * Vector3(point.x * inset, height, point.y * (0.985 if height == roof else 1.0)))
		rails.append(rail)
	for i in range(outline.size()):
		var next := (i + 1) % outline.size()
		_quad(material, rails[0][next], rails[1][next], rails[1][i], rails[0][i])
		_quad(material, rails[1][next], rails[2][next], rails[2][i], rails[1][i])
	for i in range(1, outline.size() - 1):
		_triangle(material, rails[2][0], rails[2][i], rails[2][i + 1])
	var floor_rail := rails[0]
	_quad(material, floor_rail[0], floor_rail[5], floor_rail[4], floor_rail[1])
	_quad(material, floor_rail[1], floor_rail[4], floor_rail[3], floor_rail[2])
	_quad(material, floor_rail[5], floor_rail[0], floor_rail[7], floor_rail[6])

func _vehicle_axle(origin: Vector3, basis: Basis, lateral: float, z: float, radius: float) -> void:
	var axle := basis * Basis(Vector3.FORWARD, PI * 0.5)
	var tire_basis := axle * Basis.from_scale(Vector3(radius, 0.28, radius))
	var hub_basis := axle * Basis.from_scale(Vector3(radius * 0.52, 0.05, radius * 0.52))
	for side in [-1.0, 1.0]:
		var wheel := origin + basis * Vector3(side * lateral, radius, z)
		_builder("Rubber").append_from(_wheel_mesh, 0, Transform3D(tire_basis, wheel))
		_builder("WheelHub").append_from(_wheel_mesh, 0, Transform3D(hub_basis, wheel + basis.x * side * 0.146))

func _hauler(center: Vector3, index: int, occupied: bool) -> void:
	var colour: String = ["RVWhite", "Blue", "RVSilver", "RVMaroon"][index % 4]
	_vehicle_shell(colour, center, Basis.IDENTITY, 2.59, 14.6, 0.97, 3.95, 0.15)
	_vehicle_box("RVWhite", center, Basis.IDENTITY, Vector3(0, 3.95, 0), Vector3(2.33, 0.05, 14.25))
	_vehicle_box("VehicleTrim", center, Basis.IDENTITY, Vector3(0, 0.8, 0.7), Vector3(2.35, 0.32, 13.6))
	_vehicle_box("Door", center, Basis.IDENTITY, Vector3(0, 2.31, -7.31), Vector3(2.22, 2.47, 0.06))
	for side in [-1.0, 1.0]:
		_vehicle_box("RVSilver", center, Basis.IDENTITY, Vector3(side * 1.3, 1.35, -0.5), Vector3(0.025, 0.18, 12.35))
		_vehicle_box("Red", center, Basis.IDENTITY, Vector3(side * 0.98, 1.05, -7.35), Vector3(0.27, 0.15, 0.06))
	for z in [-5.35, -4.11]:
		_vehicle_axle(center, Basis.IDENTITY, 1.03, z, 0.50)
	if occupied:
		var cab := center + Vector3(0, 0, 7.8)
		_vehicle_shell(colour, cab, Basis.IDENTITY, 2.48, 3.1, 0.75, 3.28, 0.21)
		_vehicle_shell(colour, cab + Vector3(0, 0, 2.05), Basis.IDENTITY, 2.06, 1.65, 0.72, 1.78, 0.18)
		_vehicle_box("Glass", cab, Basis.IDENTITY, Vector3(0, 2.25, 1.56), Vector3(2.12, 0.82, 0.035))
		_vehicle_box("VehicleTrim", cab, Basis.IDENTITY, Vector3(0, 1.18, 2.89), Vector3(1.42, 0.72, 0.06))
		for side in [-1.0, 1.0]:
			_vehicle_box("Glass", cab, Basis.IDENTITY, Vector3(side * 1.25, 2.25, 0.64), Vector3(0.035, 0.75, 1.08))
			_vehicle_box("RVWhite", cab, Basis.IDENTITY, Vector3(side * 0.86, 1.39, 2.88), Vector3(0.28, 0.24, 0.075))
		for z in [-1.45, 1.82]:
			_vehicle_axle(cab, Basis.IDENTITY, 1.02, z, 0.50)
	else:
		for side in [-1.0, 1.0]:
			_vehicle_box("DarkSteel", center, Basis.IDENTITY, Vector3(side * 0.81, 0.48, 4.77), Vector3(0.16, 0.96, 0.16))

func _build_paddock() -> void:
	_begin_group("Paddock")
	# Three pairs of long blue-roof garages, separated by the central plaza.
	for x in [-185.0,185.0]:
		for z in [-90.0,0.0,90.0]:
			_garage(Vector3(x,0.12,z),139.0,18.0)
	for row in range(3):
		for side in [-1.0,1.0]:
			for i in range(15):
				var slot := i + row * 15 + (45 if side > 0 else 0)
				if slot % 11 in [2, 8]:
					continue
				var z := 48.0 - row * 90.0 + 1.5 * sin(slot * 2.71)
				_hauler(Vector3(side * (82.0 + i * 14.0), 0.12, z), slot, slot % 4 != 0)
	# Low sandstone-coloured race-control/media buildings on the central axis.
	_box("Cream",Vector3(0,3.0,83),Vector3(50,5.8,25))
	_box("Gold",Vector3(0,6.1,83),Vector3(52,0.4,27))
	for x in range(-21,24,6):
		_box("Glass",Vector3(x,3.5,95.54),Vector3(4.2,2.0,0.08))
	_label("KANSAS SPEEDWAY",Vector3(0,5.4,95.61),0.021,0)
	for side in [-1.0,1.0]:
		_box("Cream",Vector3(side*26,2.0,-36),Vector3(22,3.8,18))
		_box("Roof",Vector3(side*26,4.15,-36),Vector3(23,0.5,19))
		_box("Blue",Vector3(side*26,4.7,15),Vector3(24,0.6,22))
		for x in [-10.0,10.0]:
			for z in [-9.0,9.0]:
				_beam("White",Vector3(side*26+x,0.12,15+z),Vector3(side*26+x,4.5,15+z),0.09)
	# Victory-lane canopy and fuel island; no modern road-course paving.
	_box("Blue",Vector3(0,5.1,119),Vector3(18,0.65,10))
	for x in [-7.0,7.0]:
		_beam("Gold",Vector3(x,0.12,119),Vector3(x,5,119),0.15)
	# Keep the fuel island behind the imported straight pit service lane.
	_box("Gold",Vector3(-50,4.9,112),Vector3(23,0.6,11))
	for x in [-59.0,-41.0]:
		for z in [108.0,116.0]:
			_beam("Blue",Vector3(x,0.12,z),Vector3(x,4.7,z),0.11)
	for x in [-55.0,-50.0,-45.0]:
		_box("White",Vector3(x,1.25,112),Vector3(1.2,2.2,0.8))
	# Mark the central service lane and protect the walkway at the canopy ends.
	for z in range(-133, 71, 13):
		_box("GaragePaint", Vector3(0, 0.145, z), Vector3(0.17, 0.018, 6.0))
	for side in [-1.0, 1.0]:
		_box("Concrete", Vector3(side * 44.6, 0.21, -7.0), Vector3(0.38, 0.18, 194.0))
		for z in [-22.0, 35.0, 68.0]:
			for x in [9.6, 12.2, 14.8]:
				_box("GaragePaint", Vector3(side * x, 0.145, z), Vector3(0.62, 0.018, 4.0))
			_box("Gold", Vector3(side * 16.8, 0.55, z), Vector3(0.16, 0.86, 0.16))
	_commit()

func _camper(center: Vector3, basis: Basis, index: int, hitched := false) -> void:
	var style := index % 3
	var paint: String = ["RVWhite", "RVSand", "RVWhite", "RVSilver"][index % 4]
	var stripe: String = ["RVTeal", "RVMaroon", "Blue", "DarkSteel"][floori(index / 3.0) % 4]
	var length: float = [10.6, 8.6, 7.8][style]
	var roof: float = [3.38, 3.16, 2.94][style]
	var width: float = [2.59, 2.54, 2.43][style]
	var nose := length * 0.5
	var cab_forward := 0.0
	if style == 1:
		# The cab-over bunk projects above a narrower van cab and hood.
		_vehicle_shell(paint, center, basis, width, length - 1.55, 0.64, roof, 0.25)
		_vehicle_shell(paint, center + basis.z * (nose - 0.9), basis, width, 1.95, 2.24, roof - 0.07, 0.24)
		cab_forward = nose - 0.51
		_vehicle_shell(paint, center + basis.z * cab_forward, basis, 1.98, 1.9, 0.58, 2.23, 0.16)
		_vehicle_shell(paint, center + basis.z * (cab_forward + 1.05), basis, 1.85, 0.94, 0.58, 1.25, 0.12)
		_vehicle_box("Glass", center, basis, Vector3(0, 1.82, cab_forward + 0.96), Vector3(1.71, 0.59, 0.06))
		_vehicle_box("VehicleTrim", center, basis, Vector3(0, 0.8, cab_forward + 1.54), Vector3(1.64, 0.25, 0.06))
		for side in [-1.0, 1.0]:
			_vehicle_box("Glass", center, basis, Vector3(side * 1.0, 1.83, cab_forward + 0.34), Vector3(0.04, 0.56, 1.0))
			_vehicle_box("RVWhite", center, basis, Vector3(side * 0.71, 0.97, cab_forward + 1.54), Vector3(0.24, 0.17, 0.06))
	else:
		_vehicle_shell(paint, center, basis, width, length, 0.63, roof, 0.26)
	if style == 0:
		for side in [-1.0, 1.0]:
			_vehicle_box("Glass", center, basis, Vector3(side * 0.51, 2.44, nose + 0.018), Vector3(0.95, 0.87, 0.04))
			_vehicle_box("RVWhite", center, basis, Vector3(side * 0.87, 1.04, nose + 0.045), Vector3(0.34, 0.19, 0.07))
			_vehicle_box("VehicleTrim", center, basis, Vector3(side * 1.42, 2.32, nose - 0.28), Vector3(0.19, 0.28, 0.22))
		_vehicle_box("VehicleTrim", center, basis, Vector3(0, 0.78, nose + 0.07), Vector3(2.12, 0.22, 0.18))
	if style == 2:
		_vehicle_box("RVSilver", center, basis, Vector3(0, 0.53, nose + 0.51), Vector3(0.7, 0.14, 1.28))
		_vehicle_box("Glass", center, basis, Vector3(0, 1.98, nose + 0.02), Vector3(1.31, 0.59, 0.06))
		if hitched:
			var truck := center + basis.z * (nose + 3.75)
			_vehicle_shell(stripe, truck, basis, 1.94, 5.18, 0.41, 1.18, 0.13)
			_vehicle_shell(stripe, truck + basis.z * 0.25, basis, 1.84, 2.08, 1.03, 1.94, 0.13)
			_vehicle_box("Glass", truck, basis, Vector3(0, 1.49, 1.3), Vector3(1.53, 0.55, 0.05))
			_vehicle_box("VehicleTrim", truck, basis, Vector3(0, 1.18, -1.67), Vector3(1.6, 0.055, 1.36))
			for side in [-1.0, 1.0]:
				_vehicle_box("Glass", truck, basis, Vector3(side * 0.93, 1.52, 0.34), Vector3(0.04, 0.48, 1.53))
				_vehicle_box("RVWhite", truck, basis, Vector3(side * 0.72, 0.89, 2.61), Vector3(0.29, 0.17, 0.06))
			for z in [-1.68, 1.71]:
				_vehicle_axle(truck, basis, 0.83, z, 0.40)
		else:
			_vehicle_box("DarkSteel", center, basis, Vector3(0, 0.27, nose + 0.82), Vector3(0.15, 0.54, 0.15))
	var rear := nose - (0.775 if style == 1 else 0.0)
	_vehicle_box("Glass", center, basis, Vector3(0, roof - 0.87, -rear - 0.02), Vector3(1.23, 0.58, 0.05))
	_vehicle_box("RVWhite", center, basis, Vector3(0, roof + 0.13, -1.26), Vector3(0.85, 0.28, 1.1))
	_vehicle_box("RVSilver", center, basis, Vector3(0.35, roof + 0.06, 0.65), Vector3(0.58, 0.14, 0.55))
	var body_side := width * 0.5
	for side in [-1.0, 1.0]:
		_vehicle_box(stripe, center, basis, Vector3(side * (body_side + 0.012), 1.41, 0), Vector3(0.026, 0.29, length - (2.1 if style == 1 else 0.64)))
		for z in [-rear + 1.12, -0.85, 0.67]:
			_vehicle_box("VehicleTrim", center, basis, Vector3(side * (body_side + 0.013), roof - 1.0, z), Vector3(0.027, 0.72, 1.30))
			_vehicle_box("Glass", center, basis, Vector3(side * (body_side + 0.028), roof - 0.99, z), Vector3(0.026, 0.59, 1.16))
		_vehicle_box("Red", center, basis, Vector3(side * (body_side - 0.32), 0.97, -rear - 0.026), Vector3(0.27, 0.16, 0.06))
		_vehicle_box("SignalAmber", center, basis, Vector3(side * (body_side + 0.016), 0.87, -rear + 0.65), Vector3(0.04, 0.12, 0.21))
	_vehicle_box("Door", center, basis, Vector3(body_side + 0.019, 1.51, 1.78), Vector3(0.045, 1.76, 0.78))
	_vehicle_box("Glass", center, basis, Vector3(body_side + 0.045, 1.99, 1.78), Vector3(0.028, 0.51, 0.58))
	_vehicle_box("VehicleTrim", center, basis, Vector3(body_side + 0.085, 0.57, 1.78), Vector3(0.25, 0.13, 0.71))
	var axle_positions: Array = [[-3.20, 3.26], [-2.46, 3.73], [-0.86, 0.16]][style]
	for z in axle_positions:
		_vehicle_axle(center, basis, body_side - 0.17 if style != 1 or z < 0 else 0.82, z, 0.43)

func _build_camping() -> void:
	_begin_group("BackstretchCamping")
	for cluster in range(BACKSTRETCH_ACCESS.size()):
		var access: float = BACKSTRETCH_ACCESS[cluster]
		for down_slope in [15.0, 58.0]:
			for side in [-1.0, 1.0]:
				var foot := _bank_point(access + side * 5.8, down_slope)
				_box("White", foot + Vector3.UP * 0.56, Vector3(0.13, 1.12, 0.13))
				_box("Gold", foot + Vector3.UP * 0.92, Vector3(0.14, 0.22, 0.14))
		for row in range(2):
			var count: int = [6, 5, 6][cluster] - row
			for i in range(count):
				var s := access + 13.0 + row * 5.0 + i * 10.7 + sin(i * 3.2 + cluster) * 0.8
				var center := _bank_point(s, 74.0 + row * 7.3)
				var out: Vector3 = _frame(s).out
				var basis := Basis(Vector3.UP.cross(out), Vector3.UP, out) * Basis(Vector3.UP, PI * 0.5)
				_camper(center, basis * Basis.from_scale(Vector3(0.95, 1.0, 0.87)), i + 2 * row + cluster)
				if row == 0 and (i + cluster) % 3 == 0:
					_camper_awning(center, basis, "RVTeal" if cluster % 2 == 0 else "RVSand")
	# Small groups leave open sightlines and gaps between the campsite entrances.
	for cluster in range(5):
		var cluster_x: float = [-249.0, -146.0, -69.0, 89.0, 203.0][cluster]
		for i in range([5, 4, 4, 5, 6][cluster]):
			var index := cluster * 5 + i
			var center := Vector3(cluster_x + i * 9.5 + 0.65 * sin(index * 2.0), 0.12, -195.0 + 1.25 * sin(index * 2.7))
			var yaw := PI if index % 4 == 1 else 0.0
			var basis := Basis(Vector3.UP, yaw + 0.065 * cos(index * 2.2))
			_vehicle_box("CampGravel", center, basis, Vector3(0, 0.012, 0), Vector3(3.2, 0.026, 11.6))
			_camper(center + Vector3.UP * 0.025, basis, index, yaw == 0.0 and index % 2 == 0)
			if index % 3 != 2 and index % 4 != 0:
				_camper_awning(center, basis, "RVMaroon" if cluster % 2 == 0 else "RVTeal")
			if i == 0 or i == 3:
				_vehicle_box("Door", center, basis, Vector3(2.5, 0.42, 3.8), Vector3(0.32, 0.84, 0.27))
	_commit()

func _camper_awning(center: Vector3, basis: Basis, cloth: String) -> void:
	var inner_a := center + basis * Vector3(1.25, 2.75, -1.72)
	var inner_b := center + basis * Vector3(1.25, 2.75, 2.22)
	var outer_a := center + basis * Vector3(3.13, 2.34, -1.72)
	var outer_b := center + basis * Vector3(3.13, 2.34, 2.22)
	_quad(cloth, inner_a, outer_a, outer_b, inner_b)
	_quad(cloth, inner_b - Vector3.UP * 0.025, outer_b - Vector3.UP * 0.025,
		outer_a - Vector3.UP * 0.025, inner_a - Vector3.UP * 0.025)
	_beam("RVSilver", outer_a, outer_b, 0.027)
	for point in [outer_a, outer_b]:
		_beam("RVSilver", point - Vector3.UP * 2.34, point, 0.025)

func _build_scoreboard() -> void:
	_begin_group("ScoringPylon")
	var base := Vector3(0,0.12,-148)
	_box("DarkSteel",base+Vector3.UP*23.0,Vector3(3.2,46.0,3.2))
	_box("Blue",base+Vector3.UP*43.0,Vector3(9,5,6))
	_box("Concrete", base + Vector3.UP * 0.17, Vector3(6.7, 0.34, 5.8))
	for side in [-1.0,1.0]:
		var yaw := 0.0 if side > 0 else PI
		_label("KANSAS",base+Vector3(0,43.0,side*3.06),0.019,yaw)
		for row in range(6):
			var height := 39.0 - row * 3.35
			_box("BayInterior", base + Vector3(0.0, height, side * 1.65), Vector3(3.1, 2.65, 0.18))
			var text: String = ["LAP 001", "01   01", "02   04", "03   08", "04   12", "05   21"][row]
			_label(text, base + Vector3(0, height, side * 1.76), 0.012, yaw)
	# Small repeated venue boards along the open backstretch crest.
	for s in [940.0, 1110.0, 1330.0, 1505.0]:
		var frame := _frame(s)
		var out: Vector3 = frame.out
		var basis := Basis(Vector3(out.z,0,-out.x),Vector3.UP,out)
		var center := _bank_point(s,58.0)+Vector3.UP*2.0
		_box("Blue",center,Vector3(29,3.5,0.35),basis)
		for offset in [-10.0, 10.0]:
			var mount: Vector3 = center + basis.x * offset + out * 0.36
			_beam("DarkSteel", mount - Vector3.UP * 2.03, mount + Vector3.UP * 1.5, 0.105)
		_label("KANSAS SPEEDWAY",center-out*0.22,0.018,atan2(-out.x,-out.z))
	_commit()

func _build_lights() -> void:
	_begin_group("TrackLighting")
	for i in range(36):
		var s := float(i)/36.0*_length
		var frame := _frame(s)
		var base := _bank_point(s,15.0)
		var top := base+Vector3.UP*32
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

func _build_venue_approaches() -> void:
	_begin_group("VenueApproaches")
	# Keep exterior paving outside the graded banks and link to their far edge.
	_box("Asphalt", Vector3(0, -0.184, 532), Vector3(1100, 0.06, 9.5))
	for s in [-210.0, 210.0]:
		var entrance := _bank_point(s, 210.0)
		var junction := Vector3(entrance.x * 1.15, -0.154, 532)
		var heading := (junction - Vector3(entrance.x, junction.y, entrance.z)).normalized()
		var shoulder := heading.cross(Vector3.UP) * 4.1
		entrance.y = junction.y
		_quad("Asphalt", entrance - shoulder, junction - shoulder, junction + shoulder, entrance + shoulder)
	for side in [-1.0, 1.0]:
		var lot_x: float = side * 331.0
		for z in [574.0, 625.0]:
			_box("CampGravel", Vector3(lot_x, -0.187, z), Vector3(175, 0.058, 33))
			_box("Asphalt", Vector3(lot_x, -0.183, z), Vector3(175, 0.064, 7.5))
			for lane_side in [-1.0, 1.0]:
				for x in range(-80, 81, 5):
					_box("RoadPaint", Vector3(lot_x + x, -0.143, z + lane_side * 7.8), Vector3(0.13, 0.014, 5.3))
		_box("Asphalt", Vector3(lot_x + side * 82, -0.178, 579), Vector3(9, 0.064, 96))
		# Gravel and steel at the ends of the terrace access tracks.
		for access in BACKSTRETCH_ACCESS:
			var foot := _bank_point(access + side * 5.4, 17.0)
			_box("Concrete", foot + Vector3.UP * 0.08, Vector3(0.53, 0.24, 0.53))
			_box("DarkSteel", foot + Vector3.UP * 0.76, Vector3(0.14, 1.45, 0.14))
			_box("SignalAmber", foot + Vector3.UP * 1.48, Vector3(0.16, 0.16, 0.16))
	_commit()

func _build_trees() -> void:
	var forest := Node3D.new()
	forest.name = "DistantTrees"
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2001
	var poses: Array[Transform3D] = []
	# Loosely spaced groves leave broad uninterrupted fields near the oval.
	for grove in [Vector4(-920, -180, 125, 210), Vector4(-715, -525, 162, 85),
			Vector4(-230, -668, 189, 70), Vector4(301, -650, 144, 116),
			Vector4(730, -583, 154, 128), Vector4(937, -246, 115, 177),
			Vector4(974, 231, 141, 112), Vector4(-936, 405, 109, 155),
			Vector4(676, 718, 143, 104), Vector4(-608, 796, 150, 128)]:
		for i in range(56):
			var angle := rng.randf_range(-PI, PI)
			var spread := sqrt(rng.randf())
			var p := Vector3(grove.x + cos(angle) * grove.z * spread, -0.19,
				grove.y + sin(angle) * grove.w * spread)
			var height := rng.randf_range(6.5, 16.0)
			var width := height * rng.randf_range(0.48, 0.86)
			var basis := Basis(Vector3.UP, angle) * Basis.from_scale(Vector3(width, height, width * rng.randf_range(0.76, 1.12)))
			poses.append(Transform3D(basis, p))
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
