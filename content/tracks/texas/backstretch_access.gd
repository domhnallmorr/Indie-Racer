@tool
extends Node3D
## Service road in front of the Turn 2 building and behind the bleachers.

const PICKUP := preload("res://content/vehicles/safety_crew/silverado.glb")
const SEDAN := preload("res://content/vehicles/pace_car/aurora.glb")
const SURFACE := preload("res://content/tracks/texas/infield_surface.gdshader")
const PRAIRIE := preload("res://content/tracks/texas/prairie_ground.gdshader")
const HALF_WIDTH := 3.2
const SHOULDER := 1.8
const ROAD_Y := -.13
const GRAVEL_Y := -.14
const ROUTE := [
	Vector2(775, 62), Vector2(815, 30), Vector2(850, 17), Vector2(975, 17),
	Vector2(1002, 20), Vector2(1027, 31), Vector2(1377, 31), Vector2(1404, 23),
	Vector2(1423, 17), Vector2(1445, 17), Vector2(1505, 66),
]
# Station, offset from the lane, and angle relative to the access road.
const PARKING := [
	Vector3(876, -6.0, -7), Vector3(885, -6.1, 176),
	Vector3(991, -6.0, 7), Vector3(1001, -6.1, -4),
	Vector3(1429, -6.1, 168),
]
const PAINT := ["e0d9c6", "526e83", "a24b39", "667160", "d9dce1"]
var _road: Array
var _lap: float

func build(road: Array, wall: Array, lap_length: float) -> void:
	_road = road
	_lap = lap_length
	var asphalt := _surface(3, "64645d", "79766b")
	var gravel := _surface(4, "a09277", "c0ae8e")
	var start := ROUTE[0].x
	var end := ROUTE[-1].x
	for station in range(int(start), int(end), 2):
		var next := minf(station + 2.0, end)
		var a := _frame(station)
		var b := _frame(next)
		var width_a := _inside_shoulder(station)
		var width_b := _inside_shoulder(next)
		if station < start + 12.0 or station >= end - 12.0:
			# Gravel continues past the asphalt at both access points.
			_strip(gravel, a, b, -width_a, -width_b, HALF_WIDTH + SHOULDER, HALF_WIDTH + SHOULDER, GRAVEL_Y)
		else:
			_strip(asphalt, a, b, -HALF_WIDTH, -HALF_WIDTH, HALF_WIDTH, HALF_WIDTH, ROAD_Y)
			_strip(gravel, a, b, -width_a, -width_b, -HALF_WIDTH, -HALF_WIDTH, GRAVEL_Y)
			_strip(gravel, a, b, HALF_WIDTH, HALF_WIDTH, HALF_WIDTH + SHOULDER, HALF_WIDTH + SHOULDER, GRAVEL_Y)
	_add_surface("AccessRoad", asphalt)
	_add_surface("GravelShoulders", gravel)
	_build_verge(wall)
	for slot in PARKING.size():
		_park_vehicle(slot)

func _build_verge(wall: Array) -> void:
	# Visually support the elevated barrier where it borders the service area.
	var material := ShaderMaterial.new()
	material.shader = PRAIRIE
	material.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(material)
	var stations_per_metre := (wall.size() - 1) / _lap
	var first := floori(650.0 * stations_per_metre)
	var last := ceili(1590.0 * stations_per_metre)
	var tops := PackedVector3Array()
	var toes := PackedVector3Array()
	for i in range(first, last + 1):
		var outside := _point(wall[i][0])
		var inside := _point(wall[i][1])
		var outward := ((outside - inside) * Vector3(1, 0, 1)).normalized()
		tops.append(outside - outward * .12 + Vector3.UP * .07)
		var toe := outside + outward * 6.0
		toe.y = -.22
		toes.append(toe)
	for i in range(tops.size() - 1):
		for p in [tops[i], tops[i + 1], toes[i + 1], tops[i], toes[i + 1], toes[i]]:
			builder.add_vertex(p)
	builder.generate_normals()
	_add_surface("BackstretchVerge", builder)

func _center(station: float) -> Vector3:
	var row := station / _lap * (_road.size() - 1)
	var i := int(row)
	var outer := _point(_road[i][0]).lerp(_point(_road[i + 1][0]), row - i)
	var inner := _point(_road[i][-1]).lerp(_point(_road[i + 1][-1]), row - i)
	var outward := ((outer - inner) * Vector3(1, 0, 1)).normalized()
	for index in range(1, ROUTE.size()):
		var next: Vector2 = ROUTE[index]
		if station <= next.x or index == ROUTE.size() - 1:
			var previous: Vector2 = ROUTE[index - 1]
			var blend := smoothstep(previous.x, next.x, station)
			outer += outward * lerpf(previous.y, next.y, blend)
			break
	outer.y = 0.0
	return outer

func _frame(station: float) -> Transform3D:
	var forward := (_center(station + 1.0) - _center(station - 1.0)).normalized()
	return Transform3D(Basis.looking_at(forward), _center(station))

func _inside_shoulder(station: float) -> float:
	var turnout := 0.0
	for slot in PARKING:
		turnout = maxf(turnout, 1.0 - smoothstep(4.0, 16.0, absf(station - slot.x)))
	return HALF_WIDTH + SHOULDER + 3.5 * turnout

func inner_shoulder_edge(station: float) -> Vector3:
	return _frame(station) * Vector3(-_inside_shoulder(station), GRAVEL_Y, 0)

func _strip(surface: SurfaceTool, a: Transform3D, b: Transform3D, start_inner: float,
		end_inner: float, start_outer: float, end_outer: float, height: float) -> void:
	var points := [
		a * Vector3(start_inner, height, 0), b * Vector3(end_inner, height, 0),
		b * Vector3(end_outer, height, 0), a * Vector3(start_outer, height, 0),
	]
	for index in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = points[index]
		surface.set_normal(Vector3.UP)
		surface.set_uv(Vector2(p.x, p.z))
		surface.add_vertex(p)

func _surface(kind: int, base: String, secondary: String) -> SurfaceTool:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	material.set_shader_parameter("surface_kind", kind)
	material.set_shader_parameter("base_color", Color(base))
	material.set_shader_parameter("secondary_color", Color(secondary))
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(material)
	return builder

func _add_surface(label: String, builder: SurfaceTool) -> void:
	var surface := MeshInstance3D.new()
	surface.name = label
	surface.mesh = builder.commit()
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

func _park_vehicle(index: int) -> void:
	var slot: Vector3 = PARKING[index]
	var model := (SEDAN if index in [1, 3] else PICKUP).instantiate() as Node3D
	var frame := _frame(slot.x)
	model.name = "ParkedVehicle%d" % (index + 1)
	model.transform = frame * Transform3D(Basis(Vector3.UP, deg_to_rad(slot.z)), Vector3(slot.y, GRAVEL_Y, 0))
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.name.begins_with("Beacon") or "legend" in str(mesh.name).to_lower():
			mesh.hide()
			continue
		for surface in mesh.mesh.get_surface_count():
			var paint := mesh.get_active_material(surface) as StandardMaterial3D
			if paint and paint.resource_name in ["Fleet white", "Safety vermilion", "Porcelain white", "Speedway vermilion"]:
				var finish := paint.duplicate() as StandardMaterial3D
				finish.albedo_color = Color(PAINT[index])
				mesh.set_surface_override_material(surface, finish)
	add_child(model)

func _point(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])
