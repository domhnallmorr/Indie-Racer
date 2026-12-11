@tool
extends Node3D
## Atlanta satellite-inspired ground layout, fitted inside the authored inner wall.
const SURFACE = preload("res://content/tracks/texas/infield_surface.gdshader")
const PIT_SERVICE_Z := 175.0
const PIT_SERVICE_WIDTH := 9.0
const PIT_SERVICE_Y := -.06
var _builders: Dictionary = {}

func build(stations: Array[Node3D], pit_wall_back_z: float) -> void:
	for item in [["PaddockConcrete","aaa99f",2],["GarageAprons","b5ad99",2],
		["PitCrewConcrete","9c9b94",2],["ServiceAsphalt","5d6263",3],["ParkingPaint","d5d3bf",3]]:
		_add_surface(item[0],item[1],item[1],item[2])
	_rect("PaddockConcrete",Vector2(-230,18),Vector2(225,165),-.15)
	for x in [-135.0,0.0,135.0]:
		_rect("GarageAprons",Vector2(x-23,37),Vector2(x+23,143),-.12)
	# A long loop and cross streets give the infield its visible satellite pattern.
	var loop := _curve([Vector2(-275,145),Vector2(-292,80),Vector2(-290,-95),
		Vector2(-245,-165),Vector2(0,-170),Vector2(245,-165),
		Vector2(292,-95),Vector2(292,85),Vector2(270,145),Vector2(0,151)],true)
	_path("ServiceAsphalt",loop,10,-.10)
	_path("ServiceAsphalt",PackedVector2Array([Vector2(-289,-12),Vector2(290,-12)]),10,-.08)
	for x in [-222.0,-68.0,68.0,222.0]:
		_path("ServiceAsphalt",PackedVector2Array([Vector2(x,-165),Vector2(x,152)]),7,-.07)
	for x in [-145.0,145.0]:
		_rect("ServiceAsphalt",Vector2(x-63,-144),Vector2(x+63,-31),-.13)
		for row in range(3):
			var z := -133.0+row*37
			for slot in range(23):
				var px: float = x-57+slot*5
				_path("ParkingPaint",PackedVector2Array([Vector2(px,z),Vector2(px,z+13)]),.12,-.06)
	# Round both ends of the pit service road into the paddock loop.
	_path("ServiceAsphalt", PackedVector2Array([
		Vector2(-258.0,142.0), Vector2(-258.0,PIT_SERVICE_Z-10.0),
		Vector2(-257.2,PIT_SERVICE_Z-6.2), Vector2(-255.1,PIT_SERVICE_Z-2.9),
		Vector2(-251.8,PIT_SERVICE_Z-.8), Vector2(-248.0,PIT_SERVICE_Z),
		Vector2(248.0,PIT_SERVICE_Z), Vector2(251.8,PIT_SERVICE_Z-.8),
		Vector2(255.1,PIT_SERVICE_Z-2.9), Vector2(257.2,PIT_SERVICE_Z-6.2),
		Vector2(258.0,PIT_SERVICE_Z-10.0), Vector2(258.0,142.0),
	]), PIT_SERVICE_WIDTH, PIT_SERVICE_Y)
	_pit_crew_apron(stations, pit_wall_back_z)
	for key in _builders:
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = _builders[key].commit()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	_builders.clear()

func _pit_crew_apron(stations: Array[Node3D], pit_wall_back_z: float) -> void:
	var first: Vector3 = stations.front().position
	var last: Vector3 = stations.back().position
	var wall_edge := pit_wall_back_z + .08
	var crew_edge := first.z - 10.0
	var outline := PackedVector2Array([
		Vector2(first.x-8.0, wall_edge), Vector2(last.x+8.0, wall_edge),
		Vector2(last.x+18.0, wall_edge-1.0), Vector2(last.x+24.0, first.z),
		Vector2(last.x+19.0, crew_edge+5.0), Vector2(last.x+10.0, crew_edge+1.5),
		Vector2(last.x+4.0, crew_edge), Vector2(first.x-4.0, crew_edge),
		Vector2(first.x-10.0, crew_edge+1.5), Vector2(first.x-19.0, crew_edge+5.0),
		Vector2(first.x-24.0, first.z), Vector2(first.x-18.0, wall_edge-1.0),
	])
	_polygon("PitCrewConcrete", outline, first.y)

	var service_edge := PIT_SERVICE_Z + PIT_SERVICE_WIDTH*.5
	for fraction in [.14, .50, .86]:
		var x := lerpf(first.x, last.x, fraction)
		_polygon("ServiceAsphalt", PackedVector2Array([
			Vector2(x-5.0, service_edge), Vector2(x+5.0, service_edge),
			Vector2(x+3.0, service_edge+3.0), Vector2(x+3.0, crew_edge-2.0),
			Vector2(x+4.0, crew_edge+.2), Vector2(x-4.0, crew_edge+.2),
			Vector2(x-3.0, crew_edge-2.0), Vector2(x-3.0, service_edge+3.0),
		]), PIT_SERVICE_Y)

func _add_surface(key: String,base: String,secondary: String,kind: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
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
		for p in [left[i],right[i+1],left[i+1],left[i],right[i],right[i+1]]:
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


