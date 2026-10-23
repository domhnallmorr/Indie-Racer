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
var shrub_count := 1000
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
	var terrain := MeshInstance3D.new()
	terrain.name = "RockySlope"
	terrain.mesh = surface.commit()
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/phoenix/hill_ground.gdshader")
	terrain.material_override = material
	add_child(terrain)
	# Scenery uses deterministic instancing; no per-frame shrub scripts.
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed
	_scatter("DesertScrub", _scrub_mesh(), shrub_count, rng, true)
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
		crest = hill_height + 1.8 * sin(p.x * 0.014) + _noise.get_noise_2d(p.x, p.y) * 4.0
	return -0.28 + envelope * crest

func _scrub_mesh() -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clump := SphereMesh.new()
	clump.radial_segments = 7
	clump.rings = 4
	clump.radius = 0.6
	clump.height = 1.1
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, clump.get_mesh_arrays())
	for offset in [Vector3(-0.35, 0.45, 0), Vector3(0.3, 0.5, 0.1), Vector3(0, 0.8, -0.2)]:
		builder.append_from(mesh, 0, Transform3D(Basis.IDENTITY, offset))
	return builder.commit()

func _scatter(title: String, mesh: Mesh, count: int, rng: RandomNumberGenerator, shrub: bool) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.mesh = mesh
	instances.instance_count = count
	for i in range(count):
		var p := Vector2(rng.randf_range(-hill_width, hill_width), rng.randf_range(-hill_depth, hill_depth))
		while _height(p) < 2.0:
			p = Vector2(rng.randf_range(-hill_width, hill_width), rng.randf_range(-hill_depth, hill_depth))
		var size := rng.randf_range(0.8, 2.3) if shrub else rng.randf_range(0.35, 1.25)
		var rotation := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(size, size * rng.randf_range(0.7, 1.3), size))
		instances.set_instance_transform(i, Transform3D(rotation, _terrain_point(p) - Vector3.UP * 0.1))
		var colour := Color("505137").lerp(Color("77734d"), rng.randf()) if shrub else Color("8f8066").lerp(Color("b1a18a"), rng.randf())
		instances.set_instance_color(i, colour)
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = instances
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	node.material_override = material
	add_child(node)
