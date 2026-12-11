@tool
extends Node3D
## Period-inspired paddock scenery. Fixed placements keep access lanes open.
const TRUCK = preload("res://content/tracks/mile_oval/transporters/transporters.gd")
const INFIELD = preload("res://content/tracks/texas/infield.gd")
const UTILITY_CARTS = preload("res://content/tracks/homestead/paddock_vehicles.gd")
const PAINT := ["b74438","304d75","dfbc50","42725a","d3d3c7","654e79"]
# Each entry is (side, bay index) for one garage block.
const OPEN_BAYS := [
	[Vector2i(1, 3), Vector2i(1, 8)],
	[Vector2i(1, 5), Vector2i(-1, 7)],
	[Vector2i(1, 2), Vector2i(1, 9)],
]
var _surface: SurfaceTool

func _ready() -> void:
	_surface = _builder()
	var teal_carts: Array[Transform3D] = []
	var gold_carts: Array[Transform3D] = []
	for yard in INFIELD.GARAGE_YARD_CENTERS.size():
		var garage := Vector3(INFIELD.GARAGE_YARD_CENTERS[yard] - 32, INFIELD.GARAGE_APRON_Y, 99)
		_garage(garage, OPEN_BAYS[yard])
		var parking := garage + Vector3(17.2, 0, [-12.0, 7.0, 24.0][yard])
		var carts := gold_carts if yard == 1 else teal_carts
		carts.append(Transform3D(Basis(Vector3.UP, deg_to_rad([79.0, -104.0, 86.0][yard])), parking))
	var buildings := MeshInstance3D.new()
	buildings.name = "GarageBlocks"
	buildings.mesh = _surface.commit()
	add_child(buildings)
	var utility_carts := UTILITY_CARTS.new()
	utility_carts.name = "UtilityCarts"
	buildings.add_child(utility_carts)
	utility_carts.build_utility_carts(teal_carts, gold_carts)
	var factory = TRUCK.new()
	var truck_mesh: ArrayMesh = factory._make_truck()
	factory.free()
	var trucks: Array[Transform3D] = []
	for x in INFIELD.GARAGE_YARD_CENTERS:
		for dx in INFIELD.TRANSPORTER_COLUMNS:
			for z in INFIELD.TRANSPORTER_ROWS:
				trucks.append(Transform3D(Basis.IDENTITY,Vector3(x+dx,INFIELD.YARD_ASPHALT_Y,z)))
	_batch("TeamTransporters",truck_mesh,trucks,true)
	for variant in range(3):
		_surface = _builder()
		_motorhome(variant)
		var camper_mesh := _surface.commit()
		var campers: Array[Transform3D] = []
		for area in range(INFIELD.CAMP_PITCHES.size()):
			var pitches: Array = INFIELD.CAMP_PITCHES[area]
			for slot in range(posmod(variant-area,3),pitches.size(),3):
				var pitch: Vector3 = pitches[slot]
				var position := Vector3(pitch.x,INFIELD.CAMP_PITCH_Y,pitch.y)
				var heading := Basis(Vector3.UP,deg_to_rad(pitch.z))
				campers.append(Transform3D(heading,position))
		_batch("Motorhomes%d" % variant,camper_mesh,campers,false)
	_surface = null

func _builder() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = .85
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(material)
	return surface

func _batch(label: String,mesh: ArrayMesh,poses: Array[Transform3D],painted: bool) -> void:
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

func _box(center: Vector3,size: Vector3,color: String) -> void:
	var box := BoxMesh.new()
	box.size = size
	_primitive(box,Transform3D(Basis.IDENTITY,center),Color(color))

func _primitive(mesh: PrimitiveMesh,pose: Transform3D,color: Color) -> void:
	var arrays := mesh.surface_get_arrays(0)
	for i in arrays[Mesh.ARRAY_INDEX]:
		_surface.set_color(color.srgb_to_linear())
		_surface.set_normal(pose.basis*arrays[Mesh.ARRAY_NORMAL][i])
		_surface.add_vertex(pose*arrays[Mesh.ARRAY_VERTEX][i])

func _triangle(a: Vector3,b: Vector3,c: Vector3,color: String) -> void:
	for p in [a,b,c]:
		_surface.set_color(Color(color).srgb_to_linear())
		_surface.set_normal((b-a).cross(c-a).normalized())
		_surface.add_vertex(p)

func _garage(p: Vector3, open_bays: Array = []) -> void:
	var has_open_bays := not open_bays.is_empty()
	if has_open_bays:
		# A ceiling, ends and a divider leave space behind both rows of doors.
		_box(p + Vector3(0, 4.38, 0), Vector3(22, .84, 78), "c9bfaa")
		_box(p + Vector3(0, 1.99, 0), Vector3(.28, 4.02, 78), "514f48")
		_box(p + Vector3(0, .005, 0), Vector3(22, .05, 78), "69645a")
		for end in [-1.0, 1.0]:
			_box(p + Vector3(0, 2.0, end * 38.88), Vector3(22, 4.0, .24), "c9bfaa")
	else:
		# Atlanta uses the same builder for its closed garage blocks.
		_box(p + Vector3(0, 2.4, 0), Vector3(22, 4.8, 78), "c9bfaa")
	for side in [-1.0,1.0]:
		for bay in range(12):
			var z := -35.75+bay*6.5
			if has_open_bays:
				if bay > 0:
					_box(p + Vector3(side * 5.5, 2.0, z - 3.25), Vector3(11, 4, .18), "645e51")
				for edge in [-1.0, 1.0]:
					_box(p + Vector3(side * 10.83, 2.0, z + edge * 2.95), Vector3(.34, 4, .60), "c9bfaa")
					_box(p + Vector3(side * 11.09, 1.9, z + edge * 2.68), Vector3(.14, 3.8, .13), "eee4ca")
			else:
				_box(p + Vector3(side * 11.09, 1.9, z - 2.7), Vector3(.14, 3.8, .12), "eee4ca")
			_box(p+Vector3(side*11.09,3.8,z),Vector3(.12,.18,5.7),"eee4ca")
			var doorway := p + Vector3(side * 11.03, 0, z)
			if Vector2i(int(side), bay) in open_bays:
				_open_bay(doorway, side, bay)
			else:
				_box(doorway + Vector3(0, 1.9, 0), Vector3(.08, 3.8, 5.35 if has_open_bays else 5.3), "373d3d")
		_box(p+Vector3(side*11.35,4.65,0),Vector3(.16,.2,80),"e0d4b9")
	var a := p+Vector3(-11.6,4.8,-40)
	var b := p+Vector3(11.6,4.8,-40)
	var peak := p+Vector3(0,7,-40)
	var rear := Vector3(0,0,80)
	_triangle(a,peak,b,"c9bfaa")
	_triangle(a+rear,b+rear,peak+rear,"c9bfaa")
	_triangle(a,a+rear,peak,"a18a68")
	_triangle(peak,a+rear,peak+rear,"a18a68")
	_triangle(peak,peak+rear,b,"b09a78")
	_triangle(b,peak+rear,b+rear,"b09a78")
	for end in [-1.0,1.0]:
		for panel in range(3):
			_box(p+Vector3(-7.2+panel*7.2,3.25,end*39.08),Vector3(7.1,1.65,.1),["344c70","e2dfd1","a74b41"][panel])
		_box(p+Vector3(0,1.2,end*39.1),Vector3(2.2,2.4,.13),"555b57")

func _open_bay(door: Vector3, side: float, bay: int) -> void:
	var shutter_height := .54 if bay % 2 == 0 else .78
	_box(door + Vector3(0, 3.76 - shutter_height * .5, 0), Vector3(.11, shutter_height, 5.35), "92938a")
	for slat in range(1, ceili(shutter_height / .16)):
		_box(door + Vector3(side * .06, 3.76 - slat * .16, 0), Vector3(.018, .035, 5.3), "62645f")
	_box(door + Vector3(-side * 2.3, .46, -1.62), Vector3(1.7, .92, .68), "9c4438")
	_box(door + Vector3(-side * 2.3, .96, -1.62), Vector3(1.8, .10, .78), "333a3b")
	for drawer in range(3):
		_box(door + Vector3(-side * 1.44, .31 + drawer * .19, -1.62), Vector3(.035, .05, .49), "abaea4")
	_box(door + Vector3(-side * 2.0, 2.9, 0), Vector3(.27, .10, 3.1), "d9d4b8")
	var cart_z := 1.9 if bay % 2 == 0 else -1.9
	_equipment_cart(door + Vector3(side * 2.4, 0, cart_z), bay % 2 == 0)

func _equipment_cart(p: Vector3, tyre_load: bool) -> void:
	var tray := "aeb0a4" if tyre_load else "b58540"
	_box(p + Vector3(0, .25, 0), Vector3(1.54, .12, .91), tray)
	_box(p + Vector3(-.72, .62, 0), Vector3(.06, .78, .09), "555b59")
	_box(p + Vector3(-.72, 1.02, 0), Vector3(.07, .065, .76), "555b59")
	var caster := CylinderMesh.new()
	caster.top_radius = .12
	caster.bottom_radius = .12
	caster.height = .08
	caster.radial_segments = 10
	var axle := Basis(Vector3.RIGHT, PI * .5)
	for x in [-.58, .58]:
		for z in [-.40, .40]:
			_primitive(caster, Transform3D(axle, p + Vector3(x, .12, z)), Color("222629"))
	if tyre_load:
		var tyre := TorusMesh.new()
		tyre.inner_radius = .16
		tyre.outer_radius = .33
		tyre.rings = 12
		tyre.ring_segments = 8
		for x in [-.39, .39]:
			for level in range(3):
				var profile := Basis.from_scale(Vector3(1, 1.45, 1))
				_primitive(tyre, Transform3D(profile, p + Vector3(x, .45 + level * .24, 0)), Color("292b2e"))
	else:
		_box(p + Vector3(.28, .58, 0), Vector3(.82, .54, .65), "475c6a")
		_box(p + Vector3(-.37, .49, 0), Vector3(.40, .36, .51), "bbb6a2")

func _motorhome(variant: int) -> void:
	var length := 8.5+variant*.9
	_box(Vector3(0,1.9,0),Vector3(2.65,2.7,length),"e0ded1")
	_box(Vector3(0,.64,0),Vector3(2.4,.3,length),"454944")
	_box(Vector3(0,3.3,0),Vector3(2.7,.14,length+.08),"ece8dc")
	_box(Vector3(0,2.35,-length*.5-.025),Vector3(2.35,1.05,.06),"263d49")
	_box(Vector3(0,1,-length*.5-.06),Vector3(2.55,.2,.14),"b9b9ae")
	for side in [-1.0,1.0]:
		_box(Vector3(side*1.335,1.35,0),Vector3(.04,.36,length),PAINT[variant+1])
		for z in [-2.6,0.0,2.6]:
			_box(Vector3(side*1.34,2.4,z),Vector3(.05,.78,1.5),"30444a")
		for z in [-length*.31,length*.3]:
			var tyre := CylinderMesh.new()
			tyre.top_radius = .48
			tyre.bottom_radius = .48
			tyre.height = .24
			tyre.radial_segments = 10
			_primitive(tyre,Transform3D(Basis(Vector3.FORWARD,PI*.5),Vector3(side*1.25,.48,z)),Color("292c2d"))
	for z in [-2.0,2.0]:
		_box(Vector3(0,3.53,z),Vector3(.85,.36,.95),"c4c5bc")
	if variant != 1:
		_box(Vector3(2.7,2.6,.6),Vector3(2.8,.09,5.7),PAINT[variant+1])
		for z in [-2.1,3.3]:
			_box(Vector3(4.04,1.3,z),Vector3(.06,2.6,.06),"bbbdaf")
