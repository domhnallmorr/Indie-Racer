@tool
extends Node3D
## The 2000–01 USGP infield leg, traced from the 2003 county orthophoto and
## fitted to the imported oval. The existing oval provides the shared section.
const ASPHALT = preload("res://content/tracks/indianapolis/asphalt.gdshader")
const GRAVEL = preload("res://content/tracks/indianapolis/usgp_gravel.gdshader")
const ROAD_Y := .008
const HALF_WIDTH := 7.1
const KERB_WIDTH := 1.35
const KERB_BLOCK_LENGTH := 3.2
const CENTERLINE := [
	# Turn 4 end of the front straight, opening technical section, and north sweep.
	Vector2(-458,329),Vector2(-459,309),Vector2(-461,284),Vector2(-468,266),
	Vector2(-487,252),Vector2(-510,245),Vector2(-535,246),Vector2(-559,244),
	Vector2(-581,238),Vector2(-608,228),Vector2(-628,214),Vector2(-646,196),
	Vector2(-662,171),Vector2(-677,146),Vector2(-690,122),Vector2(-693,109),
	Vector2(-688,92),Vector2(-677,79),Vector2(-661,69),Vector2(-645,63),
	Vector2(-623,61),Vector2(-548,62),Vector2(-516,66),Vector2(-499,74),
	Vector2(-481,89),Vector2(-464,113),Vector2(-447,138),Vector2(-429,163),
	Vector2(-411,186),Vector2(-391,202),Vector2(-369,212),Vector2(-348,215),
	Vector2(-326,208),Vector2(-307,196),Vector2(-296,178),Vector2(-293,163),
	Vector2(-296,146),Vector2(-304,128),Vector2(-315,110),Vector2(-325,91),
	Vector2(-329,77),Vector2(-326,62),Vector2(-318,49),Vector2(-304,38),
	Vector2(-284,28),Vector2(-262,23),Vector2(-233,22),Vector2(-153,21),
	# Back straight and the original southern S-bends.
	Vector2(100,21),Vector2(239,19),Vector2(270,16),Vector2(287,7),
	Vector2(294,-4),Vector2(292,-29),Vector2(290,-57),Vector2(289,-82),
	Vector2(294,-100),Vector2(307,-111),Vector2(321,-111),Vector2(337,-104),
	Vector2(347,-90),Vector2(353,-75),Vector2(363,-70),Vector2(375,-75),
	Vector2(385,-89),Vector2(390,-104),Vector2(389,-127),Vector2(385,-166),
	Vector2(381,-199),Vector2(378,-234),Vector2(378,-260),Vector2(382,-278),
	Vector2(395,-291),Vector2(411,-301),Vector2(435,-309),Vector2(458,-311),
	Vector2(482,-310),
	# Sweep toward the south short chute.
	Vector2(513,-303),Vector2(545,-303),Vector2(571,-298),Vector2(596,-291),
	Vector2(623,-282),Vector2(646,-275),Vector2(665,-263),Vector2(685,-248),
	Vector2(700,-230),Vector2(712,-213),Vector2(722,-193),Vector2(729,-173),
	Vector2(735,-153),Vector2(739,-132),
]
# From/to centreline control points and edge sign. Both entry/exit and apex
# kerbs are present where the original infield ran beside gravel or turf.
const KERBS := [
	Vector3i(2,6,-1),Vector3i(6,9,1),Vector3i(13,20,1),
	Vector3i(22,27,1),Vector3i(28,36,-1),Vector3i(39,46,1),
	Vector3i(50,53,-1),Vector3i(55,61,1),Vector3i(61,67,-1),Vector3i(70,75,1),
]
const GRAVEL_TRAPS := [
	[
		Vector2(-656,263),Vector2(-691,226),Vector2(-719,176),Vector2(-738,123),
		Vector2(-737,32),Vector2(-530,29),Vector2(-526,53),Vector2(-639,55),
		Vector2(-673,68),Vector2(-700,96),Vector2(-703,118),Vector2(-688,157),
		Vector2(-666,196),Vector2(-633,228),Vector2(-601,258),
	],
	[
		Vector2(-559,242),Vector2(-578,232),Vector2(-592,218),Vector2(-455,210),
		Vector2(-455,278),Vector2(-474,259),Vector2(-500,247),
	],
	[
		Vector2(-432,135),Vector2(-453,103),Vector2(-477,75),Vector2(-499,53),
		Vector2(-432,52),Vector2(-382,136),
	],
	[
		Vector2(-345,272),Vector2(-379,237),Vector2(-404,201),Vector2(-369,216),
		Vector2(-332,213),Vector2(-302,195),Vector2(-287,165),Vector2(-288,136),
		Vector2(-299,108),Vector2(-305,80),Vector2(-304,66),Vector2(-251,190),
		Vector2(-283,220),
	],
	[
		Vector2(361,-276),Vector2(358,-336),Vector2(485,-336),Vector2(538,-319),
		Vector2(565,-302),Vector2(551,-293),Vector2(509,-312),Vector2(468,-316),
		Vector2(429,-312),Vector2(398,-293),
	],
]
const PAVED_APRONS := [
	[Vector2(-485,326),Vector2(-431,326),Vector2(-444,295),Vector2(-453,276),
		Vector2(-475,275),Vector2(-486,300)],
	[Vector2(-631,48),Vector2(-550,48),Vector2(-505,50),Vector2(-498,29),
		Vector2(-632,28)],
	[Vector2(365,-233),Vector2(366,-272),Vector2(376,-291),Vector2(391,-302),
		Vector2(416,-312),Vector2(416,-298),Vector2(387,-280),Vector2(376,-234)],
	[Vector2(657,-268),Vector2(684,-246),Vector2(708,-213),
		Vector2(729,-174),Vector2(746,-156),Vector2(735,-215),Vector2(704,-253)],
]

var _batches: Dictionary = {}
var _boundary := PackedVector2Array()

func _ready() -> void:
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in geometry.strips:
		if strip.name == "InnerWall":
			# Use the infield face of the existing wall, including the pit-out
			# setback, so the visual joins stop short of the oval surfaces.
			for i in range(0,strip.rows.size()-1,3):
				var point: Array = strip.rows[i][1]
				_boundary.append(Vector2(point[0],point[2]))
			break
	if _boundary.is_empty():
		return
	_begin("GravelTraps",_shader(GRAVEL),-.09)
	_begin("PavedRunoff",_asphalt("686864"),-.044)
	_begin("RoadAsphalt",_asphalt("4c4e4b"),ROAD_Y)
	_begin("EdgeLines",_paint("d4d2c4"),ROAD_Y+.014)
	_begin("RedKerbs",_paint("a93a33"),ROAD_Y+.037)
	_begin("WhiteKerbs",_paint("d8d1bd"),ROAD_Y+.037)
	for trap in GRAVEL_TRAPS:
		_polygon("GravelTraps",PackedVector2Array(trap))
	for apron in PAVED_APRONS:
		_polygon("PavedRunoff",PackedVector2Array(apron))
	var curve := _course_curve()
	var length := curve.get_baked_length()
	_polygon("RoadAsphalt",_strip(curve,0,length,-HALF_WIDTH,HALF_WIDTH,2.0))
	for side: float in [-1,1]:
		var edge := side*(HALF_WIDTH-.21)
		_polygon("EdgeLines",_strip(curve,5,length-8,edge-.09,edge+.09,2.0))
	for kerb in KERBS:
		_add_kerb(curve,kerb)
	_finish()

func _course_curve() -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 1.25
	for i in range(CENTERLINE.size()):
		var point: Vector2 = CENTERLINE[i]
		var incoming: Vector2 = point-CENTERLINE[maxi(i-1,0)]
		var outgoing: Vector2 = CENTERLINE[mini(i+1,CENTERLINE.size()-1)]-point
		var tangent := (incoming.normalized()+outgoing.normalized()).normalized()
		curve.add_point(point,-tangent*incoming.length()/3.0,tangent*outgoing.length()/3.0)
	return curve

func _add_kerb(curve: Curve2D,span: Vector3i) -> void:
	var start := curve.get_closest_offset(CENTERLINE[span.x])
	var end := curve.get_closest_offset(CENTERLINE[span.y])
	var count := ceili((end-start)/KERB_BLOCK_LENGTH)
	var inner := span.z*(HALF_WIDTH-.10)
	var outer := inner+span.z*KERB_WIDTH
	for i in range(count):
		var a := lerpf(start,end,float(i)/count)
		var b := lerpf(start,end,float(i+1)/count)
		var key := "RedKerbs" if i%2 == 0 else "WhiteKerbs"
		_polygon(key,_strip(curve,a,b,minf(inner,outer),maxf(inner,outer),1.25))

func _strip(curve: Curve2D,start: float,end: float,low: float,high: float,step: float) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	var other_side := PackedVector2Array()
	var length := curve.get_baked_length()
	var count := maxi(1,ceili((end-start)/step))
	for i in range(count+1):
		var s := lerpf(start,end,float(i)/count)
		var point := curve.sample_baked(s)
		var direction := (curve.sample_baked(minf(length,s+1.3))-curve.sample_baked(maxf(0,s-1.3))).normalized()
		var lateral := Vector2(-direction.y,direction.x)
		polygon.append(point+lateral*low)
		other_side.append(point+lateral*high)
	other_side.reverse()
	polygon.append_array(other_side)
	return polygon

func _begin(key: String,material: Material,height: float) -> void:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(material)
	_batches[key] = [builder,height]

func _polygon(key: String,polygon: PackedVector2Array) -> void:
	var batch: Array = _batches[key]
	var builder: SurfaceTool = batch[0]
	var height: float = batch[1]
	for part in Geometry2D.intersect_polygons(polygon,_boundary):
		var triangles := Geometry2D.triangulate_polygon(part)
		# Triangulate_polygon gives counter-clockwise points in X/Z, which
		# face up as clockwise vertices in Godot's 3D winding convention.
		for index in triangles:
			var p := part[index]
			builder.set_normal(Vector3.UP)
			builder.add_vertex(Vector3(p.x,height,p.y))

func _finish() -> void:
	for key in _batches:
		var builder: SurfaceTool = _batches[key][0]
		var mesh := builder.commit()
		if mesh == null:
			continue
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	_batches.clear()
	_boundary.clear()

func _asphalt(colour: String) -> ShaderMaterial:
	var material := _shader(ASPHALT)
	material.set_shader_parameter("asphalt_tone",Color(colour))
	return material

func _shader(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

func _paint(colour: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(colour)
	material.roughness = .92
	material.metallic_specular = .14
	return material
