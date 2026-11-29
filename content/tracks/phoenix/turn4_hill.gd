@tool
extends Node3D
## Nearby terrain inspired by the supplied Turn 3/4 view. Authored dimensions,
## not surveyed terrain. Kept outside the wall and the Turn 4 grandstand.
var hill_width := 220.0
var hill_depth := 155.0
var hill_height := 66.0
var hill_center := Vector3(-435, 0, 235)
var hill_basis := Basis(Vector3(0.6, 0, 0.8), Vector3.UP, Vector3(-0.8, 0, 0.6))
var broad_ridge := false
var terrain_seed := 4401
var shrub_count := 680
var far_end_extension := Vector2.ZERO
var _noise := FastNoiseLite.new()

func build() -> void:
	position = hill_center
	basis = hill_basis
	_noise.seed = terrain_seed
	_noise.frequency = 0.025
	_noise.fractal_octaves = 4
	_noise.fractal_gain = 0.48
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_x := ceili(hill_width / 4.0)
	var half_z := ceili(hill_depth / 4.0)
	for x in range(half_x * 2):
		for z in range(half_z * 2):
			var a := Vector2((x - half_x) * 4.0, (z - half_z) * 4.0)
			var b := a + Vector2(4, 0)
			var c := a + Vector2(4, 4)
			var d := a + Vector2(0, 4)
			for p in [a, b, c, a, c, d]:
				surface.set_uv(p)
				surface.add_vertex(_terrain_point(p))
	surface.generate_normals()
	surface.generate_tangents()
	var terrain := MeshInstance3D.new()
	terrain.name = "RockySlope"
	terrain.mesh = surface.commit()
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/phoenix/hill_ground.gdshader")
	material.set_shader_parameter("scanned_surface", true)
	material.set_shader_parameter("rock_color", preload("res://content/tracks/phoenix/textures/rock_face_03_diffuse.jpg"))
	material.set_shader_parameter("rock_normal", preload("res://content/tracks/phoenix/textures/rock_face_03_nor_gl.jpg"))
	material.set_shader_parameter("gravel_color", preload("res://content/tracks/phoenix/textures/gravel_floor_diffuse.jpg"))
	material.set_shader_parameter("gravel_normal", preload("res://content/tracks/phoenix/textures/gravel_floor_nor_gl.jpg"))
	material.set_shader_parameter("dust_color", preload("res://content/tracks/phoenix/textures/sandy_gravel_diffuse.jpg"))
	material.set_shader_parameter("dust_normal", preload("res://content/tracks/phoenix/textures/sandy_gravel_nor_gl.jpg"))
	terrain.material_override = material
	add_child(terrain)
	# Scenery uses deterministic instancing; no per-frame shrub scripts.
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed
	var card := QuadMesh.new()
	card.size = Vector2(2.7, 2.2)
	card.center_offset.y = card.size.y * 0.5
	_scatter("DesertScrub", card, shrub_count, rng, true)
	var rock := SphereMesh.new()
	rock.radial_segments = 5
	rock.rings = 3
	rock.radius = 1.0
	rock.height = 1.5
	_scatter("ScatteredRocks", rock, 180, rng, false)

func _terrain_point(p: Vector2) -> Vector3:
	# Bend and lengthen only the far end; retain the original near-end outline.
	var weight := smoothstep(0.35, 1.0, -p.x / hill_width)
	var offset := far_end_extension * weight
	return Vector3(p.x + offset.x, _height(p), p.y + offset.y)

func _height(p: Vector2) -> float:
	var radius := Vector2(p.x / hill_width, p.y / hill_depth).length_squared()
	if broad_ridge:
		radius = pow(absf(p.x / hill_width), 4.0) + pow(p.y / hill_depth, 2.0)
	if radius >= 1.0: return -0.28
	var envelope := pow(1.0 - radius, 1.65)
	var crest := hill_height + 5.0 * sin(p.x * 0.025) + _noise.get_noise_2d(p.x, p.y) * 13.0
	if broad_ridge:
		envelope = pow(1.0 - radius, 1.3)
		crest = hill_height + 2.8 * sin(p.x * 0.014) + _noise.get_noise_2d(p.x, p.y) * 8.0
	# Scale Turn 4's shelf heights and drainage relief to the lower backstretch ridge.
	var relief := hill_height / 66.0
	var drainage := absf(_noise.get_noise_2d(p.x * 1.3, p.y * 0.35))
	crest -= relief * 7.0 * (1.0 - smoothstep(0.02, 0.32, drainage))
	var shoulder := envelope * crest / relief + (p.x / hill_width) * 17.6
	crest += relief * (5.0 * smoothstep(22.0, 27.0, shoulder) + 4.0 * smoothstep(42.0, 46.0, shoulder))
	return -0.28 + envelope * crest

func _scatter(title: String, mesh: Mesh, count: int, rng: RandomNumberGenerator, shrub: bool) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.mesh = mesh
	instances.instance_count = count
	for i in range(count):
		var p := Vector2(rng.randf_range(-hill_width, hill_width), rng.randf_range(-hill_depth, hill_depth))
		while _height(p) < 2.0 or (shrub and not _scrub_patch(p)):
			p = Vector2(rng.randf_range(-hill_width, hill_width), rng.randf_range(-hill_depth, hill_depth))
		var size := rng.randf_range(0.8, 2.3) if shrub else rng.randf_range(0.35, 1.25)
		if shrub and not broad_ridge:
			size *= 0.67
		var rotation := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(size, size * rng.randf_range(0.7, 1.3), size))
		var origin := _terrain_point(p) - Vector3.UP * 0.1
		if mesh is QuadMesh:
			# Plant the card on the rendered 4 m triangles, including the steep shelves.
			var cell := (p / 4.0).floor() * 4.0
			var uv := (p - cell) / 4.0
			var corner := Vector2(4, 0) if uv.x > uv.y else Vector2(0, 4)
			origin.y = (1.0 - maxf(uv.x, uv.y)) * _height(cell) + absf(uv.x - uv.y) * _height(cell + corner) + minf(uv.x, uv.y) * _height(cell + Vector2(4, 4)) - 0.04
		instances.set_instance_transform(i, Transform3D(rotation, origin))
		var colour := Color("505137").lerp(Color("77734d"), rng.randf()) if shrub else Color("8f8066").lerp(Color("b1a18a"), rng.randf())
		instances.set_instance_color(i, colour)
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = instances
	if mesh is QuadMesh:
		var sprite := ShaderMaterial.new()
		sprite.shader = preload("res://content/tracks/phoenix/desert_scrub.gdshader")
		sprite.set_shader_parameter("scrub_atlas", preload("res://content/tracks/phoenix/desert_scrub.svg"))
		node.material_override = sprite
		add_child(node)
		return
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	node.material_override = material
	add_child(node)

func _scrub_patch(p: Vector2) -> bool:
	if broad_ridge:
		return _noise.get_noise_2d(p.x * 0.55, p.y * 0.8) > -0.06
	return _noise.get_noise_2d(p.x * 0.85, p.y * 0.55) >= -0.04
