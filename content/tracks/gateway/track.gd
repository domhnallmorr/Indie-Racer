@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
const SurfaceMaterials = preload("res://content/tracks/kansas/surface_materials.gd")
const GatewayPaving = preload("res://content/tracks/gateway/pavement.gdshader")
const GatewayWall = preload("res://content/tracks/gateway/concrete_wall.gdshader")
const GatewayScenery = preload("res://content/tracks/gateway/scenery.gd")
const RACE_REFERENCE_LAP_SECONDS := 31.0
const STRIP_TRIANGLES := [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0),
	Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]

var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 950.0
var _environment_host: WorldEnvironment
var _previous_environment: Environment
var _track_environment: Environment
var _sky_material: ShaderMaterial
var _sun: DirectionalLight3D
var _previous_sun_energy := 1.2
var _previous_sun_colour := Color.WHITE
var _scenery: GatewayScenery
var _road_material: ShaderMaterial
var _pit_material: ShaderMaterial
var _service_material: ShaderMaterial
var _pit_grass_material: ShaderMaterial
var _outer_wall_material: ShaderMaterial
var _pit_wall_material: ShaderMaterial
var _road_stations := PackedFloat32Array()
var _groove_points: Array
var _paint_materials: Dictionary[String, StandardMaterial3D] = {}
var _pit_visual_builders: Dictionary[Material, Dictionary] = {}
var _lighting_session: Node
var _lap_timing: Node
var _last_night := 0.0

func _ready() -> void:
	set_process(false)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/gateway/geometry.json"))
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/gateway/session.json"))
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/gateway/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	_scenery = GatewayScenery.new()
	_scenery.name = "Scenery"
	add_child(_scenery)
	_scenery.build(data, session.pit_boxes)
	_prepare_strip_materials()
	for strip in data.strips:
		_build_strip(strip)
	_commit_pit_visuals()
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	var grounds := ShaderMaterial.new()
	grounds.shader = preload("res://content/tracks/gateway/grounds.gdshader")
	grounds.set_shader_parameter("turf_detail",Surfaces.GRASS)
	grounds.set_shader_parameter("infield_layout", preload("res://content/tracks/gateway/infield_layout.svg"))
	ground.material_override = grounds
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	_apply_environment()
	var pit_stations := preload("res://content/tracks/gateway/pit_stations.gd").new()
	pit_stations.name = "PitStations"
	add_child(pit_stations)
	pit_stations.configure(session.pit_boxes, data.strips)
	for box in session.pit_boxes:
		var label := Label3D.new()
		label.text = str(session.pit_boxes.find(box)+1)
		label.position = _v(box.position)+Vector3.UP*.04
		label.rotation_degrees = Vector3(-90,float(box.heading_deg),0)
		label.pixel_size = .045
		add_child(label)

func configure_session_lighting(session: Node, timing: Node) -> void:
	if session.session_type != session.SessionType.RACE:
		return
	_lighting_session = session
	_lap_timing = timing
	_scenery.show_race_crowd()
	session.finished.connect(_finish_lighting)
	set_process(true)

func _process(_delta: float) -> void:
	if _lighting_session.status != _lighting_session.Status.RUNNING:
		return
	var duration := RACE_REFERENCE_LAP_SECONDS * maxi(1, _lighting_session.race_laps)
	var night := smoothstep(0.35, 0.88, _lap_timing.clock / duration)
	if night >= 1.0:
		_finish_lighting()
	elif night >= _last_night + 0.01:
		_apply_race_light(night)

func _finish_lighting() -> void:
	_apply_race_light(1.0)
	set_process(false)

func _apply_race_light(night: float) -> void:
	_last_night = night
	var lamps := smoothstep(0.18, 0.85, night)
	_sky_material.set_shader_parameter("night", night)
	_track_environment.ambient_light_color = Color(0.82, 0.83, 0.80).lerp(Color("a7b9d6"), night)
	_track_environment.ambient_light_energy = lerpf(0.42, 0.26, night)
	if is_instance_valid(_sun):
		var warmth := sin(night * PI) * 0.43
		_sun.light_color = _previous_sun_colour.lerp(Color("ffc98c"), warmth)
		_sun.light_energy = lerpf(0.85, 0.0, night)
	_scenery.set_race_light(lamps)
	for material in [_road_material, _pit_material, _service_material, _outer_wall_material, _pit_wall_material]:
		material.set_shader_parameter("floodlight_intensity", lamps)
	for material in _paint_materials.values():
		material.emission_energy_multiplier = 0.18 * lamps

func _apply_environment() -> void:
	_environment_host = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _environment_host != null:
		_previous_environment = _environment_host.environment
		_track_environment = _previous_environment.duplicate() if _previous_environment != null else Environment.new()
	else:
		_environment_host = WorldEnvironment.new()
		_environment_host.name = "GatewayEnvironment"
		add_child(_environment_host)
		_track_environment = Environment.new()
		_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_track_environment.ambient_light_color = Color(0.8,0.86,1.0)
		_track_environment.ambient_light_energy = 0.65
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = preload("res://content/tracks/gateway/gateway_sky.gdshader")
	_sky_material.set_shader_parameter("night", 0.0)
	var gateway_sky := Sky.new()
	gateway_sky.sky_material = _sky_material
	_track_environment.background_mode = Environment.BG_SKY
	_track_environment.sky = gateway_sky
	_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_track_environment.ambient_light_color = Color(0.82,0.83,0.80)
	_track_environment.ambient_light_energy = 0.42
	_environment_host.environment = _track_environment
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if _sun != null:
		_previous_sun_energy = _sun.light_energy
		_previous_sun_colour = _sun.light_color
		_sun.light_energy = 0.85

func _exit_tree() -> void:
	# Restore the host when changing tracks; never mutate the shared sky resource.
	if is_instance_valid(_environment_host) and _environment_host.get_parent() != self:
		if _environment_host.environment == _track_environment:
			_environment_host.environment = _previous_environment
	if is_instance_valid(_sun):
		_sun.light_energy = _previous_sun_energy
		_sun.light_color = _previous_sun_colour

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _prepare_strip_materials() -> void:
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/gateway/banking.json"))
	var groove: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/gateway/ai/race_line.json"))
	_groove_points = groove.points
	for sample in banking.samples:
		_road_stations.append(sample.distance_m)
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/gateway/ai/reference_paths.json"))
	_road_stations.append(paths.reference_length_m)
	_road_material = _paving_material(1.0, true)
	_road_material.set_shader_parameter("lap_length", _road_stations[-1])
	_pit_material = _paving_material(0.94)
	_service_material = _paving_material(0.82, false, true)
	_pit_grass_material = ShaderMaterial.new()
	_pit_grass_material.shader = preload("res://content/tracks/gateway/grounds.gdshader")
	_pit_grass_material.set_shader_parameter("turf_detail",Surfaces.GRASS)
	_pit_grass_material.set_shader_parameter("use_infield_layout", false)
	_outer_wall_material = _wall_material(Color("d6cec0"), _road_stations[-1])
	_pit_wall_material = _wall_material(Color("c6c5ba"), 0.0)

func _paving_material(brightness: float, racing := false, concrete := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GatewayPaving
	material.set_shader_parameter("asphalt_texture", SurfaceMaterials.ASPHALT)
	material.set_shader_parameter("concrete_texture", SurfaceMaterials.CONCRETE)
	material.set_shader_parameter("racing_surface", racing)
	material.set_shader_parameter("concrete_surface", concrete)
	material.set_shader_parameter("brightness", brightness)
	return material

func _wall_material(colour: Color, lap_length: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GatewayWall
	material.set_shader_parameter("concrete_texture", SurfaceMaterials.CONCRETE)
	material.set_shader_parameter("concrete_tint", colour)
	material.set_shader_parameter("lap_length", lap_length)
	return material

func _strip_material(data: Dictionary) -> Material:
	match data.name:
		"RacingSurface": return _road_material
		"OuterWall": return _outer_wall_material
		"Apron", "PitRoad": return _pit_material
	var strip_name: String = data.name
	if strip_name.begins_with("PitSurface_"):
		match data.colour:
			"#535451": return _pit_material
			"#a3a398": return _service_material
			"#647b43": return _pit_grass_material
	if strip_name.begins_with("PitWall"):
		return _pit_wall_material
	if data.colour in ["#eee6cd", "#d8bd60"]:
		var colour: String = data.colour
		var double_sided: bool = data.get("double_sided", false)
		var key := colour + ("_double" if double_sided else "")
		if not _paint_materials.has(key):
			var paint := _material(colour)
			if double_sided:
				paint.cull_mode = BaseMaterial3D.CULL_DISABLED
			paint.emission_enabled = true
			paint.emission = paint.albedo_color
			paint.emission_energy_multiplier = 0.0
			_paint_materials[key] = paint
		return _paint_materials[key]
	var material := _material(data.colour)
	if data.get("double_sided", false):
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _track_uvs(rows: Array, road: bool) -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	for i in range(rows.size()):
		var row: Array = rows[i]
		var station := _road_stations[i]
		var row_uvs := PackedVector3Array()
		if road:
			# The imported groove is resampled at even stations along the same lap.
			var sample := station / _road_stations[-1] * (_groove_points.size() - 1)
			var index := mini(int(sample), _groove_points.size() - 2)
			var groove := _v(_groove_points[index]).lerp(_v(_groove_points[index + 1]), sample - index)
			var inner := _v(row[-1])
			var cross_track := ((_v(row[0]) - inner) * Vector3(1, 0, 1)).normalized()
			var groove_offset := (groove - inner).dot(cross_track)
			for point in row:
				row_uvs.append(Vector3(station, (_v(point) - inner).dot(cross_track), groove_offset))
		else:
			for point in row:
				row_uvs.append(Vector3(station, float(point[1]) - float(row[1][1]), 0.0))
		result.append(row_uvs)
	return result

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := _strip_material(data)
	builder.set_material(mat)
	var track_uvs: Array[PackedVector3Array] = []
	if mat == _road_material or mat == _outer_wall_material:
		track_uvs = _track_uvs(rows, mat == _road_material)
	var light_coverage: Array[PackedColorArray] = []
	if mat is ShaderMaterial and mat != _pit_grass_material:
		for row in rows:
			var colours := PackedColorArray()
			for point in row:
				colours.append(_scenery.floodlights.coverage(_v(point)))
			light_coverage.append(colours)
	for i in range(rows.size()-1):
		for j in range(rows[i].size()-1):
			for corner: Vector2i in STRIP_TRIANGLES:
				var row := i + corner.x
				var column := j + corner.y
				var p := _v(rows[row][column])
				var uv := Vector3(p.x, p.z, 0.0) if track_uvs.is_empty() else track_uvs[row][column]
				builder.set_uv(Vector2(uv.x, uv.y))
				if mat == _road_material:
					builder.set_uv2(Vector2(uv.z, 0.0))
				if not light_coverage.is_empty():
					builder.set_color(light_coverage[row][column])
				builder.add_vertex(p)
	builder.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = data.name
	instance.mesh = builder.commit()
	add_child(instance)
	if mat in [_pit_material, _service_material, _pit_grass_material, _pit_wall_material]:
		_batch_pit_visual(instance, mat)
	if data.collision and not Engine.is_editor_hint():
		instance.create_trimesh_collision()
		if data.name in ["RacingSurface","Apron"] or data.get("drivable",false):
			# This mesh contains only the road skin; barriers are separate bodies.
			# Vehicle contact handling can verify spurious lateral triangle-edge
			# normals against the walkable face before applying a wall impulse.
			instance.get_child(0).set_meta("drivable_surface",true)
		if str(data.name).begins_with("PitWall"):
			instance.get_child(0).set_meta("pit_wall",true)
		if data.get("double_sided",false):
			var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
			shape.backface_collision = true

func _batch_pit_visual(instance: MeshInstance3D, material: Material) -> void:
	# Keep each original collision strip. Combine the shaders' visible meshes
	# by location because the general-purpose batcher skips shader materials.
	var center := instance.mesh.get_aabb().get_center()
	var chunk := Vector2i(floori(center.x / 110.0), floori(center.z / 110.0))
	var builders: Dictionary = _pit_visual_builders.get_or_add(material, {})
	if not builders.has(chunk):
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(material)
		builders[chunk] = builder
	builders[chunk].append_from(instance.mesh, 0, Transform3D.IDENTITY)
	instance.layers = 0

func _commit_pit_visuals() -> void:
	var group := Node3D.new()
	group.name = "PitSurfaceVisuals"
	add_child(group)
	for builders in _pit_visual_builders.values():
		for builder: SurfaceTool in builders.values():
			var batch := MeshInstance3D.new()
			batch.mesh = builder.commit()
			group.add_child(batch)
	_pit_visual_builders.clear()

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])


