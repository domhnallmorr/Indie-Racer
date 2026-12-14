@tool
extends Node3D
## Ground-only period-inspired layout: paddock, service roads and infield circuit.
const SURFACE = preload("res://content/tracks/texas/infield_surface.gdshader")
const GARAGE_YARD_CENTERS := [-140.0, 10.0, 160.0]
const TRANSPORTER_COLUMNS := [1.0, 15.0, 29.0, 43.0]
const TRANSPORTER_ROWS := [66.0, 99.0, 136.0]
const YARD_ASPHALT_Y := -.096
const GARAGE_APRON_Y := -.14
const CAMP_PITCH_Y := -.155
# Pitch coordinates are world X, world Z, and vehicle heading in degrees.
const CAMP_PITCHES := [
	[
		Vector3(-210, -25, 173), Vector3(-197, -27, 183), Vector3(-184, -29, 171),
		Vector3(-164, -29, 190), Vector3(-150, -28, 173), Vector3(-137, -25, 165),
		Vector3(-203, -1, -8), Vector3(-190, -2, 4), Vector3(-177, -3, -6),
		Vector3(-157, -4, 8), Vector3(-144, -2, -10), Vector3(-127, 1, 16),
	],
	[
		Vector3(123, -17, 151), Vector3(137, -23, 149), Vector3(150, -27, 164),
		Vector3(168, -31, 175), Vector3(182, -32, 191), Vector3(196, -31, 180),
		Vector3(118, 7, -34), Vector3(131, 2, -24), Vector3(145, -1, -18),
		Vector3(165, -5, -12), Vector3(179, -5, 6), Vector3(203, -4, 10),
	],
	[
		Vector3(-151, -130, -12), Vector3(-138, -129, 4), Vector3(-123, -130, -6),
		Vector3(-110, -132, 10), Vector3(-64, -133, -14), Vector3(-50, -134, 5),
		Vector3(-35, -136, -4), Vector3(84, -134, 1), Vector3(99, -134, -8),
		Vector3(115, -134, 9), Vector3(-141, -154, 172), Vector3(-127, -155, 186),
		Vector3(-113, -155, 178), Vector3(-65, -158, 177), Vector3(-51, -159, 189),
		Vector3(94, -159, 183), Vector3(108, -159, 172), Vector3(124, -159, 183),
	],
]

var _builders: Dictionary = {}

func _ready() -> void:
	_add_surface("DryInfieldGrass","677345","858457",0)
	_add_surface("GarageAprons","a69b85","a69b85",2)
	_add_surface("TransporterYards","71726b","71726b",3)
	_add_surface("ServiceAsphalt","5c605d","5c605d",3)
	_add_surface("CampLanes","8f8570","a39378",4)
	_add_surface("CampPitches","878465","9f9373",4)
	_add_surface("RoadCourseAsphalt","444c50","444c50",3)
	_add_surface("ParkingPaint","c7c5ae","c7c5ae",3)
	_add_surface("RoadCourseEdges","c6c9c2","c6c9c2",3)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/texas/geometry.json"))
	var boundary := PackedVector2Array()
	for strip in data.strips:
		if strip.name == "Apron":
			for i in range(strip.rows.size()-1):
				var p: Array = strip.rows[i][-1]
				boundary.append(Vector2(p[0],p[2]))
	_polygon("DryInfieldGrass",boundary,-.18)
	_build_paddock()
	_build_camping()
	# The backstraight half is a maintained road course, not abandoned paving.
	# This is a visual approximation of the supplied map, without racing AI/routes.
	var circuit := _curve([Vector2(-287,-62),Vector2(-310,-108),Vector2(-268,-150),
		Vector2(-150,-177),Vector2(0,-183),Vector2(165,-175),Vector2(276,-144),
		Vector2(305,-96),Vector2(272,-55),Vector2(212,-45),Vector2(155,-64),
		Vector2(92,-102),Vector2(35,-111),Vector2(-35,-81),Vector2(-125,-48),Vector2(-221,-43)],true)
	_road_edges(circuit)
	_path("RoadCourseAsphalt",circuit,12,-.10)
	for key in _builders:
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = _builders[key].commit()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	_builders.clear()

func _build_paddock() -> void:
	# The spine joins both road-course spurs. A rear lane and two cross aisles
	# give the garage yards access in both directions.
	_path("ServiceAsphalt",_curve([
		Vector2(-287,-63),Vector2(-268,-21),Vector2(-248,15),Vector2(-224,28),
		Vector2(-188,28),Vector2(-110,28),Vector2(0,28),Vector2(110,28),
		Vector2(188,28),Vector2(224,26),Vector2(246,10),Vector2(256,-21),
		Vector2(274,-55),
	],false),9,-.085)
	_path("ServiceAsphalt",_curve([
		Vector2(-224,28),Vector2(-208,44),Vector2(-208,77),Vector2(-209,143),
		Vector2(-201,157),Vector2(-185,165),Vector2(-155,165),Vector2(-80,165),
		Vector2(0,165),Vector2(80,165),Vector2(155,165),Vector2(189,165),
		Vector2(213,157),Vector2(226,140),Vector2(228,109),Vector2(228,67),
		Vector2(231,43),Vector2(239,17),
	],false),8,-.085)
	for x in [-65.0,85.0]:
		_path("ServiceAsphalt",PackedVector2Array([Vector2(x,27),Vector2(x,165)]),7,-.085)
	for yard in range(GARAGE_YARD_CENTERS.size()):
		var x: float = GARAGE_YARD_CENTERS[yard]
		# Driveways line up with the gaps between transporter columns.
		var aisle: float = x+[22.0,8.0,36.0][yard]
		_polygon("GarageAprons",PackedVector2Array([
			Vector2(x-46,52),Vector2(x-12,52),Vector2(x-7,59),Vector2(x-7,141),
			Vector2(x-15,147),Vector2(x-46,147),Vector2(x-51,141),Vector2(x-51,59),
		]),GARAGE_APRON_Y)
		_polygon("TransporterYards",PackedVector2Array([
			Vector2(x-10,52),Vector2(x+47,52),Vector2(x+52,57),Vector2(x+52,146),
			Vector2(x+46,151),Vector2(x-10,151),
		]),YARD_ASPHALT_Y)
		_path("ServiceAsphalt",_curve([
			Vector2(aisle+10,28),Vector2(aisle+2,37),Vector2(aisle,48),Vector2(aisle,54),
		],false),9,-.085)
		_path("ServiceAsphalt",PackedVector2Array([
			Vector2(aisle,149),Vector2(aisle,165),
		]),9,-.085)
		for column in TRANSPORTER_COLUMNS:
			for row in TRANSPORTER_ROWS:
				for side in [-3.3,3.3]:
					var stripe_x: float = x+column+side
					_rect("ParkingPaint",Vector2(stripe_x-.085,row-10.5),Vector2(stripe_x+.085,row+10.5),-.072)

func _build_camping() -> void:
	_path("CampLanes",_curve([
		Vector2(-238,22),Vector2(-224,1),Vector2(-207,-12),Vector2(-169,-16),
		Vector2(-137,-13),Vector2(-114,-6),Vector2(-101,8),Vector2(-95,28),
	],false),6.5,-.129)
	_path("CampLanes",_curve([
		Vector2(88,28),Vector2(106,14),Vector2(126,-4),Vector2(155,-15),
		Vector2(186,-19),Vector2(209,-16),Vector2(228,-4),Vector2(241,17),
	],false),6.5,-.129)
	_path("CampLanes",_curve([
		Vector2(-207,-167),Vector2(-179,-149),Vector2(-140,-142),Vector2(-89,-145),
		Vector2(-35,-148),Vector2(32,-149),Vector2(98,-147),Vector2(153,-149),
		Vector2(183,-155),Vector2(207,-167),
	],false),6.5,-.129)
	var pitch_outline := PackedVector2Array([
		Vector2(-2.8,-8.5),Vector2(2.4,-8.5),Vector2(3.2,-4),
		Vector2(3,5.5),Vector2(1.7,6.6),Vector2(-2.7,5.8),Vector2(-3.3,.5),
	])
	for camp in CAMP_PITCHES:
		for pitch: Vector3 in camp:
			var placement := Transform2D(-deg_to_rad(pitch.z),Vector2(pitch.x,pitch.y))
			_polygon("CampPitches",placement*pitch_outline,CAMP_PITCH_Y)

func _add_surface(key: String,base: String,secondary: String,kind: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	material.set_shader_parameter("base_color",Color(base))
	material.set_shader_parameter("secondary_color",Color(secondary))
	material.set_shader_parameter("surface_kind",kind)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(material)
	_builders[key] = builder

func _vertex(builder: SurfaceTool,p: Vector2,height: float) -> void:
	builder.set_normal(Vector3.UP)
	builder.set_uv(p)
	builder.add_vertex(Vector3(p.x,height,p.y))

func _polygon(key: String,points: PackedVector2Array,height: float) -> void:
	var indices := Geometry2D.triangulate_polygon(points)
	assert(not indices.is_empty(),"Invalid infield polygon")
	for i in indices: _vertex(_builders[key],points[i],height)

func _rect(key: String,a: Vector2,b: Vector2,height: float) -> void:
	_polygon(key,PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]),height)

func _path(key: String,points: PackedVector2Array,width: float,height: float) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var closed := points[0].is_equal_approx(points[-1])
	for i in range(points.size()):
		var previous := points[points.size()-2] if closed and i==0 else points[maxi(0,i-1)]
		var next := points[1] if closed and i==points.size()-1 else points[mini(points.size()-1,i+1)]
		var tangent := (next-previous).normalized()
		var offset := Vector2(-tangent.y,tangent.x)*width*.5
		left.append(points[i]+offset)
		right.append(points[i]-offset)
	for i in range(points.size()-1):
		for p in [left[i],left[i+1],right[i+1],left[i],right[i+1],right[i]]:
			_vertex(_builders[key],p,height)

func _curve(points: Array,closed: bool) -> PackedVector2Array:
	var result := PackedVector2Array()
	var n := points.size()
	for i in range(n if closed else n-1):
		var a: Vector2 = points[(i-1+n)%n] if closed else points[maxi(0,i-1)]
		var b: Vector2 = points[i]
		var c: Vector2 = points[(i+1)%n]
		var d: Vector2 = points[(i+2)%n] if closed else points[mini(n-1,i+2)]
		var steps := maxi(4,ceili(b.distance_to(c)/3))
		for j in range(steps):
			var t := float(j)/steps
			result.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t))
	result.append(points[0] if closed else points[-1])
	return result

func _road_edges(points: PackedVector2Array) -> void:
	# Separate narrow ribbons avoid overlapping the asphalt at distant views.
	for side in [-1.0,1.0]:
		var edge := PackedVector2Array()
		for i in range(points.size()):
			var previous := points[points.size()-2] if i==0 else points[i-1]
			var next := points[1] if i==points.size()-1 else points[i+1]
			var tangent := (next-previous).normalized()
			edge.append(points[i]+Vector2(-tangent.y,tangent.x)*side*6.12)
		_path("RoadCourseEdges",edge,.20,-.10)

