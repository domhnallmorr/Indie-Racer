@tool
extends Node3D
## Paved ground and wall-side slopes for the Texas grandstands.

const SURFACE := preload("res://content/tracks/texas/infield_surface.gdshader")
const GRADE := -.2
const PAVING_Y := -.096
const MAX_SEGMENT_LENGTH := 3.0
var _wall: Array
var _lap: float
var _main_stand: Node3D
var _access_road: Node3D
var _asphalt: SurfaceTool
var _concrete: SurfaceTool

func build(wall: Array, lap_length: float, main_stand: Node3D, backstretch: Node3D,
		access_road: Node3D) -> void:
	_wall = wall
	_lap = lap_length
	_main_stand = main_stand
	_access_road = access_road
	_asphalt = _surface(3, "646762", "77766c")
	_concrete = _surface(2, "aba79d", "b6ad9e")
	_pave_run(main_stand.START - 9.0, main_stand.END + 102.0, _main_profile,
		[_asphalt, _concrete, _asphalt, _asphalt])
	_pave_run(backstretch.START - 2.0, backstretch.END + 1.0, _backstretch_profile,
		[_concrete, _asphalt, _concrete, _concrete])
	_commit("GrandstandAsphalt", _asphalt)
	_commit("GrandstandConcrete", _concrete)

func _main_profile(station: float) -> PackedVector3Array:
	var edge := _wall_frame(station)
	# Follow the exact wall bottom at the bank and the seating bowl at ground level.
	var course_edge := edge.origin - edge.basis.x * .045 + Vector3.UP * .045
	# The Speedway Club terrace is shallower than the rear concourse.
	var rear := lerpf(94.0, 68.0, smoothstep(_main_stand.END, _main_stand.END + 76.0, station))
	var width := lerpf(18.0, 13.0, smoothstep(_main_stand.END, _main_stand.END + 76.0, station))
	return PackedVector3Array([
		course_edge, _main_ground(station, 5.7, PAVING_Y), _main_ground(station, rear, PAVING_Y),
		_main_ground(station, rear + width, PAVING_Y), _main_ground(station, rear + width + .85, GRADE),
	])

func _backstretch_profile(station: float) -> PackedVector3Array:
	var frame := _wall_frame(station)
	frame.origin.y = 0.0
	# The inner edge meets the existing grass bank and the rear reaches the service shoulder.
	var shoulder: Vector3 = _access_road.inner_shoulder_edge(station)
	var slab_edge := Vector3(shoulder.x, PAVING_Y, shoulder.z)
	var bevel_toe := shoulder + frame.basis.x * .25 - Vector3.UP * .025
	return PackedVector3Array([
		frame * Vector3(5.65, PAVING_Y, 0), frame * Vector3(10.0, PAVING_Y, 0),
		frame * Vector3(21.3, PAVING_Y, 0), slab_edge, bevel_toe,
	])

func _main_ground(station: float, lateral: float, height: float) -> Vector3:
	var p: Vector3 = _main_stand._point(station, lateral, 0)
	p.y = height
	return p

func _wall_frame(station: float) -> Transform3D:
	var row := fposmod(station, _lap) / _lap * (_wall.size() - 1)
	var i := mini(int(row), _wall.size() - 2)
	var outer := _point(_wall[i][0]).lerp(_point(_wall[i + 1][0]), row-i)
	var inner := _point(_wall[i][1]).lerp(_point(_wall[i + 1][1]), row-i)
	var outward := ((outer-inner)*Vector3(1,0,1)).normalized()
	return Transform3D(Basis(outward, Vector3.UP, outward.cross(Vector3.UP)), outer)

func _pave_run(start: float, end: float, profile: Callable, spans: Array) -> void:
	var segments := ceili((end-start)/MAX_SEGMENT_LENGTH)
	var first: PackedVector3Array = profile.call(start)
	var previous := first
	for segment in range(1, segments+1):
		var current: PackedVector3Array = profile.call(lerpf(start,end,float(segment)/segments))
		for i in spans.size():
			_quad(spans[i], previous[i], current[i], current[i+1], previous[i+1])
		previous = current
	for cap in [first, previous]:
		for i in spans.size():
			var a: Vector3 = cap[i]
			var b: Vector3 = cap[i+1]
			_quad(spans[i], a, b, Vector3(b.x,GRADE,b.z), Vector3(a.x,GRADE,a.z))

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

func _quad(builder: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Vector3 in [a,b,c,a,c,d]:
		builder.set_uv(Vector2(p.x,p.z))
		builder.add_vertex(p)

func _commit(label: String, builder: SurfaceTool) -> void:
	builder.generate_normals()
	var surface := MeshInstance3D.new()
	surface.name = label
	surface.mesh = builder.commit()
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

func _point(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])
