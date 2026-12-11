@tool
extends "res://content/tracks/texas/infield.gd"
## Authored ground surfaces adapted from the supplied Google Maps aerial.
## +Z is the frontstretch; the two ponds lie in the backstretch half.
## Reuse the ground ribbon/triangulation helpers, but no Texas layout.
const PADDOCK_ELEVATION := -.13
var _turf_blades: Node3D
var _ground_y: float

func _ready() -> void:
	pass

func build(turf_blades: Node3D, ground_y: float) -> void:
	_turf_blades = turf_blades
	_ground_y = ground_y
	_add_surface("PaddockConcrete","95988f","95988f",2)
	_add_surface("GaragePads","a3a59b","a3a59b",2)
	_add_surface("ServiceRoads","777b75","777b75",3)
	_add_surface("RoadCourse","686d69","686d69",3)
	_add_surface("RoadEdges","c5c7b9","c5c7b9",3)
	_add_surface("ParkingPaint","c3c4b6","c3c4b6",3)
	_add_surface("SandyShore","999475","999475",0)
	var water := ShaderMaterial.new()
	water.shader = preload("res://content/tracks/homestead/water.gdshader")
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(water)
	_builders["Lakes"] = builder
	# All layers are below the imported apron/pit elevation (0.25 m).
	# Surface heights are separated enough to avoid flicker in overhead views.
	_polygon("PaddockConcrete",PackedVector2Array([Vector2(-310,58),Vector2(-315,115),
		Vector2(-274,162),Vector2(-195,174),Vector2(252,169),Vector2(294,128),
		Vector2(285,60),Vector2(200,43),Vector2(-225,42)]),PADDOCK_ELEVATION)
	# Two long garage strips and the cross aisle visible behind pit lane.
	for z in [91.0,137.0]:
		_rect("GaragePads",Vector2(-240,z-10),Vector2(245,z+10),-.10)
		_path("ServiceRoads",PackedVector2Array([Vector2(-258,z+17),Vector2(264,z+17)]),9,-.08)
	for x in [-265.0,-85.0,84.0,262.0]:
		_path("ServiceRoads",PackedVector2Array([Vector2(x,49),Vector2(x,161)]),8,-.06)
	for x in range(-230,240,12):
		for z in [68.0,113.0]:
			_path("ParkingPaint",PackedVector2Array([Vector2(x,z-7),Vector2(x,z+7)]),.13,-.035)
	# Service spine separates paddock from the long, narrow central lake.
	_path("ServiceRoads",_curve([Vector2(-346,50),Vector2(-260,24),Vector2(-85,21),
		Vector2(120,21),Vector2(292,31),Vector2(352,73)],false),8,-.09)
	var lake := PackedVector2Array([Vector2(-241,-48),Vector2(-215,-33),Vector2(-125,-30),
		Vector2(125,-32),Vector2(233,-26),Vector2(263,-43),Vector2(265,-88),
		Vector2(235,-105),Vector2(110,-105),Vector2(-110,-108),Vector2(-232,-101),Vector2(-250,-83)])
	_lake(lake)
	_lake(PackedVector2Array([Vector2(-367,62),Vector2(-349,67),Vector2(-332,45),
		Vector2(-323,12),Vector2(-332,-16),Vector2(-353,-23),Vector2(-374,-8),Vector2(-381,28)]))
	# The road course wraps the lake and folds around the small western pond.
	var circuit := _curve([Vector2(-285,0),Vector2(-309,-33),Vector2(-305,-115),
		Vector2(-255,-150),Vector2(-120,-153),Vector2(110,-152),Vector2(295,-141),
		Vector2(346,-100),Vector2(355,-25),Vector2(344,73),Vector2(313,114),
		Vector2(291,88),Vector2(303,39),Vector2(279,0),Vector2(190,-5),
		Vector2(40,-5),Vector2(-130,-3),Vector2(-240,1)],true)
	_path("RoadEdges",circuit,13.5,-.085)
	_path("RoadCourse",circuit,12,-.055)
	var west_loop := _curve([Vector2(-306,75),Vector2(-332,94),Vector2(-391,62),
		Vector2(-405,10),Vector2(-388,-52),Vector2(-351,-74),Vector2(-309,-33)],false)
	_path("RoadEdges",west_loop,11,-.085)
	_path("RoadCourse",west_loop,9.5,-.055)
	# Straight service lane inside the backstretch and its two curved connectors.
	var back_lane := _curve([Vector2(-340,-119),Vector2(-311,-177),Vector2(-200,-185),
		Vector2(80,-185),Vector2(302,-178),Vector2(369,-122)],false)
	_path("RoadEdges",back_lane,8.8,-.08)
	_path("ServiceRoads",back_lane,7.5,-.05)
	for x in [-275.0,275.0]:
		_path("ServiceRoads",PackedVector2Array([Vector2(x,-176),Vector2(x,-142)]),6,-.03)
	# Pale access apron at the lake's eastern end, a recognizable aerial feature.
	_polygon("GaragePads",PackedVector2Array([Vector2(269,-99),Vector2(291,-90),
		Vector2(295,-46),Vector2(275,-35)]),-.04)
	for key in _builders:
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = _builders[key].commit()
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
	_builders.clear()
	_garages()
	var vehicles = preload("res://content/tracks/homestead/paddock_vehicles.gd").new()
	vehicles.name = "PaddockVehicles"
	vehicles.position.y = PADDOCK_ELEVATION
	add_child(vehicles)
	vehicles.build()

func _add_surface(key: String, base: String, secondary: String, kind: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/homestead/ground_surface.gdshader")
	material.set_shader_parameter("base_color",Color(base))
	material.set_shader_parameter("secondary_color",Color(secondary))
	material.set_shader_parameter("surface_kind",kind)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(material)
	_builders[key] = builder

func _vertex(builder: SurfaceTool, p: Vector2, height: float) -> void:
	# Separate the layered paving by enough depth for the long inspection views.
	var level := height
	if builder == _builders.get("GaragePads"): level = .02
	if builder == _builders.get("ServiceRoads") or builder == _builders.get("RoadCourse") or builder == _builders.get("RoadEdges"): level = .12
	if builder == _builders.get("ParkingPaint"): level = .18
	super._vertex(builder,p,level)

func _path(key: String, points: PackedVector2Array, width: float, height: float) -> void:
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
	if key == "RoadEdges" and width > 1.0:
		# Narrow, non-overlapping edge ribbons avoid coplanar full-width overlays.
		_turf_blades.add_roadside(left, right, _ground_y)
		_path(key,left,.5,height)
		_path(key,right,.5,height)
		return
	for i in range(points.size()-1):
		# Clockwise front faces with upward normals (Godot's winding convention).
		for p in [left[i],right[i+1],left[i+1],left[i],right[i],right[i+1]]:
			_vertex(_builders[key],p,height)

func _lake(points: PackedVector2Array) -> void:
	# A bank ring, not a full polygon under the water: no depth overlap at range.
	var center := Vector2.ZERO
	for p in points: center += p
	center /= points.size()
	for i in range(points.size()):
		var a := points[i]
		var b := points[(i+1)%points.size()]
		var outer_a := a+(a-center).normalized()*3
		var outer_b := b+(b-center).normalized()*3
		_polygon("SandyShore",PackedVector2Array([a,b,outer_b,outer_a]),.12)
	_polygon("Lakes",points,.12)

func _garages() -> void:
	# Low cream/turquoise garages give the paddock depth at track level.
	var batches = preload("res://content/tracks/homestead/mesh_builder.gd").new()
	batches.name = "GarageBuildings"
	add_child(batches)
	for entry in [["walls","c5bfa8"],["roof","bbc7c4"],["doors","577c7e"],["trim","64a6a5"]]:
		batches._material(entry[0],entry[1])
	for z in [92.0,138.0]:
		for x in [-166.0,159.0]:
			batches._box("walls",Vector3(x,2.5,z),Vector3(133,5,12))
			batches._box("roof",Vector3(x,5.15,z),Vector3(136,.3,14))
			batches._box("trim",Vector3(x,4.5,z-6.1),Vector3(133,.55,.2))
			for door in range(18):
				batches._box("doors",Vector3(x-62+door*7.3,1.8,z-6.12),Vector3(5.5,3.4,.12))
	# Central landmark is authored separately as Victory Lane and the glass building.
	batches._finish()
