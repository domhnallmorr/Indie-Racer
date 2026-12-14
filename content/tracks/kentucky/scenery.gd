@tool
extends Node3D
## Early-2000s Kentucky: original striped stands, central tower and wooded hills.
## Seating dimensions are authored; native road and pit data remain untouched.
var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _stand_offset := 12.0
var _stand_lift := 0.0
var _seat_key := "Seats"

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
		["Steel","76817e"],["DarkSteel","4d5958"],["Cream","c5c6b9"],
		["Roof","3264a3"],["Glass","243843"],["White","d6d4c6"],
		["Blue","3567af"],["Gold","cdb44c"],["Asphalt","464b48"],
		["Red","8d4340"],["Rubber","282e30"],
		["Foliage","354e33"],["Leaves","4c6341"],["Bark","615747"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 1.0
		material.metallic_specular = 0.05
		_materials[pair[0]] = material
	var bleachers := ShaderMaterial.new()
	bleachers.shader = preload("res://content/tracks/kentucky/bleachers.gdshader")
	var upper: ShaderMaterial = bleachers.duplicate()
	upper.set_shader_parameter("upper_tower",true)
	_materials["UpperSeats"] = upper
	_materials["Seats"] = bleachers
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/kentucky/grounds.gdshader")
	grass.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	grass.set_shader_parameter("infield_layout",preload("res://content/tracks/kentucky/infield_layout.svg"))
	_materials["Grass"] = grass
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/kentucky/catch_fence.gdshader")
	_materials["Wire"] = wire
	_build_infield(apron,pits,data.get("infield_boundary",[]))
	_build_earth_banks()
	_build_paddock()
	# Lower bowl and original central upper stand; the 2011 side towers are absent.
	_build_stand("MainFrontstretch",-280.0,280.0,32,10.0)
	_build_stand("TurnOneWing",286.0,500.0,32,10.0)
	_build_stand("TurnFourWing",-500.0,-286.0,32,10.0)
	_build_stand("TurnOneEnd",506.0,575.0,26,10.0)
	_build_stand("TurnFourEnd",-575.0,-506.0,26,10.0)
	_seat_key = "UpperSeats"
	_build_stand("OriginalCentralTower",-61.0,61.0,33,66.0,20.0)
	_seat_key = "Seats"
	_build_press_box()
	_build_fence()
	_build_lights()
	_build_scoreboard()
	_build_camping()
	_build_hills()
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
			_quad(_seat_key,_stand_point(s0,d0,h),_stand_point(s0,d1,h+0.42),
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

func _garage(a: Vector3, b: Vector3, depth := 16.0) -> void:
	var across := (b-a).normalized()
	var out := across.cross(Vector3.UP)
	var basis := Basis(across,Vector3.UP,out)
	var base := (a+b)*0.5
	var width := a.distance_to(b)
	_box("Cream",base+Vector3.UP*2.25,Vector3(width,4.5,depth),basis)
	for side in [-1.0,1.0]:
		var p: Vector3 = a-across*0.6+out*side*(depth*0.5+0.6)+Vector3.UP*4.65
		var q: Vector3 = b+across*0.6+out*side*(depth*0.5+0.6)+Vector3.UP*4.65
		var r := b+across*0.6+Vector3.UP*5.6
		var s := a-across*0.6+Vector3.UP*5.6
		if side < 0: _quad("Roof",p,s,r,q)
		else: _quad("Roof",p,q,r,s)
		for i in range(int(width/6)):
			var door: Vector3 = a+across*(3+i*6)+out*side*(depth*0.5+0.025)+Vector3.UP*1.7
			_box("Glass",door,Vector3(4.4,3.4,0.06),basis)
		_box("White",base+out*side*(depth*0.5+0.06)+Vector3.UP*4.3,Vector3(width,0.55,0.16),basis)

func _bank_point(s: float, offset: float) -> Vector3:
	var frame := _frame(s)
	var p: Vector3 = frame.base+frame.out*offset
	var base: float = frame.base.y
	var front := 1.0-smoothstep(460.0,780.0,absf(wrapf(s,-_length*0.5,_length*0.5)))
	var angle := fposmod(s,_length)/_length*TAU
	var hill := 6.0+12.0*maxf(0.0,0.3+sin(angle*2.0)*0.55+sin(angle*5.0)*0.25)
	var distances := [0.0,6.0,13.0,35.0,60.0,78.0,90.0,108.0,120.0,155.0,200.0,260.0,330.0,410.0,480.0]
	var heights := [base,base,base-0.1,base+1.0,base+3.0+front*3.0,base+3.5+front*5.0,
		base+3.5+front*5.0,base+3.3+front*5.0,base+3.3+front*5.0,base+front*5.0,
		hill,hill*0.9,hill*0.55,1.5,-0.18]
	p.y = heights[-1]
	for i in range(distances.size()-1):
		if offset <= distances[i+1]:
			p.y = lerpf(heights[i],heights[i+1],clampf((offset-distances[i])/(distances[i+1]-distances[i]),0,1))
			break
	return p

func _build_earth_banks() -> void:
	_begin_group("GrassTerraces")
	var offsets := [0.0,6.0,13.0,35.0,60.0,78.0,90.0,108.0,120.0,155.0,200.0,260.0,330.0,410.0,480.0]
	var segments := ceili(_length/9.0)
	for i in range(segments):
		var a := float(i)/segments*_length
		var b := float(i+1)/segments*_length
		for j in range(offsets.size()-1):
			var material := "Asphalt" if j in [1,7] else "Grass"
			_triangle(material,_bank_point(a,offsets[j]),_bank_point(b,offsets[j]),_bank_point(b,offsets[j+1]))
			_triangle(material,_bank_point(a,offsets[j]),_bank_point(b,offsets[j+1]),_bank_point(a,offsets[j+1]))
	var profiles: Array = []
	for s in [850.0,1250.0,1800.0]:
		profiles.append([_bank_point(s,17.0),_bank_point(s,83.0),_bank_point(s,114.0),_bank_point(s,300.0)])
	_group.set_meta("validation_profiles",profiles)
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
	_begin_group("FrontstretchSuites")
	# One long, low suite strip behind the original 32-row frontstretch.
	for i in range(38):
		var s := -266.0+(i+0.5)*14.0
		_arc_box("Cream",s-7.0,s+7.0,43.5,60.5,14.8,19.8)
		_arc_box("Glass",s-6.7,s+6.7,43.36,43.52,15.8,18.8)
		_arc_box("White",s-7.0,s+7.0,42.8,61.3,19.8,20.4)
		# Pitch each blue roof along the same curved footprint as the suites.
		var f0 := _frame(s-7.0)
		var f1 := _frame(s+7.0)
		for edge in [42.5,61.5]:
			var a: Vector3 = f0.base+f0.out*edge+Vector3.UP*20.4
			var b: Vector3 = f1.base+f1.out*edge+Vector3.UP*20.4
			var c: Vector3 = f1.base+f1.out*52.0+Vector3.UP*22.0
			var d: Vector3 = f0.base+f0.out*52.0+Vector3.UP*22.0
			if edge < 52: _quad("Roof",a,d,c,b)
			else: _quad("Roof",a,b,c,d)
		var frame := _frame(s)
		for depth in [46.0,58.0]:
			var top: Vector3 = frame.base+frame.out*depth+Vector3.UP*14.8
			_beam("DarkSteel",_bank_point(s,depth),top,0.20)
	_commit()
	_begin_group("CentralPressBox")
	for i in range(9):
		var s := -63.0+(i+0.5)*14.0
		_arc_box("Cream",s-7,s+7,99,111,35.0,41.0)
		_arc_box("Glass",s-6.7,s+6.7,98.85,99.02,36.2,39.8)
		_arc_box("Blue",s-7,s+7,98.1,111.9,40.9,42.0)
		var frame := _frame(s)
		var out: Vector3 = frame.out
		for depth in [100.0,110.0]:
			_beam("DarkSteel",_bank_point(s,depth),frame.base+out*depth+Vector3.UP*35,0.27)
		var mast: Vector3 = frame.base+out*105+Vector3.UP*42
		_beam("Steel",mast,mast+Vector3.UP*7,0.075)
		var basis := Basis(Vector3(out.z,0,-out.x),Vector3.UP,out)
		_box("White",mast+Vector3.UP*7,Vector3(2.4,0.65,0.65),basis)
	var center := _frame(0)
	_label("KENTUCKY SPEEDWAY",center.base+center.out*98.0+Vector3.UP*41.5,0.032,PI)
	# White stair cores at the ends of the original upper seating block.
	for s in [-67.0,67.0]:
		var frame := _frame(s)
		var out: Vector3 = frame.out
		var foot := _bank_point(s,106.0)
		var top: float = frame.base.y+42.0
		_box("Cream",Vector3(foot.x,(foot.y+top)*0.5,foot.z),Vector3(7,top-foot.y,12),Basis(Vector3(out.z,0,-out.x),Vector3.UP,out))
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
	# Two angular garage compounds, following the early aerial's paired outlines.
	for side in [-1.0,1.0]:
		var a := Vector3(side*310,0.12,-27)
		var b := Vector3(side*266,0.12,-96)
		var c := Vector3(side*83,0.12,-139)
		var d := Vector3(side*38,0.12,-77)
		_garage(a,b,17)
		_garage(b,c,17)
		_garage(c,d,17)
		for row in range(3):
			for i in range(12):
				_hauler(Vector3(side*(67+i*16),0.12,-57+row*47),i+row)
	# Media/control buildings are low; the later pit-road hospitality tower is absent.
	_box("Cream",Vector3(0,3.0,67),Vector3(47,5.8,26))
	_box("Roof",Vector3(0,6.1,67),Vector3(49,0.5,28))
	for x in range(-20,24,6): _box("Glass",Vector3(x,3.6,80.04),Vector3(4.2,2.2,0.08))
	_label("KENTUCKY SPEEDWAY",Vector3(0,5.6,80.1),0.022,0)
	_box("Cream",Vector3(0,2.2,-73),Vector3(24,4.2,28))
	_box("Roof",Vector3(0,4.6,-73),Vector3(26,0.5,30))
	_box("Blue",Vector3(0,4.7,110),Vector3(22,0.6,13))
	for x in [-9.0,9.0]:
		for z in [105.0,115.0]: _beam("White",Vector3(x,0.12,z),Vector3(x,4.5,z),0.12)
	_box("White",Vector3(-323,4.5,70),Vector3(15,0.5,14))
	for x in [-329.0,-317.0]:
		for z in [65.0,75.0]: _beam("Steel",Vector3(x,0.12,z),Vector3(x,4.3,z),0.1)
	for z in [66.0,70.0,74.0]: _box("Gold",Vector3(-323,1.25,z),Vector3(1.0,2.2,0.8))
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
	for i in range(36):
		var s := 970.0+i*16.0
		var frame := _frame(s)
		var out: Vector3 = frame.out
		_camper(_bank_point(s,83.0),Basis(Vector3(out.z,0,-out.x),Vector3.UP,out),i)
	for i in range(29):
		_camper(Vector3(-300+i*21,0.12,-207),Basis.IDENTITY,i)
	for side in [-1.0,1.0]:
		for i in range(8): _camper(Vector3(side*375,0.12,-135+i*28),Basis(Vector3.UP,PI/2),i)
	_commit()

func _build_scoreboard() -> void:
	_begin_group("ScoringPylons")
	for x in [-288.0,288.0]:
		var base := Vector3(x,0.12,111)
		_box("DarkSteel",base+Vector3.UP*21,Vector3(3.1,42,3.1))
		_box("Blue",base+Vector3.UP*40,Vector3(6,5,4.8))
		for side in [-1.0,1.0]:
			var yaw := 0.0 if side > 0 else PI
			_label("LAP\n001\n\n01  01\n02  04\n03  08\n04  12",base+Vector3(0,26,side*1.59),0.019,yaw)
			_label("KENTUCKY",base+Vector3(0,40,side*2.44),0.013,yaw)
	for s in range(1000,1510,85):
		var frame := _frame(s)
		var out: Vector3 = frame.out
		var center := _bank_point(s,26.0)+Vector3.UP*2
		_box("Blue",center,Vector3(30,3.4,0.35),Basis(Vector3(out.z,0,-out.x),Vector3.UP,out))
		_label("KENTUCKY SPEEDWAY",center-out*0.22,0.018,atan2(-out.x,-out.z))
	_commit()

func _build_lights() -> void:
	_begin_group("TrackLighting")
	for i in range(36):
		var s := float(i)/36.0*_length
		var frame := _frame(s)
		var base := _bank_point(s,45.0 if absf(wrapf(s,-_length*0.5,_length*0.5)) < 580 else 9.0)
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

func _hill_point(angle: float, t: float) -> Vector3:
	var p := Vector3(cos(angle)*(1040.0+1100.0*t),0,sin(angle)*(860.0+900.0*t))
	var crest := 24.0+48.0*(0.5+0.5*sin(angle*3.0+0.4*sin(angle*7.0)))
	p.y = -0.18+sin(t*PI)*crest
	return p

func _build_hills() -> void:
	_begin_group("WoodedHills")
	for ring in range(12):
		var t0 := float(ring)/12.0
		var t1 := float(ring+1)/12.0
		for segment in range(240):
			var a := float(segment)/240.0*TAU
			var b := float(segment+1)/240.0*TAU
			_triangle("Grass",_hill_point(a,t0),_hill_point(b,t0),_hill_point(b,t1))
			_triangle("Grass",_hill_point(a,t0),_hill_point(b,t1),_hill_point(a,t1))
	_group.set_meta("crest_height_m",_hill_point(0.5,0.5).y)
	_commit()

func _build_trees() -> void:
	var forest := Node3D.new()
	forest.name = "DistantTrees"
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2001
	var poses: Array[Transform3D] = []
	for i in range(2900):
		var angle := rng.randf_range(-PI,PI)
		var spread := rng.randf_range(0.02,0.74)
		var p := _hill_point(angle,spread)
		# The front of the facility is open grass parking, not woodland.
		if p.z > 860 and absf(p.x) < 230 and spread < 0.32: continue
		var height := rng.randf_range(14.0,25.0)
		poses.append(Transform3D(Basis.IDENTITY.scaled(Vector3(height*0.78,height,height*0.78)),p))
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
