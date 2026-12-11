@tool
extends Node3D
## Early-2000s Nashville Superspeedway: silver stands, glazed tower and rural grounds.
## Seating dimensions are authored; native road data are retained; the infield follows the imported pit boundary.
var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _stand_offset := 12.0
var _stand_lift := 0.0
var _straight_stand := false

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
		["Steel","76817e"],["DarkSteel","4d5958"],["Cream","cbc9bd"],
		["Roof","b6bdbe"],["Glass","243843"],["White","d6d4c6"],
		["Blue","3567af"],["Gold","c7b772"],["Asphalt","464b48"],
		["Red","883344"],["Rubber","282e30"],
		["Foliage","354e33"],["Leaves","4c6341"],["Bark","615747"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 1.0
		material.metallic_specular = 0.05
		_materials[pair[0]] = material
	var bleachers := ShaderMaterial.new()
	bleachers.shader = preload("res://content/tracks/nashville/bleachers.gdshader")
	_materials["Seats"] = bleachers
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/nashville/grounds.gdshader")
	grass.set_shader_parameter("infield_layout",preload("res://content/tracks/nashville/infield_layout.svg"))
	_materials["Grass"] = grass
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/nashville/catch_fence.gdshader")
	_materials["Wire"] = wire
	_build_infield(apron,pits,data.get("infield_boundary",[]))
	_build_earth_banks()
	_build_paddock()
	# Original central stand and the lower event wings visible in the developer aerial.
	_straight_stand = true
	_build_stand("MainFrontstretch",-115.0,115.0,60,12.0)
	_straight_stand = false
	_build_stand("TurnOneWing",135.0,345.0,22,16.0)
	_build_stand("TurnFourWing",-345.0,-135.0,22,16.0)
	_build_press_box()
	_build_fence()
	_build_lights()
	_build_scoreboard()
	_build_water_tower()
	_build_camping()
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
	if _straight_stand:
		return Vector3(239.0+depth,3.1964+height+_stand_lift,5.79-s)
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
			var foot := Vector3(upper.x,0.0 if _straight_stand else _bank_point(s0,offset+d).y,upper.z)
			_beam("DarkSteel",foot,upper,0.13)
			_box("Concrete",foot+Vector3.UP*0.25,Vector3(1.0,0.5,1.0))
			_beam("Steel",foot+Vector3.UP*0.5,_stand_point(s1,d,h),0.06)
		_beam("DarkSteel",_stand_point(s0,0,0.7),_stand_point(s0,depth,top-0.6),0.12)
		_beam("Steel",_stand_point(s0,0,2.25),_stand_point(s0,depth,top+1.05),0.035)
	# Seal the end frames with rails instead of leaving unsupported last bays.
	for s in [start,end]:
		_beam("Steel",_stand_point(s,0,2.25),_stand_point(s,depth,top+1.05),0.04)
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
	_box("Cream",base+Vector3.UP*2.2,Vector3(depth,4.4,width))
	for side in [-1.0,1.0]:
		var a := base+Vector3(side*(depth*0.5+0.6),4.55,-width*0.5-0.6)
		var b := base+Vector3(side*(depth*0.5+0.6),4.55,width*0.5+0.6)
		var c := base+Vector3(0,5.5,width*0.5+0.6)
		var d := base+Vector3(0,5.5,-width*0.5-0.6)
		if side > 0: _quad("Roof",a,d,c,b)
		else: _quad("Roof",a,b,c,d)
		_box("DarkSteel",base+Vector3(side*(depth*0.5+0.05),4.2,0),Vector3(0.16,0.5,width))
		for i in range(int(width/6)):
			var z := -width*0.5+3+i*6
			_box("Glass",base+Vector3(side*(depth*0.5+0.025),1.65,z),Vector3(0.06,3.3,4.3))

func _bank_point(s: float, offset: float) -> Vector3:
	var frame := _frame(s)
	var p: Vector3 = frame.base+frame.out*offset
	var base: float = frame.base.y
	var distances := [0.0,6.0,12.0,30.0,55.0,85.0,100.0,112.0,125.0,180.0]
	var heights := [base,base,base-0.1,base-0.5,base-1.8,0.3,0.1,0.1,-0.1,-0.18]
	p.y = heights[-1]
	for i in range(distances.size()-1):
		if offset <= distances[i+1]:
			p.y = lerpf(heights[i],heights[i+1],clampf((offset-distances[i])/(distances[i+1]-distances[i]),0,1))
			break
	return p

func _build_earth_banks() -> void:
	_begin_group("GrassSlopes")
	var offsets := [0.0,6.0,12.0,30.0,55.0,85.0,100.0,112.0,125.0,180.0]
	var segments := ceili(_length/8.0)
	for i in range(segments):
		var a := float(i)/segments*_length
		var b := float(i+1)/segments*_length
		for j in range(offsets.size()-1):
			var material := "Asphalt" if j in [1,6] else "Grass"
			_triangle(material,_bank_point(a,offsets[j]),_bank_point(b,offsets[j]),_bank_point(b,offsets[j+1]))
			_triangle(material,_bank_point(a,offsets[j]),_bank_point(b,offsets[j+1]),_bank_point(a,offsets[j+1]))
	var profiles: Array = []
	for s in [500.0,1100.0,1650.0]:
		profiles.append([_bank_point(s,16.0),_bank_point(s,65.0),_bank_point(s,106.0)])
	_group.set_meta("validation_profiles",profiles)
	_commit("Grass")
	if not Engine.is_editor_hint(): _group.get_node("Asphalt").create_trimesh_collision()

func _build_press_box() -> void:
	_begin_group("ControlTower")
	# Broad lower glazing, a narrower upper storey and white end stair cores.
	_box("Cream",Vector3(300,35.8,5.79),Vector3(20,13.8,132))
	_box("Cream",Vector3(305,45.2,5.79),Vector3(17,5.0,94))
	for floor_index in range(3):
		var y := 29.3+floor_index*4.5
		_quad("Glass",Vector3(289.8,y,-59),Vector3(289.8,y,70.58),Vector3(288.6,y+3.6,70.58),Vector3(288.6,y+3.6,-59))
		_box("White",Vector3(289,y+3.95,5.79),Vector3(1.8,0.65,133))
		for z in range(-58,71,5):
			_beam("Steel",Vector3(289.7,y,z),Vector3(288.5,y+3.6,z),0.045)
	_box("Glass",Vector3(296.45,45.2,5.79),Vector3(0.08,3.6,91))
	_box("White",Vector3(304,48.0,5.79),Vector3(20,0.65,98))
	for z in [-46.0,-20.0,6.0,32.0,58.0]:
		var top := Vector3(305,57,z)
		_beam("Steel",Vector3(305,43,z),top,0.1)
		for row in range(2):
			_beam("DarkSteel",top+Vector3(0,row,-1.6),top+Vector3(0,row,1.6),0.06)
			for col in [-1.1,0.0,1.1]:
				_box("DarkSteel",top+Vector3(0,row,col),Vector3(0.65,0.6,0.8))
				_box("White",top+Vector3(-0.34,row,col),Vector3(0.06,0.45,0.65))
	for z in [-65.0,76.5]:
		_box("Cream",Vector3(311,23,z),Vector3(13,46,10))
		_box("Glass",Vector3(304.45,22,z),Vector3(0.08,38,3.4))
	for z in range(-52,66,13):
		for x in [294.0,307.0]:
			_beam("DarkSteel",Vector3(x,0,z),Vector3(x,29,z),0.28)
	# Access stairs and long rear concourse behind the aluminium seating.
	_box("Concrete",Vector3(303,0.08,5.79),Vector3(32,0.35,270))
	for z in [-109.0,114.0]:
		for flight in range(6):
			var a := Vector3(306,flight*4.8+0.8,z)
			var b := Vector3(306,(flight+1)*4.8+0.8,z+(-8 if flight%2==0 else 8))
			_beam("Concrete",a,b,0.6)
			_beam("Steel",a+Vector3.UP,b+Vector3.UP,0.05)
	_label("NASHVILLE SUPERSPEEDWAY",Vector3(288,42.3,5.79),0.024,-PI/2)
	_commit()

func _hauler(center: Vector3, index: int) -> void:
	var colour: String = ["White","Blue","White","Red"][index%4]
	_box(colour,center+Vector3.UP*2.0,Vector3(15.0,3.8,3.1))
	_box("White",center+Vector3.UP*3.96,Vector3(15.1,0.13,3.15))
	_box(colour,center+Vector3(10,1.6,0),Vector3(4.4,2.8,2.8))
	_box("Glass",center+Vector3(12.24,2.2,0),Vector3(0.06,0.85,2.4))
	for z in [-5.0,5.0,10.0]:
		for side in [-1.0,1.0]:
			_box("Rubber",center+Vector3(z,0.55,side*1.52),Vector3(1.1,1.0,0.25))

func _build_paddock() -> void:
	_begin_group("Paddock")
	_garage(Vector3(83,0.12,-155),168,22)
	_garage(Vector3(83,0.12,155),168,22)
	_garage(Vector3(-65,0.12,-155),155,19)
	for row in range(3):
		for i in range(15):
			_hauler(Vector3(-104+row*54,0.12,77+i*12),i+row)
	for i in range(17):
		_hauler(Vector3(15,0.12,-255+i*12),i)
	# Keep the victory canopy and office behind the NR2003 pit wall.
	_box("Cream",Vector3(47,3.1,5),Vector3(37,6,31))
	_box("Roof",Vector3(47,6.3,5),Vector3(39,0.5,33))
	for z in range(-7,19,6):
		_box("Glass",Vector3(65.55,3.6,z),Vector3(0.08,2.4,4.6))
	_label("NASHVILLE",Vector3(65.62,5.6,5),0.023,PI/2)
	_box("Concrete",Vector3(83,0.2,5),Vector3(42,0.2,40))
	_box("Blue",Vector3(89,5.3,5),Vector3(12,0.65,23))
	for x in [84.0,94.0]:
		for z in [-5.0,15.0]: _beam("Steel",Vector3(x,0.12,z),Vector3(x,5,z),0.12)
	_box("Cream",Vector3(-61,2.3,5),Vector3(30,4.4,28))
	_box("Roof",Vector3(-61,4.7,5),Vector3(32,0.45,30))
	# Small fuel shelter, utility huts and pit-service equipment.
	_box("White",Vector3(96,4.7,275),Vector3(17,0.5,16))
	for x in [89.0,103.0]:
		for z in [269.0,281.0]: _beam("Steel",Vector3(x,0.12,z),Vector3(x,4.5,z),0.1)
	for z in [270.0,275.0,280.0]: _box("Red",Vector3(96,1.4,z),Vector3(1.1,2.5,1.0))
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
	_begin_group("Camping")
	for i in range(26):
		var s := 865.0+i*18.5
		var frame := _frame(s)
		var out: Vector3 = frame.out
		_camper(_bank_point(s,65.0),Basis(Vector3(out.z,0,-out.x),Vector3.UP,out),i)
	for i in range(19):
		_camper(Vector3(-170,0.12,-245+i*27),Basis.IDENTITY,i)
	_commit()

func _build_scoreboard() -> void:
	_begin_group("ScoringPylon")
	var base := Vector3(140,0.12,-32)
	_box("DarkSteel",base+Vector3.UP*20,Vector3(3.4,40,3.4))
	_box("Gold",base+Vector3.UP*39,Vector3(4.6,5,5.8))
	for side in [-1.0,1.0]:
		var yaw := PI/2 if side > 0 else -PI/2
		_label("LAP\n001\n\n01  01\n02  04\n03  08\n04  12",base+Vector3(side*1.73,25,0),0.020,yaw)
	_commit()

func _build_water_tower() -> void:
	_begin_group("WaterTower")
	# Concrete pedestal and white cylindrical tank visible in the original aerial.
	var base := Vector3(-405,-0.15,-555)
	for spec in [["Concrete",7.2,8.4,39.0,19.5],["White",16.5,8.0,7.0,42.5],["White",16.5,16.5,14.0,53.0],["White",0.7,16.5,2.0,61.0]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = spec[1]
		mesh.bottom_radius = spec[2]
		mesh.height = spec[3]
		mesh.radial_segments = 40
		mesh.material = _materials[spec[0]]
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.position = base+Vector3.UP*spec[4]
		_group.add_child(instance)
	_box("Asphalt",base+Vector3.UP*0.08,Vector3(53,0.1,48))
	for y in range(0,61,3):
		_beam("Steel",base+Vector3(7.7,y,-0.7),base+Vector3(7.7,y,0.7),0.045)
	for z in [-0.7,0.7]: _beam("Steel",base+Vector3(7.7,0,z),base+Vector3(7.7,60,z),0.055)
	_commit()

func _build_lights() -> void:
	_begin_group("TrackLighting")
	for i in range(30):
		var s := float(i)/30.0*_length
		var frame := _frame(s)
		var base := _bank_point(s,7.0)
		var top := base+Vector3.UP*30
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
	forest.name = "DistantTrees"
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2001
	var poses: Array[Transform3D] = []
	for i in range(1800):
		var angle := rng.randf_range(-PI,PI)
		var spread := rng.randf_range(1.0,1.65)
		var p := Vector3(cos(angle)*660*spread,-0.15,sin(angle)*850*spread)
		# The front of the facility is open grass parking, not woodland.
		if p.x > 600 and absf(p.z) < 420: continue
		var height := rng.randf_range(12.0,22.0)
		poses.append(Transform3D(Basis.IDENTITY.scaled(Vector3(height*0.75,height,height*0.75)),p))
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
