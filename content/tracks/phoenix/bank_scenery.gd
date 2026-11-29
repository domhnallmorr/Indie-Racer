@tool
extends RefCounted

# Both bank meshes use the same diagonal from the near-left to far-right corner.
static func populate(bank: MeshInstance3D, rows: Array, last_row: int, lateral_step: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var shrub := QuadMesh.new()
	shrub.size = Vector2(1.45, 1.0)
	shrub.center_offset.y = 0.48
	var foliage := ShaderMaterial.new()
	foliage.shader = preload("res://content/tracks/phoenix/desert_scrub.gdshader")
	foliage.set_shader_parameter("scrub_atlas", preload("res://content/tracks/phoenix/desert_scrub.svg"))
	shrub.material = foliage

	var stone := SphereMesh.new()
	stone.radial_segments = 7
	stone.rings = 3
	stone.radius = 0.85
	stone.height = 1.1
	var mineral := StandardMaterial3D.new()
	mineral.albedo_texture = preload("res://content/tracks/phoenix/textures/rock_face_03_diffuse.jpg")
	mineral.uv1_triplanar = true
	mineral.roughness = 1.0
	stone.material = mineral

	for mesh: Mesh in [shrub, stone]:
		var is_shrub := mesh == shrub
		var count := roundi(last_row * (0.32 if is_shrub else 0.065))
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = count
		for i in range(count):
			var station := lerpf(8.0, last_row, (i + rng.randf()) / count)
			# Keep the planting below the grandstand crest and clear of the signposts at 11 m.
			var distance := rng.randf_range(6.8, 8.8) if rng.randf() < 0.4 else rng.randf_range(14.2, 17.2)
			var column := (distance - 3.0) / lateral_step
			var r := floori(station)
			var c := floori(column)
			var u := station - r
			var v := column - c
			var middle: Vector3 = rows[r+1][c] if u > v else rows[r][c+1]
			var base: Vector3 = rows[r][c] * (1.0 - maxf(u,v)) + middle * absf(u-v) + rows[r+1][c+1] * minf(u,v)
			var size := rng.randf_range(0.65, 1.22)
			var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled_local(Vector3(size*1.25, size*rng.randf_range(0.75,1.0), size))
			batch.set_instance_transform(i, Transform3D(basis, base))
		var group := MultiMeshInstance3D.new()
		group.name = "DesertScrub" if is_shrub else "EmbeddedRocks"
		group.multimesh = batch
		bank.add_child(group)
