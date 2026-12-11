@tool
extends Node3D

const BLADE_SHADER := preload("res://content/tracks/homestead/turf_blades.gdshader")
const TILE_SIZE := 24.0
const VERGE_DENSITY := 11.0
const ROADSIDE_DENSITY := 12.0
const EDGE_CLEARANCE := 0.22

var _rng := RandomNumberGenerator.new()
var _tiles: Dictionary = {}
var _enabled := DisplayServer.get_name() != "headless"

func _init() -> void:
	_rng.seed = 20010408

func add_verge(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if not _enabled:
		return
	var width := minf(a.distance_to(d), b.distance_to(c))
	if width <= EDGE_CLEARANCE * 2.0:
		return
	var inset := EDGE_CLEARANCE / width
	var inner_a := a.lerp(d, inset)
	var inner_b := b.lerp(c, inset)
	var inner_c := c.lerp(b, inset)
	var inner_d := d.lerp(a, inset)
	_scatter(inner_a, inner_b, inner_c, false)
	_scatter(inner_a, inner_c, inner_d, false)

func add_roadside(left: PackedVector2Array, right: PackedVector2Array, ground_y: float) -> void:
	if not _enabled:
		return
	# Follow the infield's existing paved edges. The low blades fit below any
	# intersecting service road, paddock pad, or shoreline above the ground.
	var across := PackedVector2Array()
	for i in range(left.size()):
		across.append((left[i] - right[i]).normalized())
	for side: float in [1.0, -1.0]:
		var edge := left if side > 0.0 else right
		var previous_near := Vector3.ZERO
		var previous_far := Vector3.ZERO
		for i in range(edge.size()):
			var near_point := edge[i] + across[i] * (side * 0.36)
			var far_point := edge[i] + across[i] * (side * 6.5)
			var near_root := Vector3(near_point.x, ground_y, near_point.y)
			var far_root := Vector3(far_point.x, ground_y, far_point.y)
			if i > 0:
				_scatter(previous_near, near_root, far_root, true, Vector2(0.0, 1.0))
				_scatter(previous_near, far_root, previous_far, true, Vector2.ONE)
			previous_near = near_root
			previous_far = far_root

func _scatter(a: Vector3, b: Vector3, c: Vector3, low: bool, far_weights := Vector2.ZERO) -> void:
	var area := absf((b - a).cross(c - a).y) * 0.5
	var density := ROADSIDE_DENSITY if low else VERGE_DENSITY
	var count := floori(area * density + _rng.randf())
	for i in range(count):
		var u := _rng.randf()
		var v := _rng.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		if low and _rng.randf() < smoothstep(0.50, 1.0, Vector2(u, v).dot(far_weights)):
			continue
		var root := a + (b - a) * u + (c - a) * v
		var tile := Vector3i(floori(root.x / TILE_SIZE), int(low), floori(root.z / TILE_SIZE))
		if not _tiles.has(tile):
			var roots: Array[Vector3] = []
			_tiles[tile] = roots
		_tiles[tile].append(root)

func build(ground_material: ShaderMaterial, verge_material: ShaderMaterial) -> void:
	if _tiles.is_empty():
		return
	var mesh := _make_blades()
	var verge := _blade_material(verge_material, 64.0)
	var roadside := _blade_material(ground_material, 44.0)
	for tile: Vector3i in _tiles:
		var low := tile.y == 1
		var material := roadside if low else verge
		var origin := Vector3(tile.x * TILE_SIZE, 0.0, tile.z * TILE_SIZE)
		var roots: Array[Vector3] = _tiles[tile]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = roots.size()
		var bottom := roots[0].y
		var top := bottom
		for i in range(roots.size()):
			var width := _rng.randf_range(0.7, 1.25)
			var height := _rng.randf_range(0.40, 0.74) if low else _rng.randf_range(0.62, 1.20)
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(width, height, width))
			batch.set_instance_transform(i, Transform3D(basis, roots[i] - origin))
			bottom = minf(bottom, roots[i].y)
			top = maxf(top, roots[i].y)
		batch.custom_aabb = AABB(Vector3(0.0, bottom, 0.0), Vector3(TILE_SIZE, top - bottom, TILE_SIZE)).grow(0.13)

		var instance := MultiMeshInstance3D.new()
		instance.position = origin
		instance.multimesh = batch
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Chunk culling starts after the last blade in the tile has faded.
		instance.visibility_range_end = float(material.get_shader_parameter("fade_end")) + TILE_SIZE
		add_child(instance)
	_tiles.clear()

func _blade_material(turf: ShaderMaterial, fade_end: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BLADE_SHADER
	material.set_shader_parameter("base_color", turf.get_shader_parameter("base_color"))
	material.set_shader_parameter("secondary_color", turf.get_shader_parameter("secondary_color"))
	material.set_shader_parameter("fade_end", fade_end)
	return material

func _make_blades() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four tapered blades with different bends and heights, in meters.
	for i in range(4):
		var angle := i * TAU / 4.0
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var across := Vector3(-outward.z, 0.0, outward.x)
		var root := outward * (0.007 + 0.003 * i)
		var middle := root + outward * 0.009 + Vector3.UP * 0.033
		var tip := root + outward * (0.022 + 0.006 * i) + Vector3.UP * (0.079 - 0.008 * i)
		var root_left := root - across * 0.009
		var root_right := root + across * 0.009
		var middle_left := middle - across * 0.007
		var middle_right := middle + across * 0.007
		for point in [root_left, root_right, middle_left, middle_left, root_right, middle_right,
				middle_left, middle_right, tip]:
			surface.set_normal(Vector3.UP)
			surface.set_uv(Vector2(0.0, clampf(point.y / tip.y, 0.0, 1.0)))
			surface.add_vertex(point)
	surface.index()
	return surface.commit()
