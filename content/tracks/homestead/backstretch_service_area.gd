@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Exterior scenery fitted to the wall samples through the backstretch and both turns.
const Palms = preload("res://content/tracks/homestead/palms.gd")
const GroundSurface = preload("res://content/tracks/homestead/ground_surface.gdshader")
const GateWire = preload("res://content/tracks/mile_oval/grandstands/catchfence.gdshader")
const GROUND_Y := -0.2
const ROAD_HALF_WIDTH := 3.2
const SHOULDER_HALF_WIDTH := 4.5
const APPROACH_LENGTH := 175.0


func build(data: Dictionary) -> void:
	var wall: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall":
			wall = strip.rows
			break
	var samples: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/banking.json")).samples
	var turn_exit := float(data.pit_exit.turn_end_m)
	var turn_entry := float(data.pit_entry.start_m)
	var start := turn_exit - APPROACH_LENGTH
	var end := turn_entry + APPROACH_LENGTH
	var gate_stations := PackedFloat32Array([turn_exit - 80.0, turn_entry + 80.0])
	_ground_material("Paving", Color("6d706a"))
	_ground_material("GravelShoulders", Color("a29a80"))
	_material("GateSteel", "a3adab")
	_material("GateReflectors", "c44b32")
	_material("GateReflectorBacking", "d8d3bb")
	_material("Scrub", "657443")
	_material("Palmettos", "7d8547", true)
	var wire := ShaderMaterial.new()
	wire.shader = GateWire
	_materials["GateMesh"] = wire

	var points := PackedVector3Array()
	var intervals := ceili((end - start) / 4.0)
	for i in range(intervals + 1):
		var station := lerpf(start, end, float(i) / intervals)
		points.append(_road_point(wall, samples, station, turn_exit, turn_entry))
	_road_ribbon("GravelShoulders", points, SHOULDER_HALF_WIDTH, GROUND_Y + .055, true)
	_road_ribbon("Paving", points.slice(6, points.size() - 6), ROAD_HALF_WIDTH, GROUND_Y + .13, false)

	for station in gate_stations:
		var center := _road_point(wall, samples, station, turn_exit, turn_entry)
		var next := _road_point(wall, samples, station + 1.0, turn_exit, turn_entry)
		var across := (next - center).normalized().cross(Vector3.UP)
		_gate(center, across)

	var rng := RandomNumberGenerator.new()
	rng.seed = 52481
	var shrub := _shrub_mesh()
	for i in range(120):
		var station := rng.randf_range(start, end)
		if absf(station - gate_stations[0]) < 15.0 or absf(station - gate_stations[1]) < 15.0:
			continue
		var pose := Palms.wall_pose(wall, samples, station)
		var center := _road_point(wall, samples, station, turn_exit, turn_entry)
		var outward: Vector3 = pose.outward
		_plant_cluster(center + outward * rng.randf_range(12.0, 50.0), outward, shrub, rng)
	# Closer patches stay within the two turns, clear of the existing palm row.
	for turn in [Vector2(turn_exit - 144.0, turn_exit - 12.0), Vector2(turn_entry + 12.0, turn_entry + 144.0)]:
		for i in range(10):
			var station := lerpf(turn.x, turn.y, (i + rng.randf()) / 10.0)
			var pose := Palms.wall_pose(wall, samples, station)
			var outward: Vector3 = pose.outward
			var origin: Vector3 = pose.position + outward * rng.randf_range(8.0, 16.0)
			origin.y = GROUND_Y
			_plant_cluster(origin, outward, shrub, rng, 1.6)
	_finish()
	for mesh_name in ["Paving", "GravelShoulders", "GateMesh"]:
		get_node(mesh_name).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _road_point(wall: Array, samples: Array, station: float, turn_exit: float, turn_entry: float) -> Vector3:
	var pose := Palms.wall_pose(wall, samples, station)
	# Sweep the ends away from the oval as they turn into gravel access tracks.
	var beyond := maxf(turn_exit - station, station - turn_entry)
	var offset := 36.0 + 66.0 * smoothstep(20.0, APPROACH_LENGTH, beyond)
	var position: Vector3 = pose.position + pose.outward * offset
	position.y = GROUND_Y
	return position


func _ground_material(key: String, color: Color) -> void:
	var material := ShaderMaterial.new()
	material.shader = GroundSurface
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("surface_kind", 3)
	_materials[key] = material


func _shrub_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 13
	sphere.rings = 6
	var arrays := sphere.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in range(points.size()):
		var p := points[i]
		points[i] *= 1.0 + .24 * sin(p.x * 21.0 + p.y * 17.0) * cos(p.z * 18.0 - p.y * 11.0)
	arrays[Mesh.ARRAY_VERTEX] = points
	var shrub := ArrayMesh.new()
	shrub.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return shrub


func _plant_cluster(origin: Vector3, outward: Vector3, shrub: ArrayMesh, rng: RandomNumberGenerator, height_scale := 1.0) -> void:
	for lobe in range(rng.randi_range(3, 5)):
		var radius := rng.randf_range(.65, 1.8)
		var height := rng.randf_range(1.15, 3.0) * height_scale
		var position := origin + Vector3(rng.randf_range(-2.0, 2.0), height * .43, rng.randf_range(-2.0, 2.0))
		var size := Vector3(radius * 2.0, height, radius * 1.7)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(size)
		_surface("Scrub").append_from(shrub, 0, Transform3D(basis, position))
	_palmetto(origin - outward * 3.0, rng)


func _road_ribbon(key: String, points: PackedVector3Array, half_width: float, height: float, taper: bool) -> void:
	var previous_left := Vector3.ZERO
	var previous_right := Vector3.ZERO
	var surface := _surface(key)
	for i in range(points.size()):
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var end_distance := mini(i, points.size() - 1 - i)
		var width := lerpf(1.4, half_width, smoothstep(0.0, 5.0, float(end_distance))) if taper else half_width
		var center := Vector3(points[i].x, height, points[i].z)
		var side := tangent.cross(Vector3.UP) * width
		var left := center - side
		var right := center + side
		if i > 0:
			for vertex in [previous_left, left, right, previous_left, right, previous_right]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(vertex)
		previous_left = left
		previous_right = right


func _gate(center: Vector3, across: Vector3) -> void:
	# Two swing leaves and short fixed wings sit across the exterior road.
	var post_offset := SHOULDER_HALF_WIDTH + .2
	for direction in [-1.0, 1.0]:
		var axis := across * float(direction)
		var hinge := center + axis * post_offset
		var latch := center + axis * .13
		var end := hinge + axis * 8.0
		_beam("GateSteel", hinge, hinge + Vector3.UP * 2.65, .22)
		_beam("GateSteel", end, end + Vector3.UP * 2.2, .13)
		_gate_panel(hinge, latch, .36, 2.2, .115)
		_gate_panel(hinge, end, .25, 1.95, .07)
		_beam("GateSteel", hinge + Vector3.UP * .36, latch + Vector3.UP * 2.2, .075)
		var marker := latch + axis * .55 + Vector3.UP * 1.62
		_box("GateReflectorBacking", marker, Vector3(.78, .34, .15), Basis.looking_at(across.cross(Vector3.UP)))
		_box("GateReflectors", marker, Vector3(.66, .22, .17), Basis.looking_at(across.cross(Vector3.UP)))


func _gate_panel(a: Vector3, b: Vector3, bottom: float, top: float, rail_width: float) -> void:
	var vertices := [a + Vector3.UP * bottom, b + Vector3.UP * bottom, a + Vector3.UP * top, b + Vector3.UP * top]
	for edge in [[0, 1], [2, 3], [1, 3]]:
		_beam("GateSteel", vertices[edge[0]], vertices[edge[1]], rail_width)
	var width := a.distance_to(b)
	var uvs := [Vector2.ZERO, Vector2(width, 0), Vector2(0, top - bottom), Vector2(width, top - bottom)]
	var normal := (b - a).normalized().cross(Vector3.UP)
	var mesh := _surface("GateMesh")
	for i in [0, 2, 1, 1, 2, 3]:
		mesh.set_normal(normal)
		mesh.set_uv(uvs[i])
		mesh.add_vertex(vertices[i])


func _palmetto(origin: Vector3, rng: RandomNumberGenerator) -> void:
	var surface := _surface("Palmettos")
	var height := rng.randf_range(.8, 1.6)
	var rotation := rng.randf_range(0.0, TAU)
	for leaf in range(7):
		var angle := rotation + leaf * TAU / 7.0
		var radial := Vector3(cos(angle), 0, sin(angle))
		var side := radial.cross(Vector3.UP)
		var base := origin + Vector3.UP * .16
		var crown := origin + radial * height * .56 + Vector3.UP * height * .67
		for vertex in [base, crown - side * height * .14, crown + side * height * .14]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(vertex)
		for finger in range(5):
			var spread := (finger - 2) / 2.0
			var tip := crown + (radial * .48 + side * spread * .58 + Vector3.UP * (.26 - absf(spread) * .24)) * height
			var finger_base := crown + side * spread * height * .115
			var edge := side * height * .035
			for vertex in [finger_base - edge, tip, finger_base + edge]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(vertex)
