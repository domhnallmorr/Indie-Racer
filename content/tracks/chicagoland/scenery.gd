@tool
extends Node3D
## Early-2000s Chicagoland: blue/yellow stands, glazed central tower and four garages.
## Seating dimensions are authored; native road and pit data remain untouched.
const SurfaceMaterials = preload("res://content/tracks/kansas/surface_materials.gd")
const GroundsProps = preload("res://content/tracks/chicagoland/grounds_props.gd")
const INFIELD_HEIGHT := 0.12
const HAULERS := [["TEAM MENARD","183366"],["DELPHI","ca2531"],["PENNZOIL","eaba24"],
	["INFINITI","a6afb7"],["HARRAH'S","522987"],["PUREX","193d8a"],["HOLLYWOOD","253464"],
	["MEIJER","d22c33"],["WALKER RACING","1770a1"],["MI-JACK","fdc725"],["EPSON","2347a1"],
	["HEMELGARN","452970"],["A.J. FOYT","be2e2f"]]
const CROWD_BAYS_PER_BATCH := 5
const SHIRT_COLOURS := ["7890a2", "c5bc9f", "a7a8a2", "476c86", "a93730", "e2ac34",
	"987c62", "8c554b", "576b55", "d3c6af", "e8e4d7", "273e61", "40464a"]
const BACKSTRETCH_ACCESS := [967.0, 1223.0, 1508.0]
const ACCESS_HALF_WIDTH := 3.8
const BANK_OFFSETS := [0.0, 6.0, 12.0, 28.0, 48.0, 62.0, 73.0, 90.0, 115.0, 155.0, 195.0]

var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _stand_offset := 12.0
var _stand_lift := 0.0
var _crowd_quad: QuadMesh
var _crowd_random := RandomNumberGenerator.new()
var _plateau := PackedVector2Array()
var _props := GroundsProps.new()
var _rng := RandomNumberGenerator.new()
var _race := false

func build(data: Dictionary) -> void:
	_rng.seed = 20010902
	_race = not Engine.is_editor_hint() and get_tree().root.get_meta("roster_selection", {}).get("session_mode") == "race"
	_props.name = "Weekend"
	add_child(_props)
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
		["Steel","76817e"],["DarkSteel","4d5958"],["Cream","bdb9a8"],
		["Roof","32618a"],["Glass","243843"],["White","d6d4c6"],
		["Blue","275d96"],["Gold","dfa72d"],["Navy","163456"],["Scarlet","bd2530"],
		["Water","3c6065"],["Red","8d4340"],["Rubber","282e30"],
		["Foliage","354e33"],["Leaves","4c6341"],["Bark","615747"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 1.0
		material.metallic_specular = 0.05
		_materials[pair[0]] = material
	_materials["Asphalt"] = SurfaceMaterials.paving(false, false, 1.06)
	var bleachers := ShaderMaterial.new()
	bleachers.shader = preload("res://content/tracks/chicagoland/bleachers.gdshader")
	bleachers.set_shader_parameter("seat_pattern",preload("res://content/tracks/chicagoland/seat_pattern.svg"))
	_materials["Seats"] = bleachers
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/chicagoland/grounds.gdshader")
	grass.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	grass.set_shader_parameter("infield_layout",preload("res://content/tracks/chicagoland/infield_layout.svg"))
	_materials["Grass"] = grass
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/chicagoland/catch_fence.gdshader")
	_materials["Wire"] = wire
	_build_infield(apron,pits,data.get("infield_boundary",[]))
	_build_earth_banks()
	_build_backstretch_gates()
	_build_markers()
	_build_paddock()
	if _race:
		_crowd_random.seed = 20010902
		var crowd_material := preload("res://shared/materials/grandstand_crowd.gd").create()
		crowd_material.set_shader_parameter("distance_softening",.74)
		_crowd_quad = QuadMesh.new()
		_crowd_quad.size = Vector2(0.66, 1.24)
		_crowd_quad.material = crowd_material
	# The original long frontstretch stand has shallow end sections at T1/T4.
	_build_stand("MainFrontstretch",-295.0,295.0,66,14.0)
	_build_stand("TurnOneWing",302.0,395.0,32,14.0)
	_build_stand("TurnFourWing",-395.0,-302.0,32,14.0)
	_build_press_box()
	_build_fence()
	_build_start_finish()
	_build_grandstand_fixtures()
	_build_scoreboard()
	_build_camping()
	_build_grounds_features()
	_build_trees()
	_props.finish()
	_plateau.clear()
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
		if key in ["Wire", "Grass", "Asphalt"]:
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
	return {"base": base, "out": outward, "face": inside}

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
			if bay%2 == 0:
				_beam("Steel",upper,_stand_point(s1,d,h),.12)
		_quad("Navy",_stand_point(s0,0,.12),_stand_point(s0,0,1.21),
			_stand_point(s1,0,1.21),_stand_point(s1,0,.12))
		for landing: int in [23,44]:
			if landing >= rows: continue
			var walkway := _row_depth(landing)-2.74
			var height := 1.2+landing*.42
			_beam("White",_stand_point(s0,walkway,height+.82),_stand_point(s1,walkway,height+.82),.053)
			_beam("DarkSteel",_stand_point(s0,walkway,height),_stand_point(s1,walkway,height),.13)
		_beam("DarkSteel",_stand_point(s0,0,0.7),_stand_point(s0,depth,top-0.6),0.12)
		_beam("Steel",_stand_point(s0,0,2.25),_stand_point(s0,depth,top+1.05),0.035)
	for s in [start,end]:
		_beam("Steel",_stand_point(s,0,2.25),_stand_point(s,depth,top+1.05),0.04)
		_stand_end(s,rows,1.0 if s == end else -1.0)
	_commit()
	if _crowd_quad != null:
		for first_bay in range(0, bays, CROWD_BAYS_PER_BATCH):
			_build_crowd_batch(start, bay_width, first_bay, mini(first_bay + CROWD_BAYS_PER_BATCH, bays),
				rows)

func _stand_end(s: float, rows: int, side: float) -> void:
	# Triangulated end trusses and an outside stair up to the cross aisle.
	var last_foot: Vector3
	var last_head: Vector3
	for i in range(7):
		var d := _row_depth(rows)*i/6.0
		var head := _stand_point(s,d,.8+rows*.42*i/6.0)
		var foot := _bank_point(s,_stand_offset+d)
		_beam("DarkSteel",foot,head,.24)
		if i>0:
			_beam("Steel",last_foot,head,.14)
			_beam("Steel",last_head,foot,.14)
			_beam("DarkSteel",last_head,head,.26)
		last_foot = foot
		last_head = head
	var frame := _frame(s)
	var out: Vector3 = frame.out
	var basis := Basis(Vector3.UP.cross(out),Vector3.UP,out)
	var base := _stand_point(s,0,0)+basis.x*side*1.1
	for i in range(52):
		var step := base+out*(i*.40)+Vector3.UP*((i+1)*10.86/52)
		_box("Concrete",step,Vector3(2,.21,.42),basis)
		if i%4 == 0:
			var post := step+basis.x*side*.94
			_beam("Steel",post,post+Vector3.UP*1.11,.056)
	for x: float in [-.94,.94]:
		var p := base+basis.x*x
		_beam("DarkSteel",p,p+out*20.8+Vector3.UP*10.86,.13)
		_beam("White",p+Vector3.UP*1.25,p+out*20.8+Vector3.UP*12.11,.06)

func _build_crowd_batch(start: float, bay_width: float, first_bay: int, end_bay: int, rows: int) -> void:
	var people: Array[Transform3D] = []
	var gap := 0.62
	var seats := floori((bay_width - 1.4) / gap)
	for bay in range(first_bay, end_bay):
		var occupancy := _crowd_random.randf_range(.62,.95)
		var thinning := _crowd_random.randf_range(.44,.94)*rows
		for seat in range(seats):
			var station := start + (bay + 0.5) * bay_width + (seat - (seats - 1) * 0.5) * gap
			var frame := _frame(station)
			var outward: Vector3 = frame.out
			var basis := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
			var base: Vector3 = frame.base + outward * _stand_offset + Vector3.UP * _stand_lift
			for row in range(rows):
				var occupied := occupancy*(1.0-.65*smoothstep(thinning-8,thinning+10,row))
				# Keep the two seat flags legible without a hard crowd cut-off.
				if rows == 66 and absf(station)<132:
					occupied *= 1.0-.76*smoothstep(27,42,row)
				if _crowd_random.randf() > occupied:
					continue
				var position := base + outward * (_row_depth(row) + 0.46)
				position += Vector3.UP * (1.2 + row * 0.42 + 0.75)
				position += basis.x * _crowd_random.randf_range(-0.09, 0.09)
				var size := _crowd_random.randf_range(0.92, 1.06)
				people.append(Transform3D(basis.scaled(Vector3.ONE * size), position))
	var sprites := MultiMesh.new()
	sprites.transform_format = MultiMesh.TRANSFORM_3D
	sprites.use_colors = true
	sprites.use_custom_data = true
	sprites.mesh = _crowd_quad
	sprites.instance_count = people.size()
	for i in range(people.size()):
		sprites.set_instance_transform(i, people[i])
		sprites.set_instance_color(i, Color(SHIRT_COLOURS[_crowd_random.randi_range(0, SHIRT_COLOURS.size() - 1)]))
		sprites.set_instance_custom_data(i, Color(_crowd_random.randf(), _crowd_random.randf(),
			_crowd_random.randf(), _crowd_random.randf()))
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "RaceCrowd%d" % (first_bay + 1)
	crowd.multimesh = sprites
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_group.add_child(crowd)

func _build_start_finish() -> void:
	_begin_group("StartFinish")
	var flagstand := preload("res://content/tracks/kansas/frontstretch.gd").new()
	flagstand.name = "Flagstand"
	_group.add_child(flagstand)
	flagstand.build(_v(_wall[0][3]), _frame(0.0).out, _bank_point(0.0, 2.0).y)

	# Individual glyphs follow the curved outer wall across the lap seam.
	const TEXT := "CHICAGOLAND SPEEDWAY"
	const FONT_SIZE := 64
	const PIXEL_SIZE := 0.013
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.0
	var cursor := font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * PIXEL_SIZE * 0.5
	for character in TEXT:
		var advance := font.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * PIXEL_SIZE
		var station := cursor - advance * 0.5
		cursor -= advance
		if character == " ":
			continue
		var frame := _frame(station)
		var out: Vector3 = frame.out
		var label := Label3D.new()
		label.text = character
		label.font = font
		label.font_size = FONT_SIZE
		label.pixel_size = PIXEL_SIZE
		label.outline_size = 0
		label.shaded = true
		label.modulate = Color("eee9d9")
		label.position = frame.face + Vector3.UP * 0.66 - out * 0.035
		label.rotation.y = atan2(-out.x, -out.z)
		_group.add_child(label)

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
	for p in boundary:
		var flat := p*0.89
		flat.y = INFIELD_HEIGHT
		plateau.append(flat)
		_plateau.append(Vector2(flat.x,flat.z))
	for i in range(boundary.size()):
		var j := (i+1) % boundary.size()
		_triangle("Grass",boundary[i],boundary[j],plateau[j])
		_triangle("Grass",boundary[i],plateau[j],plateau[i])
	var indices := Geometry2D.triangulate_polygon(_plateau)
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
		var edge := base+Vector3(0,0,side*(depth*.5+.05))
		_box("Navy",edge+Vector3.UP*4.05,Vector3(width,.79,.18))
		_box("Gold",edge+Vector3.UP*3.67,Vector3(width,.09,.22))
		_box("Roof",edge+Vector3(0,3.54,side*.8),Vector3(width,.14,1.9))
		var end := base+Vector3(side*(width*.5+.05),0,0)
		_box("Navy",end+Vector3.UP*2.7,Vector3(.14,1.5,depth))
		_box("Gold",end+Vector3.UP*1.94,Vector3(.18,.1,depth))
		var letter := ("A" if base.x < 0 else "B") if base.z > 0 else ("C" if base.x < 0 else "D")
		_label("GARAGE   "+letter,end+Vector3(side*.1,2.7,0),.023,side*PI*.5)
		for i in range(int(width/6)):
			var x := -width*0.5+3+i*6
			var door := edge+Vector3(x,0,0)
			_box("Glass",door+Vector3.UP*1.65,Vector3(4.5,3.3,.12))
			var drop := 3.25 if i%5 == 2 else .72
			_box("Steel",door+Vector3(0,3.31-drop*.5,side*.09),Vector3(4.43,drop,.09))
			_box("Navy",door+Vector3(-2.87,1.8,side*.11),Vector3(.22,3.6,.24))
			if i%3 == 0:
				_box("Red",door+Vector3(-2.45,.52,side*.58),Vector3(.75,1.04,.8))
				_box("White",door+Vector3(-2.45,1.07,side*.58),Vector3(.78,.08,.84))
				_box("White",base+Vector3(x,5.63,side*2.1),Vector3(2.28,.82,1.62))

# Broad earthwork slopes, not a flat plane with green colouring. The profile
# follows the outside wall but never changes the source road or wall heights.
func _bank_point(s: float, offset: float) -> Vector3:
	var frame := _frame(s)
	var p: Vector3 = frame.base+frame.out*offset
	var base: float = frame.base.y
	var wrapped := fposmod(s,_length)
	var ridge := smoothstep(560.0,840.0,wrapped)*(1.0-smoothstep(1630.0,1890.0,wrapped))
	var crest := base+ridge*8.0
	var heights := [base,base,base+0.1,lerpf(base*0.5,base+3.5,ridge),lerpf(0.1,crest,ridge),lerpf(0.1,crest,ridge),lerpf(0.1,crest,ridge),lerpf(0.0,crest-0.3,ridge),lerpf(-0.1,crest-1.0,ridge),ridge*3.0,-0.18]
	p.y = heights[-1]
	for i in range(BANK_OFFSETS.size()-1):
		if offset <= BANK_OFFSETS[i+1]:
			var t := clampf((offset-BANK_OFFSETS[i])/(BANK_OFFSETS[i+1]-BANK_OFFSETS[i]),0,1)
			p.y = lerpf(heights[i],heights[i+1],t)
			break
	return p

func _build_earth_banks() -> void:
	_begin_group("GrassBanks")
	var segments := ceili(_length/8.0)
	var stations := PackedFloat64Array()
	for i in range(segments + 1):
		stations.append(float(i) / segments * _length)
	for access in BACKSTRETCH_ACCESS:
		stations.append(access - ACCESS_HALF_WIDTH)
		stations.append(access + ACCESS_HALF_WIDTH)
	stations.sort()
	for i in range(stations.size() - 1):
		var a := stations[i]
		var b := stations[i + 1]
		var access_lane := false
		for access in BACKSTRETCH_ACCESS:
			access_lane = access_lane or absf((a + b) * 0.5 - access) < ACCESS_HALF_WIDTH
		for j in range(BANK_OFFSETS.size() - 1):
			var paved := j in [1, 5] or (access_lane and j >= 2 and j <= 4)
			var material := "Asphalt" if paved else "Grass"
			var near_a := _bank_point(a, BANK_OFFSETS[j])
			var near_b := _bank_point(b, BANK_OFFSETS[j])
			var far_a := _bank_point(a, BANK_OFFSETS[j + 1])
			var far_b := _bank_point(b, BANK_OFFSETS[j + 1])
			_triangle(material, near_a, near_b, far_b)
			_triangle(material, near_a, far_b, far_a)
	var profiles: Array = []
	for s in [1000.0,1250.0,1500.0]:
		profiles.append([_bank_point(s,16),_bank_point(s,82),_bank_point(s,195)])
	_group.set_meta("validation_profiles",profiles)
	_commit("Grass")
	if not Engine.is_editor_hint(): _group.get_node("Asphalt").create_trimesh_collision()

func _build_backstretch_gates() -> void:
	_begin_group("BackstretchAccess")
	var signs := ["CAMPGROUND A", "SPEEDWAY SERVICE", "CAMPGROUND B"]
	for i in range(BACKSTRETCH_ACCESS.size()):
		var station: float = BACKSTRETCH_ACCESS[i]
		var frame := _frame(station)
		var outward: Vector3 = frame.out
		var basis := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
		var left := _bank_point(station - ACCESS_HALF_WIDTH, 12.8)
		var right := _bank_point(station + ACCESS_HALF_WIDTH, 12.8)
		for post in [left, right]:
			_box("Concrete", post + Vector3.UP * 0.19, Vector3(0.70, 0.42, 0.70), basis)
			_beam("DarkSteel", post, post + Vector3.UP * 2.2, 0.10)
		for height in [0.45, 1.35]:
			_beam("Steel", left + Vector3.UP * height, right + Vector3.UP * height, 0.05)
		_beam("Steel", left + Vector3.UP * 0.45, right + Vector3.UP * 1.35, 0.041)
		var sign_base := _bank_point(station + 8.0, 31.0)
		for x in [-4.6, 4.6]:
			var foot: Vector3 = sign_base + basis.x * x
			_beam("DarkSteel", foot, foot + Vector3.UP * 3.8, 0.09)
		var sign_center := sign_base + Vector3.UP * 3.65
		_box("Blue", sign_center, Vector3(11.0, 1.75, 0.22), basis)
		_box("Gold", sign_center - outward * 0.12 - Vector3.UP * 0.69, Vector3(10.8, 0.12, 0.03), basis)
		_label(signs[i], sign_center - outward * 0.14, 0.021, atan2(-outward.x, -outward.z))
	_commit()

func _board(at: Vector3, normal: Vector3, width: float, height: float, paint: String, text: String) -> void:
	var basis := Basis(Vector3.UP.cross(normal),Vector3.UP,normal)
	_box("DarkSteel",at,Vector3(width+.18,height+.18,.29),basis)
	_box(paint,at+normal*.155,Vector3(width,height,.08),basis)
	_box("Gold",at+normal*.21-Vector3.UP*height*.435,Vector3(width,height*.074,.04),basis)
	var label := Label3D.new()
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.15
	label.font = font
	label.font_size = 96
	label.text = text
	label.outline_size = 0
	label.pixel_size = minf(height*.0085,width*.87/font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x)
	label.modulate = Color("fff7e2")
	label.transform = Transform3D(basis,at+normal*.25+Vector3.UP*height*.04)
	_group.add_child(label)

func _build_markers() -> void:
	_begin_group("TrackMarkers")
	# Face the approaching cars. The small number panels stand on the verge
	# behind the fence and the larger signs clear the perimeter service lane.
	var corners := [433.,766.,1617.,1950.]
	for i in corners.size():
		var s: float = corners[i]
		var out: Vector3 = _frame(s).out
		var facing := (-out-Vector3.UP.cross(out)*1.15).normalized()
		var foot := _bank_point(s,3.8)
		_beam("DarkSteel",foot,foot+Vector3.UP*6.7,.14)
		_board(foot+Vector3.UP*6.7,facing,3.15,3.55,"Navy",str(i+1))
	for sign in [[526.,"FIRESTONE","Scarlet"],[605.,"INDY RACING LEAGUE","Navy"],
			[852.,"DELPHI","Scarlet"],[1126.,"CHICAGOLAND","Navy"],
			[1560.,"INDY 300","Scarlet"],[1708.,"CHICAGOLAND","Blue"],
			[1802.,"FIRESTONE","Scarlet"],[2012.,"DELPHI","Navy"]]:
		var s: float = sign[0]
		var out: Vector3 = _frame(s).out
		var face := (-out-Vector3.UP.cross(out)*.52).normalized()
		var center := _bank_point(s,24)
		center.y = _frame(s).base.y+9.6
		for side: float in [-1,1]:
			var top := center+Vector3.UP.cross(face)*side*6.2
			var foot := Vector3(top.x,_bank_point(s,24+side*2.85).y-.45,top.z)
			_beam("DarkSteel",foot,top,.23)
		_board(center,face,19.5,4.35,sign[2],sign[1])
	# Keep both signs entirely behind the pit wall, clear of the merge lanes.
	for item in [[-246.,152.,"PIT IN"],[222.,156.,"PIT OUT"]]:
		var foot := Vector3(item[0],.1,item[1])
		_beam("Steel",foot,foot+Vector3.UP*3.1,.12)
		_board(foot+Vector3.UP*3.1,Vector3(-.8,0,.6),5.4,1.58,"Navy",item[2])
	_commit()

func _build_press_box() -> void:
	_begin_group("CentralPressBox")
	# The 2002 photograph shows two broad glazed floors and a smaller blue upper box.
	_box("Cream",Vector3(0,38.4,383),Vector3(180,10.4,22))
	for floor_index in range(2):
		var h := 34.1+floor_index*4.7
		_box("Glass",Vector3(0,h+1.7,371.94),Vector3(178,3.4,0.12))
		for bay in range(22):
			var x := -84+bay*8
			_box("Navy" if bay%3 else "Blue",Vector3(x,h+2.9,371.83),Vector3(7.85,.89,.075))
			_box("Steel",Vector3(x-4,h+1.7,371.77),Vector3(.19,3.54,.22))
			_box("White",Vector3(x,h+.05,371.58),Vector3(7.96,.14,.53))
		_box("Glass",Vector3(0,h+1.7,394.06),Vector3(178,3.4,0.12))
		_box("Steel",Vector3(0,h-0.1,371.7),Vector3(181,0.35,0.4))
		for side in [-1.0,1.0]:
			_box("Glass",Vector3(side*90.06,h+1.7,383),Vector3(0.12,3.4,20))
	_box("White",Vector3(0,44.0,383),Vector3(183,0.8,25))
	_box("Blue",Vector3(0,46.7,385),Vector3(94,4.6,16))
	_box("Glass",Vector3(0,46.5,376.94),Vector3(91,2.8,0.12))
	_box("Blue",Vector3(0,49.3,385),Vector3(97,0.6,18))
	_box("Gold",Vector3(0,48.9,376),Vector3(97,.26,.23))
	for x in range(-44,45,4):
		_box("Steel",Vector3(x,46.6,376.76),Vector3(.15,3,.29))
	for x in [-83,-64,0,64,83]:
		_pole(Vector3(x,49.6 if x == 0 else 44.4,382),8.65,x == 0)
	for x in range(-81,82,18):
		for z in [376.0,390.0]:
			_beam("DarkSteel",Vector3(x,0,z),Vector3(x,33.2,z),0.32)
		_beam("Steel",Vector3(x,2,390),Vector3(x+15,32,390),0.12)
	for x in [-98.0,98.0]:
		_box("Cream",Vector3(x,22,391),Vector3(10,44,12))
		for h in range(5,44,5):
			_box("Glass",Vector3(x,h,397.04),Vector3(5.5,1.8,0.08))
	# White railings and original rooftop equipment make the silhouette readable.
	for x in range(-81,90,18):
		_box("White",Vector3(x,45,390),Vector3(3.5,1.2,3))
		_beam("Steel",Vector3(x,44.4,371),Vector3(x,45.5,371),0.04)
	_beam("Steel",Vector3(-90,45.5,371),Vector3(90,45.5,371),0.04)
	_label("CHICAGOLAND SPEEDWAY",Vector3(0,43.1,371.65),0.041,PI)
	_group.set_meta("period","2001_2003")
	_commit()

func _garage_aprons() -> void:
	var trucks := preload("res://content/tracks/mile_oval/transporters/transporters.gd").new()
	trucks.name = "Transporters"
	trucks.parking_liveries = HAULERS
	var carts := preload("res://content/tracks/homestead/paddock_vehicles.gd").new()
	carts.name = "UtilityCarts"
	var teal: Array[Transform3D] = []
	var gold: Array[Transform3D] = []
	for row in range(2):
		var z := 28.0-row*140
		for side: float in [-1,1]:
			for i in range(14):
				var x := side*(62+i*14)
				var spot := Vector3(x,INFIELD_HEIGHT,z+_rng.randf_range(-.7,.7))
				trucks.placements.append(Transform3D(Basis.IDENTITY,spot))
				if i%4 != 2:
					_props.tent(spot+Vector3(4.5,0,6),0,i+row)
					_box("DarkSteel",spot+Vector3(4.2,.51,2),Vector3(1.65,1.02,.76))
					_box("Red",spot+Vector3(4.2,1.11,2),Vector3(1.7,.18,.79))
					_props.fans(spot+Vector3(4.0,0,9.3),Basis.IDENTITY,2)
				if i%3 == 0:
					teal.append(Transform3D(Basis(Vector3.UP,side*1.35),spot+Vector3(4.7,0,-6)))
			for i in range(5):
				var spot := Vector3(side*(71+i*16),INFIELD_HEIGHT,z+31)
				gold.append(Transform3D(Basis(Vector3.UP,side*1.64),spot))
				_props.fans(spot+Vector3(4.0,0,0),Basis.IDENTITY,3)
			# Short ranks of crew cars beside the garages. Leave the cross aisles clear.
			for rank in range(4):
				for slot in range(20):
					if slot%9 == 0 or _rng.randf() < .17: continue
					var p := Vector3(side*(170+slot*4.25),INFIELD_HEIGHT,z+27+rank*9)
					_props.car(p,rank%2*PI+_rng.randf_range(-.10,.10))
	_group.add_child(trucks)
	for label in trucks.find_children("*","Label3D",false,false):
		label.visibility_range_end = 210.0
	_group.add_child(carts)
	carts.build_utility_carts(teal,gold)

func _build_paddock() -> void:
	_begin_group("Paddock")
	# Four blue-roof garages in two pairs, divided by the landscaped central axis.
	for x in [-104.0,104.0]:
		for z in [-65.0,75.0]:
			_garage(Vector3(x,0.12,z),86,18)
	_garage_aprons()
	# Low media centre and service buildings; the central area stays mostly grass.
	_box("Cream",Vector3(0,3.1,20),Vector3(37,6,23))
	_box("Roof",Vector3(0,6.4,20),Vector3(39,0.6,25))
	for side: float in [-1,1]:
		for x in range(-15,16,5):
			_box("Glass",Vector3(x,3.6,20+side*11.52),Vector3(4.5,2.2,0.08))
		_box("Navy",Vector3(0,5.63,20+side*11.6),Vector3(37,1.0,.22))
		_box("White",Vector3(0,2.4,20+side*12.35),Vector3(37,.12,1.9))
		for i in range(13):
			var spot := Vector3(side*(41+i*12),INFIELD_HEIGHT,123)
			_props.tent(spot,0,i)
			_props.tent(spot+Vector3(side*4.5,0,0),0,i)
			_props.fans(spot+Vector3(0,0,4),Basis.IDENTITY,4 if _race else 2)
			if i%2 == 0: _pole(spot+Vector3(-3.2*side,0,3),8.0,i%4==0)
		for i in range(14):
			var p := Vector3(side*(38+i*12),INFIELD_HEIGHT,133)
			_beam("Steel",p,p+Vector3.UP*1.5,.052)
			if i%5 != 0:
				for h in [.66,1.44]:
					_beam("Steel",p+Vector3.UP*h,p+Vector3(side*12,h,0),.035)
	_box("Cream",Vector3(-285,2.4,-84),Vector3(32,4.6,24))
	_box("Roof",Vector3(-285,4.9,-84),Vector3(34,0.4,26))
	_box("Cream",Vector3(298,2.2,-95),Vector3(27,4.2,19))
	_box("Roof",Vector3(298,4.5,-95),Vector3(28,0.4,20))
	# Victory circle and a simple canopy behind the bowed frontstretch lawn.
	_box("Blue",Vector3(0,4.8,143),Vector3(17,0.55,12))
	for x in [-7.0,7.0]:
		for z in [138.0,148.0]:
			_beam("White",Vector3(x,0.12,z),Vector3(x,4.6,z),0.1)
	_label("CHICAGOLAND   •   MEDIA CENTER",Vector3(0,5.66,31.75),0.016,0)
	_box("Navy",Vector3(0,3.9,148.75),Vector3(16,1.22,.16))
	_label("VICTORY LANE",Vector3(0,3.9,148.86),.022,0)
	for side: float in [-1,1]:
		_pole(Vector3(side*10,INFIELD_HEIGHT,137),10,true)
		for i in range(6):
			_props.fans(Vector3(side*13,INFIELD_HEIGHT,127+i*1.8),Basis.IDENTITY,3 if _race else 1)
	_commit()

func _pole(foot: Vector3, height: float, national := false) -> void:
	var top := foot+Vector3.UP*height
	_beam("Steel",foot,top,.061)
	_box("White",top,Vector3(.19,.18,.19))
	_props.flag(top-Vector3.UP*.1,national)

func _on_plateau(pose: Transform3D) -> bool:
	# Leave room for the longest hitch, the awning and a margin at the slope.
	for x in [-2.0,4.0]:
		for z in [-6.6,6.6]:
			var p := pose*Vector3(x,0,z)
			if not Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),_plateau): return false
	return true

func _infield_site(at: Vector3, yaw: float, index: int) -> void:
	var pose := Transform3D(Basis(Vector3.UP,yaw+_rng.randf_range(-.06,.06)),at)
	if not _on_plateau(pose): return
	_props.camper(pose,_rng.randi_range(0,4))
	if index % 3 == 0:
		_pole(pose*Vector3(-1.85,0,-4),_rng.randf_range(8.5,13.0),index%2 == 0)
	if _race:
		_props.fans(pose*Vector3(2.7,0,-4.25),pose.basis,3)

func _build_camping() -> void:
	_begin_group("Camping")
	# The second row bows inwards with the imported inner wall. No body or
	# awning may extend beyond the level part of the infield.
	for row in range(2):
		for i in range(-32,33):
			var x := i*8.2
			if absf(absf(x)-104)<8 or i%11 == 0: continue
			if row == 0 and ((x > -247 and x < -218) or (x > 201 and x < 231)): continue
			var z := -164.0 if row == 0 else -201.0+.00036*x*x
			if row == 1 and z > -191: continue
			_infield_site(Vector3(x,INFIELD_HEIGHT,z+_rng.randf_range(-.65,.65)),0,i+row)
	for side: float in [-1,1]:
		for i in range(18):
			var z := -85+i*8.0
			var x := side*(345.0-.0032*(z+25)*(z+25))
			_infield_site(Vector3(x,INFIELD_HEIGHT,z),-side*PI*.5,i)
	# Two terraces either side of the service road, with gaps at the gates.
	for i in range(100):
		var s := 846.0+i*7.7
		var gate := false
		for access in BACKSTRETCH_ACCESS:
			if absf(access-s)<10.0: gate = true
		if gate: continue
		var out: Vector3 = _frame(s).out
		var basis := Basis(Vector3.UP.cross(out),Vector3.UP,out)
		var base := _bank_point(s,55)
		# The crest is level across each site but changes height along the oval.
		var tangent := (_bank_point(s+1,55)-_bank_point(s-1,55)).normalized()
		var slope := Basis(tangent,out.cross(tangent),out).orthonormalized()
		if i%7 in [1,2,3,5,6]:
			_props.camper(Transform3D(slope,base),_rng.randi_range(0,4))
		else:
			_props.tent(base,atan2(out.x,out.z),i)
		if i%3 == 1 or i%7 == 0:
			_pole(_bank_point(s-2,48),_rng.randf_range(6.6,11.0),i%7 == 0)
		if _race:
			_props.fans(_bank_point(s,47.5),basis,_rng.randi_range(3,8))
			if i%4 != 0:
				_props.fans(_bank_point(s+1.5,_rng.randf_range(36,44)),basis,_rng.randi_range(2,6))
		if i%5 != 0:
			_props.car(_bank_point(s,77.5),atan2(out.x,out.z)+_rng.randf_range(-.24,.24))
		if i%3 == 0:
			_props.camper(Transform3D(slope,_bank_point(s,86.5)),_rng.randi_range(0,4))
	_commit()

func _build_scoreboard() -> void:
	var tower := preload("res://content/tracks/nashville/scoring_pylon.gd").new()
	tower.name = "ScoringPylon"
	tower.position = Vector3(0,INFIELD_HEIGHT,-125)
	tower.scale = Vector3.ONE*1.14
	add_child(tower)
	tower.build("CHICAGOLAND","SPEEDWAY")
	_props.flag(tower.position+Vector3.UP*46.3,true)

func _build_grandstand_fixtures() -> void:
	_begin_group("GrandstandFixtures")
	# Only the modest stand-top fixtures visible in 2002. Full track lighting dates to 2008.
	for s in range(-280,300,35):
		var frame := _frame(s)
		var base: Vector3 = frame.base+frame.out*78+Vector3.UP*29
		var top := base+Vector3.UP*8
		_beam("Steel",base,top,0.07)
		_box("White",top,Vector3(0.7,0.45,0.6))
	for x in range(-80,90,20):
		_beam("Steel",Vector3(x,44.5,373),Vector3(x,47,373),0.055)
		_box("White",Vector3(x,47,373),Vector3(0.8,0.5,0.6))
	_commit()

func _build_trees() -> void:
	var forest := Node3D.new()
	forest.name = "DistantTrees"
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2001
	var poses: Array[Transform3D] = []
	for i in range(320):
		var angle := rng.randf_range(-PI,PI)
		var spread := rng.randf_range(1.0,1.65)
		var p := Vector3(cos(angle)*1120*spread,-0.15,sin(angle)*900*spread)
		# Keep the immediate horizon open; distant small groves break up farmland.
		if p.z > 300 or rng.randf() < 0.35: continue
		var height := rng.randf_range(8.0,15.0)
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

func _build_grounds_features() -> void:
	_begin_group("OuterGrounds")
	# Grass parking outside the earth banks and access roads. Leave gaps for
	# lanes and the two ponds behind the main grandstand.
	for side: float in [-1,1]:
		for row in range(12):
			for i in range(95):
				if i%19 == 0 or _rng.randf() > (.84 if _race else .12): continue
				var pos := Vector3(side*(710+row*11),-.20,-245+i*4.65)
				_props.car(pos,side*PI*.5,true)
		for row in range(7):
			for i in range(58):
				if i%15 == 0 or _rng.randf() > (.88 if _race else .15): continue
				var pos := Vector3(side*(28+i*4.42),-.20,665+row*11)
				_props.car(pos,PI*(row%2),true)
	# Concourse, radiating access paths and large grass parking areas.
	for s in range(-295,295,10):
		var a := _bank_point(s,88)+Vector3.UP*0.04
		var b := _bank_point(s+10,88)+Vector3.UP*0.04
		var c := _bank_point(s+10,128)+Vector3.UP*0.04
		var d := _bank_point(s,128)+Vector3.UP*0.04
		_triangle("Concrete",a,b,c)
		_triangle("Concrete",a,c,d)
	for side in [-1.0,1.0]:
		_box("Cream",Vector3(side*198,2.3,428),Vector3(31,4.6,13))
		_box("Roof",Vector3(side*198,4.9,428),Vector3(32,0.6,14))
		for i in range(4):
			_box("White",Vector3(side*(170+i*26),2.0,490),Vector3(18,4,14))
	# Shallow retention ponds beyond the south/turn-one and north/turn-four parking.
	for item in [[610.0,620.0,125.0,80.0],[-670.0,560.0,80.0,150.0]]:
		var center := Vector3(item[0],-0.16,item[1])
		for i in range(64):
			var a := TAU*i/64.0
			var b := TAU*(i+1)/64.0
			var r0 := 1.0+sin(a*3.0)*0.09
			var r1 := 1.0+sin(b*3.0)*0.09
			_triangle("Water",center,center+Vector3(cos(a)*float(item[2])*r0,0,sin(a)*float(item[3])*r0),center+Vector3(cos(b)*float(item[2])*r1,0,sin(b)*float(item[3])*r1))
	_commit()
