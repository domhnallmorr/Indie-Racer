@tool
extends Node3D
## Early-2000s-inspired oval-weekend dressing, not a surveyed historical plan.
## Paddock props use the level interior; wall-side RVs use terrain-fitted pads.
const RV = preload("res://content/tracks/mile_oval/camping/rvs.gd")
const TRUCK = preload("res://content/tracks/mile_oval/transporters/transporters.gd")
const MARSHAL := preload("res://content/tracks/phoenix/textures/track_marshal.png")
const PORTABLE_TOILET := preload("res://content/tracks/phoenix/textures/portable_toilet.png")
const WASTE_BIN := preload("res://content/tracks/phoenix/textures/waste_bin.png")
const PAINT := ["ad3b30", "34567b", "c7a447", "4f7057", "ded8c5", "754b3f", "adb5ba"]
var footprints: Array[Dictionary] = []
var plateau := PackedVector2Array()
var perimeter := PackedVector2Array()
var _boundary: Array[Vector3] = []
var _terrain := PackedVector3Array()
var campsite_poses: Array[Transform3D] = []
var floor_height := 0.0
var _ground: Dictionary = {}
var _props: SurfaceTool
var _frame := Transform3D.IDENTITY
var surface_mask: ImageTexture
const MASK_SIZE := Vector2i(2048,1152)
const MASK_ORIGIN := Vector2(-320,-180)
const MASK_EXTENT := Vector2(640,360)
const MASK_ORDER := ["CampHardstanding","GarageAprons","DryGrassIslands","ServiceLanes","InfieldCircuit","FadedPaint"]
static var _cached_mask: ImageTexture

func build(interior: Array[Vector3], height: float, boundary: Array[Vector3], terrain: PackedVector3Array) -> void:
	_boundary = boundary
	_terrain = terrain
	for p in boundary: perimeter.append(Vector2(p.x,p.z))
	floor_height = height
	position.y = height
	for p in interior: plateau.append(Vector2(p.x, p.z))
	_props = _builder()
	for key in MASK_ORDER:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_ground[key] = surface
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/banking.json"))
	_build_camping(banking.samples)
	_build_paddock()
	_build_open_infield()
	_build_trackside_sprites(banking.samples)
	# Paint the existing collision skin instead of stacking near-coplanar meshes.
	# This also keeps the graded perimeter continuous with the flat interior.
	if _cached_mask == null:
		var pixels := PackedByteArray()
		pixels.resize(MASK_SIZE.x*MASK_SIZE.y)
		for layer in range(MASK_ORDER.size()):
			var mesh: ArrayMesh = _ground[MASK_ORDER[layer]].commit()
			var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(0,vertices.size(),3):
				_raster_triangle(pixels,vertices[i],vertices[i+1],vertices[i+2],layer+1)
		_cached_mask = ImageTexture.create_from_image(Image.create_from_data(MASK_SIZE.x,MASK_SIZE.y,false,Image.FORMAT_R8,pixels))
	surface_mask = _cached_mask
	_ground.clear()
	_finish("BuildingsAndCampDetails", _props, true)
	_props = null

func _raster_triangle(pixels: PackedByteArray, a: Vector3, b: Vector3, c: Vector3, layer: int) -> void:
	var points: Array[Vector2] = []
	for p in [a,b,c]:
		points.append((Vector2(p.x,p.z)-MASK_ORIGIN)/MASK_EXTENT*Vector2(MASK_SIZE))
	var first := maxi(0,ceili(minf(points[0].y,minf(points[1].y,points[2].y))-.5))
	var last := mini(MASK_SIZE.y-1,floori(maxf(points[0].y,maxf(points[1].y,points[2].y))-.5))
	for y in range(first,last+1):
		var hits: Array[float] = []
		var sample_y := y+.5
		for edge in range(3):
			var p := points[edge]
			var q := points[(edge+1)%3]
			if sample_y >= minf(p.y,q.y) and sample_y < maxf(p.y,q.y):
				hits.append(lerpf(p.x,q.x,(sample_y-p.y)/(q.y-p.y)))
		if hits.size() != 2: continue
		var left := maxi(0,ceili(minf(hits[0],hits[1])-.5))
		var right := mini(MASK_SIZE.x-1,floori(maxf(hits[0],hits[1])-.5))
		for x in range(left,right+1): pixels[y*MASK_SIZE.x+x] = layer

func _build_camping(samples: Array) -> void:
	var groups: Array = [[], [], [], [], []]
	# Nose of each RV is about 3 m behind the wall; retain an aisle between rows.
	for zone in [[530.0,21,2,8.6],[820.0,23,1,9.0]]:
		var aisle: Array = []
		for slot in range(zone[1]):
			var station: float = zone[0]+slot*zone[3]
			var wall := _camp_wall_frame(samples,station)
			aisle.append(wall.origin+wall.basis.z*19.0)
			for row in range(zone[2]):
				if (slot+row*3)%11 == 7: continue
				var pose := wall
				pose.origin += wall.basis.z*(10.0+row*20.0)
				pose.origin.y = _camp_pad(pose)
				var variant := (slot*3+row)%5
				groups[variant].append(pose)
				campsite_poses.append(pose)
				_footprint("RV",pose,Vector2(7.4,13))
				if slot%4 == 0:
					_frame = pose
					_box(Vector3(-2.8,3.2,3),Vector3(.055,6.4,.055),"b8b9ad")
					_box(Vector3(-2.05,5.9,3),Vector3(1.5,.8,.025),PAINT[(slot+row)%PAINT.size()])
					_person(Vector3(2.5,0,-2.3),PAINT[slot%PAINT.size()])
					_person(Vector3(3.3,0,-1.6),"d4c49f")
		_path("ServiceLanes",aisle,7,.045)
	var factory = RV.new()
	for variant in range(5):
		_batch("Camp"+RV.MODEL_NAMES[variant],factory.make_rv(variant),groups[variant])
	factory.free()
	_frame = Transform3D.IDENTITY

func _build_trackside_sprites(samples: Array) -> void:
	var props := Node3D.new()
	props.name = "TracksideSprites"
	add_child(props)
	# Pair the marshals just behind the interior wall, clear of pit and merge lanes.
	for station in [60.0, 300.0, 455.0, 755.0, 1090.0, 1290.0]:
		var wall := _camp_wall_frame(samples, station)
		_add_ground_sprite(props, "Marshal", MARSHAL, 1.80, wall * Vector3(-0.8, 0, 1.7))
		_add_ground_sprite(props, "Marshal", MARSHAL, 1.74, wall * Vector3(0.8, 0, 2.0), true)
	# Campsite and paddock facilities sit clear of the existing service lanes.
	for i in range(6):
		_add_ground_sprite(props, "PortableToilet", PORTABLE_TOILET, 2.3, Vector3(12 + i * 1.5, 0, -89))
	for i in range(3):
		_add_ground_sprite(props, "PortableToilet", PORTABLE_TOILET, 2.3, Vector3(186 + i * 1.5, 0, 87))
	for p in [Vector3(10.5, 0, -89), Vector3(191, 0, 87), Vector3(147, 0, 108)]:
		_add_ground_sprite(props, "WasteBin", WASTE_BIN, 1.1, p)

func _add_ground_sprite(parent: Node3D, label: String, texture: Texture2D, height: float, foot: Vector3, mirrored := false) -> void:
	var sprite := Sprite3D.new()
	sprite.name = label
	sprite.texture = texture
	sprite.pixel_size = height / texture.get_height()
	foot.y = ground_height(Vector2(foot.x, foot.z)) - floor_height
	sprite.position = foot + Vector3.UP * height * 0.5
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.flip_h = mirrored
	parent.add_child(sprite, true)

func _camp_wall_frame(samples: Array, station: float) -> Transform3D:
	var inner := Vector3.ZERO
	for i in range(samples.size()-1):
		if float(samples[i+1].distance_m) >= station:
			var t := inverse_lerp(float(samples[i].distance_m),float(samples[i+1].distance_m),station)
			var a: Array = samples[i].inner
			var b: Array = samples[i+1].inner
			inner = Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),t)
			break
	var best := INF
	var at := Vector3.ZERO
	var tangent := Vector3.ZERO
	for i in range(_boundary.size()):
		var a := _boundary[i]
		var b := _boundary[(i+1)%_boundary.size()]
		var segment := Vector2(b.x-a.x,b.z-a.z)
		if segment.length_squared()<.0001: continue
		var t := clampf(Vector2(inner.x-a.x,inner.z-a.z).dot(segment)/segment.length_squared(),0,1)
		var p := a.lerp(b,t)
		var distance := Vector2(p.x-inner.x,p.z-inner.z).length_squared()
		if distance < best:
			best = distance
			at = p
			tangent = Vector3(segment.x,0,segment.y).normalized()
	var inward := Vector3(-tangent.z,0,tangent.x)
	if inward.dot(-at) < 0: inward = -inward
	at.y = 0
	return Transform3D(Basis(Vector3.UP.cross(inward),Vector3.UP,inward),at)

func ground_height(p: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(p,plateau): return floor_height
	for i in range(0,_terrain.size(),3):
		var a := Vector2(_terrain[i].x,_terrain[i].z)
		var b := Vector2(_terrain[i+1].x,_terrain[i+1].z)
		var c := Vector2(_terrain[i+2].x,_terrain[i+2].z)
		var area := (b-a).cross(c-a)
		if absf(area)<.000001: continue
		var u := (p-a).cross(c-a)/area
		var v := (b-a).cross(p-a)/area
		if u>=-.00001 and v>=-.00001 and u+v<=1.00001:
			return _terrain[i].y*(1-u-v)+_terrain[i+1].y*u+_terrain[i+2].y*v
	return floor_height

func _camp_pad(pose: Transform3D) -> float:
	var rim: Array[Vector3] = []
	var top := -INF
	for corner in [Vector3(-3.7,0,-6.7),Vector3(3.7,0,-6.7),Vector3(3.7,0,6.7),Vector3(-3.7,0,6.7)]:
		var p: Vector3 = pose*corner
		p.y = ground_height(Vector2(p.x,p.z))-floor_height
		top = maxf(top,p.y)
		rim.append(p)
	top += .035
	_frame = Transform3D.IDENTITY
	var cap: Array[Vector3] = []
	for p in rim: cap.append(Vector3(p.x,top,p.z))
	for i in range(4):
		var j := (i+1)%4
		_prop_triangle(rim[i],rim[j],cap[j],"8c8066")
		_prop_triangle(rim[i],cap[j],cap[i],"8c8066")
	_prop_triangle(cap[0],cap[1],cap[2],"a49677")
	_prop_triangle(cap[0],cap[2],cap[3],"a49677")
	_polygon("CampHardstanding",PackedVector2Array(rim.map(func(p): return Vector2(p.x,p.z))),0)
	return top

func _prop_triangle(a: Vector3,b: Vector3,c: Vector3,color: String) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		_props.set_normal(normal)
		_props.set_color(Color(color).srgb_to_linear())
		_props.add_vertex(p)

func _build_paddock() -> void:
	_rect("GarageAprons", Vector2(-128,32), Vector2(122,126), .02)
	for z in [30.0, 65.0, 99.0, 130.0]:
		_path("ServiceLanes", [Vector3(-151,0,z), Vector3(162,0,z)], 7.5, .045)
	for x in [-141.0, 135.0]:
		_path("ServiceLanes", [Vector3(x,0,26), Vector3(x,0,132)], 8, .05)
	for x in [-69.0, 37.0]:
		_garage(Vector3(x,0,82))
	var poses: Array = []
	for row in range(2):
		for slot in range(14):
			var x := -113.0+slot*17.0
			var z := 47.0 if row == 0 else 114.0
			var pose := Transform3D(Basis(Vector3.UP, PI if row == 0 else 0.0), Vector3(x,.04,z))
			poses.append(pose)
			_footprint("Transporter", pose, Vector2(3,22))
			for side in [-1.0,1.0]:
				_path("FadedPaint", [Vector3(x+side*4.5,0,z-10.5), Vector3(x+side*4.5,0,z+10.5)], .11, .065)
	var factory = TRUCK.new()
	_batch("TeamTransporters", factory._make_truck(), poses, true)
	factory.free()
	# Modest service/media block and shaded hospitality area at the east end.
	_frame = Transform3D(Basis.IDENTITY, Vector3(172,0,77))
	_box(Vector3(0,2.1,0), Vector3(24,4.2,14), "c5baa2")
	_box(Vector3(0,4.25,0), Vector3(25,.28,15), "e0d9c5")
	for x in [-9.0,-5.0,3.0,7.0]:
		_box(Vector3(x,2.5,7.04), Vector3(2.6,1.2,.06), "354c55")
	_box(Vector3(-.5,1.3,7.08), Vector3(1.6,2.6,.1), "68716e")
	_box(Vector3(-7,4.6,-2), Vector3(2.4,.6,2), "8e9490")
	_footprint("Service building", _frame, Vector2(25,15))
	_frame = Transform3D.IDENTITY
	for i in range(4):
		_tent(Vector3(154+i*13,0,108), Vector2(10,9), "e6dfcb")
	for i in range(9):
		_frame = Transform3D(Basis.IDENTITY, Vector3(153+i*6.1,0,94))
		_person(Vector3.ZERO, PAINT[i%PAINT.size()])
		_person(Vector3(1.2,0,.7), PAINT[(i+2)%PAINT.size()])
	_frame = Transform3D.IDENTITY
	# Period road vehicles in a small staff lot, separated from the pit crews.
	var parked: Array = []
	for row in range(2):
		for slot in range(10):
			var pose := Transform3D(Basis(Vector3.UP, PI/2), Vector3(-205+row*15,.03,6+slot*5.8))
			parked.append(pose)
			_footprint("Staff car",pose,Vector2(2.1,5.2))
	var vehicle := _builder()
	var previous := _props
	_props = vehicle
	_box(Vector3(0,.75,0),Vector3(1.9,.65,4.7),"c4c5bc")
	_box(Vector3(0,1.27,.2),Vector3(1.62,.6,2.4),"384d58")
	_box(Vector3(0,1.59,.2),Vector3(1.68,.08,2.45),"b7b8b0")
	for x in [-.93,.93]:
		for z in [-1.5,1.5]:
			_box(Vector3(x,.4,z),Vector3(.22,.65,.65),"242828")
	for x in [-.65,.65]:
		_box(Vector3(x,.8,-2.37),Vector3(.43,.2,.04),"ece0b7")
		_box(Vector3(x,.8,2.37),Vector3(.43,.2,.04),"9c3c32")
	_props = previous
	_batch("StaffParking",vehicle.commit(),parked)

func _build_open_infield() -> void:
	# Visual suggestion of the period road-course paving and grass islands.
	# It is scenery only: no race route, oval wall opening or timing changes.
	_polygon("DryGrassIslands", PackedVector2Array([Vector2(-220,-35),Vector2(-180,-60),
		Vector2(-70,-89),Vector2(-25,-72),Vector2(-50,-30),Vector2(-145,-12),Vector2(-214,-5)]), .025)
	_polygon("DryGrassIslands", PackedVector2Array([Vector2(-115,0),Vector2(-34,-17),
		Vector2(29,-41),Vector2(70,-17),Vector2(116,9),Vector2(85,18),Vector2(-100,17)]), .025)
	var guide := [Vector3(-240,0,82),Vector3(-251,0,23),Vector3(-228,0,-36),
		Vector3(-151,0,-58),Vector3(-74,0,-83),Vector3(-28,0,-77),
		Vector3(-28,0,-64),Vector3(-74,0,-43),Vector3(-148,0,-18),
		Vector3(-157,0,8),Vector3(-106,0,22),Vector3(-39,0,6),
		Vector3(25,0,-23),Vector3(67,0,-10),Vector3(123,0,17),Vector3(220,0,28)]
	var curve := _curve(guide)
	_path("InfieldCircuit",curve,10,.055)
	# Aged off-white edge paint; service traffic shares this paving on oval days.
	for side in [-1.0,1.0]:
		var edge: Array = []
		for i in range(curve.size()):
			var tangent: Vector3 = (curve[mini(i+1,curve.size()-1)]-curve[maxi(0,i-1)]).normalized()
			edge.append(curve[i]+Vector3(-tangent.z,0,tangent.x)*side*4.8)
		_path("FadedPaint",edge,.13,.075)
	# Staff access from the crossover bridge reaches the paddock's west lane.
	_path("ServiceLanes", _curve([Vector3(-220,0,115),Vector3(-188,0,123),Vector3(-141,0,130)]), 6,.055)
	for x in [-127.0,127.0]:
		_frame = Transform3D(Basis.IDENTITY,Vector3(x,0,28))
		_box(Vector3(0,.65,0),Vector3(1.8,1.3,1.1),"50635b")
		_box(Vector3(0,1.34,0),Vector3(1.9,.12,1.2),"353e3b")
	_frame = Transform3D.IDENTITY

func _garage(p: Vector3) -> void:
	_frame = Transform3D(Basis.IDENTITY,p)
	_footprint("Garage",_frame,Vector2(92,19))
	_box(Vector3(0,2.1,0),Vector3(90,4.2,17),"c2b9a4")
	for side in [-1.0,1.0]:
		for bay in range(14):
			var x := -41.6+bay*6.4
			_box(Vector3(x,1.75,side*8.53),Vector3(5.3,3.5,.09),"3d4442")
			_box(Vector3(x-2.8,1.9,side*8.64),Vector3(.18,3.8,.2),"ddd5bd")
			_box(Vector3(x,3.65,side*8.68),Vector3(5.6,.2,.28),"e5ddc7")
			_box(Vector3(x,1.05,side*8.62),Vector3(2.2,.9,.15),PAINT[bay%PAINT.size()])
		_box(Vector3(0,4.15,side*8.9),Vector3(92,.2,.17),"c9c6b6")
		# Shallow pitched metal roof, regular raised seams visible from the stands.
		var roof_basis := Basis(Vector3.RIGHT,side*.11)
		_box_pose(Transform3D(roof_basis,Vector3(0,4.7,side*4.5)),Vector3(92,.13,9.1),"b5afa0")
		for seam in range(61):
			_box_pose(Transform3D(roof_basis,Vector3(-45+seam*1.5,4.79,side*4.5)),Vector3(.055,.06,9.1),"d0c9b5")
	_box(Vector3(0,5.22,0),Vector3(92,.16,.3),"d4cdb9")
	for x in [-32.0,0.0,32.0]:
		_box(Vector3(x,5.5,0),Vector3(1.3,.5,1),"8c8e85")
	_frame = Transform3D.IDENTITY

func _tent(p: Vector3, size: Vector2, color: String) -> void:
	_frame = Transform3D(Basis.IDENTITY,p)
	_footprint("Hospitality tent",_frame,size)
	for x in [-size.x*.5,size.x*.5]:
		for z in [-size.y*.5,size.y*.5]:
			_box(Vector3(x,1.5,z),Vector3(.08,3,.08),"bcbdb2")
	var roof := PrismMesh.new()
	roof.size = Vector3(size.x+1,1.65,size.y+1)
	_primitive(roof,Transform3D(Basis.IDENTITY,Vector3(0,3.8,0)),Color(color))
	_box(Vector3(0,2.95,0),Vector3(size.x+.7,.3,size.y+.7),color)
	for z in [-2.0,2.0]:
		_box(Vector3(0,.85,z),Vector3(6,.12,1.1),"baa57e")
		for x in [-2.3,2.3]:
			_box(Vector3(x,.4,z),Vector3(.12,.8,.7),"6e726b")
	_frame = Transform3D.IDENTITY

func _person(p: Vector3, shirt: String) -> void:
	_box(p+Vector3(0,1.13,0),Vector3(.43,.63,.26),shirt)
	_box(p+Vector3(0,1.6,0),Vector3(.25,.27,.24),"bc9475")
	for x in [-.12,.12]:
		_box(p+Vector3(x,.43,0),Vector3(.16,.85,.2),"4d5660")

func _builder() -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = .88
	s.set_material(material)
	return s

func _box(p: Vector3, size: Vector3, color: String) -> void:
	_box_pose(Transform3D(Basis.IDENTITY,p),size,color)

func _box_pose(pose: Transform3D, size: Vector3, color: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_primitive(mesh,pose,Color(color))

func _primitive(mesh: PrimitiveMesh, pose: Transform3D, color: Color) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var transform := _frame*pose
	for index in arrays[Mesh.ARRAY_INDEX]:
		_props.set_color(color.srgb_to_linear())
		_props.set_normal(transform.basis*arrays[Mesh.ARRAY_NORMAL][index])
		_props.add_vertex(transform*arrays[Mesh.ARRAY_VERTEX][index])

func _footprint(label: String, pose: Transform3D, size: Vector2) -> void:
	var corners := PackedVector2Array()
	for x in [-size.x/2,size.x/2]:
		for z in [-size.y/2,size.y/2]:
			var p := pose*Vector3(x,0,z)
			corners.append(Vector2(p.x,p.z))
	footprints.append({"label":label,"corners":corners})

func _batch(label: String, mesh: ArrayMesh, poses: Array, painted := false) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = painted
	multi.mesh = mesh
	multi.instance_count = poses.size()
	for i in range(poses.size()):
		multi.set_instance_transform(i,poses[i])
		if painted: multi.set_instance_custom_data(i,Color(PAINT[i%PAINT.size()]).srgb_to_linear())
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = multi
	add_child(batch)

func _rect(key: String, a: Vector2, b: Vector2, height: float) -> void:
	_polygon(key,PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]),height)

func _polygon(key: String, points: PackedVector2Array, height: float) -> void:
	var indices := Geometry2D.triangulate_polygon(points)
	for i in range(0,indices.size(),3):
		_triangle(key,points[indices[i]],points[indices[i+1]],points[indices[i+2]],height)

func _triangle(key: String, a: Vector2, b: Vector2, c: Vector2, height: float) -> void:
	# Clockwise in X/Z is front-facing when viewed from above in Godot.
	if (b-a).cross(c-a) < 0:
		var swap := b
		b = c
		c = swap
	for p in [a,b,c]:
		_ground[key].set_normal(Vector3.UP)
		_ground[key].set_uv(p)
		_ground[key].add_vertex(Vector3(p.x,height,p.y))

func _path(key: String, points: Array, width: float, height: float) -> void:
	var left: Array[Vector2] = []
	var right: Array[Vector2] = []
	for i in range(points.size()):
		var tangent: Vector3 = (points[mini(i+1,points.size()-1)]-points[maxi(0,i-1)]).normalized()
		var offset := Vector3(-tangent.z,0,tangent.x)*width*.5
		left.append(Vector2(points[i].x+offset.x,points[i].z+offset.z))
		right.append(Vector2(points[i].x-offset.x,points[i].z-offset.z))
	for i in range(points.size()-1):
		_triangle(key,left[i],left[i+1],right[i+1],height)
		_triangle(key,left[i],right[i+1],right[i],height)

func _curve(points: Array) -> Array:
	var result: Array = []
	for i in range(points.size()-1):
		var a: Vector3 = points[maxi(0,i-1)]
		var b: Vector3 = points[i]
		var c: Vector3 = points[i+1]
		var d: Vector3 = points[mini(points.size()-1,i+2)]
		var steps := maxi(4,ceili(b.distance_to(c)/2))
		for j in range(steps):
			var t := float(j)/steps
			result.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t))
	result.append(points[-1])
	return result

func _finish(label: String, surface: SurfaceTool, shadows: bool) -> void:
	surface.index()
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = surface.commit()
	if not shadows: instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
