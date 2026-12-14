@tool
extends Node3D
## Infield holes and the visible east-side holes fitted from the 2003 county aerial.

const GRASS = preload("res://content/tracks/indianapolis/grass.gdshader")
const ATLAS = preload("res://content/tracks/mile_oval/backstraight/material_atlas.png")
const EAST_COURSE = preload("res://content/tracks/indianapolis/brickyard_crossing_east.gd")
const FLOOR_Y := -0.2
const TURF_Y := 0.055
const WATER_Y := 0.03

# Coordinates are in the Indianapolis scene's X/Z plane.
# Green entries list centre, radii, heading in degrees and rise in metres.
const GREENS := [
	[Vector2(200, -143), Vector2(17, 15), -22.0, 1.65],
	[Vector2(-196, -108), Vector2(17, 13), -21.0, 0.85],
	[Vector2(-13, -195), Vector2(19, 13), 12.0, 1.05],
	[Vector2(210, -249), Vector2(14, 11), -28.0, 0.9],
]
# Each pair of tee decks sits on a common mound.
const TEES := [
	[Vector2(299, -251), Vector2(284, -243), 2.4],
	[Vector2(184, -78), Vector2(166, -90), 0.75],
	[Vector2(-329, -109), Vector2(-316, -118), 0.9],
	[Vector2(-44, -236), Vector2(-21, -240), 0.7],
]
const FAIRWAYS := [
	[
		Vector2(176, -127), Vector2(180, -155), Vector2(195, -171), Vector2(218, -176),
		Vector2(230, -163), Vector2(225, -141), Vector2(214, -129), Vector2(211, -108),
		Vector2(200, -102), Vector2(186, -108),
	],
	[
		Vector2(-188, -105), Vector2(-174, -118), Vector2(-138, -130), Vector2(-106, -131),
		Vector2(-62, -140), Vector2(-24, -141), Vector2(21, -132), Vector2(36, -122),
		Vector2(42, -107), Vector2(30, -97), Vector2(-6, -99), Vector2(-53, -100),
		Vector2(-95, -98), Vector2(-141, -98), Vector2(-170, -96),
	],
	[
		Vector2(-239, -175), Vector2(-233, -192), Vector2(-212, -202), Vector2(-176, -208),
		Vector2(-148, -211), Vector2(-119, -215), Vector2(-95, -210), Vector2(-75, -202),
		Vector2(-54, -201), Vector2(-32, -214), Vector2(-6, -216), Vector2(13, -199),
		Vector2(6, -188), Vector2(-22, -180), Vector2(-43, -177), Vector2(-64, -183),
		Vector2(-96, -193), Vector2(-121, -190), Vector2(-154, -184), Vector2(-185, -176),
		Vector2(-218, -167),
	],
	[
		Vector2(27, -223), Vector2(32, -235), Vector2(55, -234), Vector2(89, -226),
		Vector2(122, -223), Vector2(152, -228), Vector2(173, -235), Vector2(187, -254),
		Vector2(206, -266), Vector2(220, -257), Vector2(215, -239), Vector2(200, -222),
		Vector2(179, -210), Vector2(148, -202), Vector2(123, -198), Vector2(91, -201),
		Vector2(64, -201), Vector2(41, -210),
	],
]
const PONDS := [
	[
		Vector2(-230, -59), Vector2(-232, -75), Vector2(-220, -85), Vector2(-196, -91),
		Vector2(-163, -93), Vector2(-139, -92), Vector2(-100, -97), Vector2(-63, -96),
		Vector2(-33, -98), Vector2(-1, -93), Vector2(28, -91), Vector2(63, -92),
		Vector2(93, -86), Vector2(110, -73), Vector2(107, -58), Vector2(93, -50),
		Vector2(66, -48), Vector2(38, -49), Vector2(20, -52), Vector2(3, -64),
		Vector2(-10, -62), Vector2(-31, -54), Vector2(-61, -51), Vector2(-95, -55),
		Vector2(-137, -52), Vector2(-173, -47), Vector2(-205, -48),
	],
	[
		Vector2(253, -185), Vector2(254, -197), Vector2(265, -212), Vector2(281, -223),
		Vector2(300, -231), Vector2(314, -225), Vector2(319, -214), Vector2(309, -199),
		Vector2(295, -189), Vector2(276, -183),
	],
]
const CART_PATHS := [
	[
		Vector2(162, -28), Vector2(160, -59), Vector2(145, -79), Vector2(139, -101),
		Vector2(132, -125), Vector2(133, -151), Vector2(138, -170), Vector2(145, -185),
		Vector2(173, -196), Vector2(211, -211), Vector2(236, -226), Vector2(254, -254),
		Vector2(254, -271),
	],
	[
		Vector2(132, -125), Vector2(102, -126), Vector2(74, -122), Vector2(43, -128),
		Vector2(11, -139), Vector2(-25, -147), Vector2(-67, -148), Vector2(-102, -143),
		Vector2(-145, -142), Vector2(-188, -135), Vector2(-221, -130), Vector2(-256, -122),
		Vector2(-285, -105), Vector2(-317, -100), Vector2(-339, -104), Vector2(-349, -114),
		Vector2(-339, -132), Vector2(-320, -150), Vector2(-287, -167), Vector2(-263, -187),
		Vector2(-230, -206), Vector2(-195, -219), Vector2(-162, -226), Vector2(-127, -231),
		Vector2(-90, -241), Vector2(-62, -248), Vector2(-39, -240), Vector2(-12, -236),
		Vector2(10, -211), Vector2(30, -196), Vector2(54, -192), Vector2(80, -191),
		Vector2(105, -192), Vector2(123, -176), Vector2(140, -175),
	],
	[
		Vector2(254, -254), Vector2(274, -257), Vector2(298, -269), Vector2(329, -270),
		Vector2(341, -267),
	],
	[
		Vector2(139, -101), Vector2(160, -114), Vector2(169, -147), Vector2(181, -169),
		Vector2(210, -188), Vector2(232, -207), Vector2(244, -238), Vector2(254, -254),
	],
]
const BUNKERS := [
	[
		Vector2(44, -230), Vector2(26, -236), Vector2(25, -246), Vector2(49, -251),
		Vector2(77, -250), Vector2(102, -255), Vector2(137, -264), Vector2(163, -258),
		Vector2(182, -258), Vector2(185, -249), Vector2(171, -238), Vector2(152, -232),
		Vector2(127, -229), Vector2(100, -228),
	],
	[
		Vector2(-221, -96), Vector2(-221, -105), Vector2(-214, -112), Vector2(-205, -114),
		Vector2(-205, -108), Vector2(-212, -103),
	],
	[
		Vector2(-196, -123), Vector2(-193, -128), Vector2(-177, -133), Vector2(-174, -130),
		Vector2(-179, -124),
	],
	[
		Vector2(-137, -126), Vector2(-142, -131), Vector2(-138, -134), Vector2(-120, -133),
		Vector2(-116, -129), Vector2(-122, -127),
	],
	[
		Vector2(-34, -168), Vector2(-40, -173), Vector2(-31, -178), Vector2(-20, -180),
		Vector2(-18, -175), Vector2(-25, -169),
	],
	[
		Vector2(-39, -204), Vector2(-40, -210), Vector2(-32, -215), Vector2(-25, -213),
		Vector2(-27, -208),
	],
	[
		Vector2(-18, -208), Vector2(-21, -213), Vector2(-16, -217), Vector2(-10, -215),
		Vector2(-9, -211),
	],
	[
		Vector2(0, -213), Vector2(-2, -220), Vector2(4, -220), Vector2(10, -216),
		Vector2(5, -213),
	],
	[
		Vector2(210, -122), Vector2(210, -127), Vector2(213, -131), Vector2(220, -130),
		Vector2(222, -125), Vector2(218, -121),
	],
	[
		Vector2(201, -247), Vector2(196, -252), Vector2(198, -257), Vector2(203, -258),
		Vector2(209, -254), Vector2(208, -249),
	],
	[
		Vector2(185, -228), Vector2(186, -233), Vector2(192, -237), Vector2(198, -234),
		Vector2(196, -229), Vector2(190, -226),
	],
]

var _surfaces: Dictionary[String, SurfaceTool] = {}

func _ready() -> void:
	_begin("RoughMounds", _grass(Vector3.ONE))
	_begin("Fairways", _grass(Vector3(1.07, 1.12, 0.97), 0.048))
	_begin("GreenCollars", _grass(Vector3(1.13, 1.18, 0.99)))
	_begin("PuttingGreens", _grass(Vector3(1.17, 1.24, 1.02), 0.022))
	_begin("Tees", _grass(Vector3(1.14, 1.20, 1.00), 0.035))
	_begin("BunkerLips", _grass(Vector3(0.89, 0.94, 0.82)))
	_begin("BunkerSand", _gravel(Vector3(0.61, 0.53, 0.39)))
	_begin("PondBanks", _grass(Vector3(0.83, 0.90, 0.78)))
	var water := ShaderMaterial.new()
	water.shader = preload("res://content/tracks/indianapolis/golf_water.gdshader")
	_begin("Water", water)
	_begin("CartPaths", _gravel(Vector3(0.37, 0.35, 0.30)))
	_begin("PinsAndWhiteChecks", _material(Color("eee8d8")))
	_begin("BlackChecks", _material(Color("222628")))

	for outline in FAIRWAYS + EAST_COURSE.FAIRWAYS:
		_patch("Fairways", _smooth_outline(outline), TURF_Y)
	for outline in PONDS + EAST_COURSE.PONDS:
		_build_pond(_smooth_outline(outline))
	for outline in BUNKERS + EAST_COURSE.BUNKERS:
		var sand := _smooth_outline(outline)
		var crest := _scaled(sand, 1.055)
		_rim("BunkerLips", _scaled(sand, 1.14), crest, TURF_Y + 0.015, TURF_Y + 0.27)
		_rim("BunkerLips", crest, sand, TURF_Y + 0.27, TURF_Y + 0.12)
		_patch("BunkerSand", sand, TURF_Y + 0.12)
	for path in CART_PATHS + EAST_COURSE.CART_PATHS:
		_build_ribbon("CartPaths", _curve(path, false).get_baked_points(), 1.13, TURF_Y + 0.055)
	for green in GREENS + EAST_COURSE.GREENS:
		_build_green(green[0], green[1], deg_to_rad(green[2]), green[3])
	for tee in TEES + EAST_COURSE.TEES:
		_build_tees(tee[0], tee[1], tee[2])
	var creek := _curve(EAST_COURSE.CREEK, false).get_baked_points()
	_build_ribbon("PondBanks", creek, 3.8, WATER_Y - 0.045)
	_build_ribbon("Water", creek, 2.45, WATER_Y)
	_finish()

func _build_green(center: Vector2, radii: Vector2, heading: float, rise: float) -> void:
	var green := _ellipse(center, radii, heading)
	var collar := _scaled(green, 1.14)
	var shoulder := _scaled(green, 1.44)
	var green_y := TURF_Y + rise
	_rim("RoughMounds", _scaled(green, 1.60), shoulder, FLOOR_Y + 0.015, TURF_Y + 0.25 * rise)
	_rim("RoughMounds", shoulder, collar, TURF_Y + 0.25 * rise, green_y - 0.09)
	_rim("GreenCollars", collar, green, green_y - 0.09, green_y)
	_patch("PuttingGreens", green, green_y)
	_pin(center, green_y, heading)

func _build_tees(back: Vector2, front: Vector2, rise: float) -> void:
	var direction := back.direction_to(front)
	var center := (back + front) * 0.5
	var length := back.distance_to(front) * 0.5
	var angle := direction.angle()
	var shoulder := _ellipse(center, Vector2(length + 8.5, 7.5), angle)
	var apron := _scaled(shoulder, 1.4)
	var deck_y := TURF_Y + rise
	_rim("RoughMounds", _scaled(shoulder, 1.65), apron, FLOOR_Y + 0.015, TURF_Y + 0.32 * rise)
	_rim("RoughMounds", apron, shoulder, TURF_Y + 0.32 * rise, deck_y)
	_patch("RoughMounds", shoulder, deck_y)
	for point in [back, front]:
		_patch("Tees", _ellipse(point, Vector2(5.3, 3.4), angle), deck_y + 0.06)

func _build_pond(outline: PackedVector2Array) -> void:
	var bank := _scaled(outline, 1.035)
	_rim("PondBanks", _scaled(outline, 1.085), bank, FLOOR_Y + 0.015, TURF_Y + 0.32)
	_rim("PondBanks", bank, outline, TURF_Y + 0.32, WATER_Y)
	_patch("Water", outline, WATER_Y)

func _build_ribbon(key: String, path: PackedVector2Array, half_width: float, y: float) -> void:
	var previous := Vector2.ZERO
	for i in range(path.size()):
		var point := path[i]
		var direction := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		var edge := direction.normalized().orthogonal() * half_width
		if i > 0:
			var a := _at(path[i - 1] + previous, y)
			var b := _at(path[i - 1] - previous, y)
			var c := _at(point + edge, y)
			var d := _at(point - edge, y)
			_triangle(key, a, b, c)
			_triangle(key, b, d, c)
		previous = edge

func _pin(center: Vector2, ground_y: float, heading: float) -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.033
	pole.bottom_radius = 0.033
	pole.height = 2.22
	pole.radial_segments = 8
	pole.rings = 1
	_surfaces["PinsAndWhiteChecks"].append_from(pole, 0, Transform3D(Basis.IDENTITY, Vector3(center.x, ground_y + 1.11, center.y)))
	var along := Vector2.from_angle(heading + 0.7) * 0.24
	for row in range(2):
		for col in range(3):
			var a := _at(center + along * col, ground_y + 2.18 - row * 0.22)
			var b := _at(center + along * (col + 1), a.y)
			var c := b - Vector3.UP * 0.22
			var d := a - Vector3.UP * 0.22
			var surface: SurfaceTool = _surfaces["PinsAndWhiteChecks" if (col + row) % 2 == 0 else "BlackChecks"]
			for vertex in [a, b, d, b, c, d]:
				surface.add_vertex(vertex)

func _smooth_outline(points: Array) -> PackedVector2Array:
	var outline := _curve(points, true).get_baked_points()
	outline.remove_at(outline.size() - 1)
	return outline

func _curve(points: Array, closed: bool) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 2.5
	for i in range(points.size()):
		var point: Vector2 = points[i]
		var before: Vector2 = points[posmod(i - 1, points.size())] if closed else points[maxi(i - 1, 0)]
		var after: Vector2 = points[(i + 1) % points.size()] if closed else points[mini(i + 1, points.size() - 1)]
		var tangent := before.direction_to(after)
		curve.add_point(point, -tangent * point.distance_to(before) * 0.29, tangent * point.distance_to(after) * 0.29)
	if closed:
		curve.add_point(curve.get_point_position(0), curve.get_point_in(0), curve.get_point_out(0))
	return curve

func _ellipse(center: Vector2, radii: Vector2, heading: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i in range(40):
		var angle := TAU * float(i) / 40.0
		var variation := 1.0 + 0.06 * sin(3.0 * angle) + 0.04 * cos(5.0 * angle)
		outline.append(center + (Vector2.from_angle(angle) * radii * variation).rotated(heading))
	return outline

func _scaled(points: PackedVector2Array, scale: float) -> PackedVector2Array:
	var center := Vector2.ZERO
	for point in points:
		center += point
	center /= points.size()
	var result := PackedVector2Array()
	for point in points:
		result.append(center + (point - center) * scale)
	return result

func _patch(key: String, outline: PackedVector2Array, y: float) -> void:
	var indices := Geometry2D.triangulate_polygon(outline)
	for i in range(0, indices.size(), 3):
		_triangle(key, _at(outline[indices[i]], y), _at(outline[indices[i + 1]], y), _at(outline[indices[i + 2]], y))

func _rim(key: String, outer: PackedVector2Array, inner: PackedVector2Array, outer_y: float, inner_y: float) -> void:
	for i in range(outer.size()):
		var next := (i + 1) % outer.size()
		var a := _at(outer[i], outer_y)
		var b := _at(outer[next], outer_y)
		var c := _at(inner[next], inner_y)
		var d := _at(inner[i], inner_y)
		_triangle(key, a, b, d)
		_triangle(key, b, c, d)

func _triangle(key: String, a: Vector3, b: Vector3, c: Vector3) -> void:
	var surface: SurfaceTool = _surfaces[key]
	if (b - a).cross(c - a).y > 0.0:
		var swap := b
		b = c
		c = swap
	for point in [a, b, c]:
		surface.add_vertex(point)

func _at(point: Vector2, y: float) -> Vector3:
	return Vector3(point.x, y, point.y)

func _grass(tint: Vector3, stripes: float = 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GRASS
	material.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	material.set_shader_parameter("atlas", ATLAS)
	material.set_shader_parameter("turf_tint", tint)
	material.set_shader_parameter("mowing_axis", Vector2(0.6, 0.8))
	material.set_shader_parameter("mowing_strength", stripes)
	return material

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.94
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _gravel(tone: Vector3) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/indianapolis/usgp_gravel.gdshader")
	material.set_shader_parameter("gravel_tone", tone)
	return material

func _begin(label: String, material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	surface.set_material(material)
	_surfaces[label] = surface

func _finish() -> void:
	for label in _surfaces:
		var surface := _surfaces[label]
		surface.index()
		surface.generate_normals()
		var instance := MeshInstance3D.new()
		instance.name = label
		instance.mesh = surface.commit()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	_surfaces.clear()
