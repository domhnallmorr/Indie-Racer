@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
const TRACK_DIRECTORY := "res://content/tracks/chicagoland/"
const SurfaceMaterials = preload("res://content/tracks/kansas/surface_materials.gd")
const EVENT_PAINT := preload("res://content/tracks/chicagoland/event_paint.svg")
const STRIP_TRIANGLES := [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0),
	Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]

var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 1100.0
var _environment_host: WorldEnvironment
var _previous_environment: Environment
var _track_environment: Environment
var _sun: DirectionalLight3D
var _previous_sun_energy := 1.2
var _pit_grass: ShaderMaterial
var _road_material: ShaderMaterial
var _apron_material: ShaderMaterial
var _pit_asphalt: ShaderMaterial
var _pit_concrete: ShaderMaterial
var _outer_wall_material: ShaderMaterial
var _pit_wall_material: ShaderMaterial
var _road_samples: Array
var _groove_points: Array
var _lap_length: float
var _pit_wall_distance := 0.0
var _session: Node
var _timing: Node
var _starter: Node3D
var _green_seconds := 0.0

func _ready() -> void:
	set_process(false)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TRACK_DIRECTORY + "geometry.json"))
	_prepare_materials()
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/chicagoland/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	_pit_wall_distance = 0.0
	for strip in data.strips:
		_build_strip(strip)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grounds := ShaderMaterial.new()
	grounds.shader = preload("res://content/tracks/chicagoland/grounds.gdshader")
	grounds.set_shader_parameter("turf_detail",Surfaces.GRASS)
	grounds.set_shader_parameter("infield_layout", preload("res://content/tracks/chicagoland/infield_layout.svg"))
	ground.material_override = grounds
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	var scenery := preload("res://content/tracks/chicagoland/scenery.gd").new()
	scenery.name = "Scenery"
	add_child(scenery)
	scenery.build(data)
	_apply_environment()
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/chicagoland/session.json"))
	var pit_stations := preload("res://content/tracks/kansas/pit_stations.gd").new()
	pit_stations.name = "PitStations"
	add_child(pit_stations)
	pit_stations.build(session.pit_boxes, data.strips)

func configure_session_lighting(session: Node, timing: Node) -> void:
	if session.session_type != session.SessionType.RACE: return
	_session = session
	_timing = timing
	$Scenery/ScoringPylon.configure_race(session,timing)
	# Attach after static batching so the starter's arm and flag remain movable.
	var stand = $Scenery/StartFinish/Flagstand
	_starter = preload("res://content/tracks/indianapolis/starter.gd").new()
	_starter.name = "Officials"
	_starter.position = Vector3(0,stand.DECK,2.38)
	stand.add_child(_starter)
	session.green_flag.connect(_green_flag)
	session.checkered_flag.connect(_refresh_flag)
	_bind_race_control.call_deferred()
	_refresh_flag()
	set_process(true)

func _bind_race_control() -> void:
	if not is_inside_tree() or _session.race_control == null: return
	_session.race_control.green_flag.connect(_green_flag)
	_session.race_control.yellow_out.connect(_refresh_flag)
	_session.race_control.yellow_out_debris.connect(_refresh_flag)

func _green_flag() -> void:
	_green_seconds = 6.0
	_refresh_flag()

func _process(delta: float) -> void:
	_green_seconds = maxf(0,_green_seconds-delta)
	_refresh_flag()

func _refresh_flag() -> void:
	var flag := ""
	if _session.status in [_session.Status.COOLDOWN,_session.Status.FINISHED]:
		flag = "checkered"
	elif _session.status == _session.Status.FORMATION or (_session.race_control != null and _session.race_control.active()):
		flag = "yellow"
	elif _green_seconds > 0.0:
		flag = "green"
	elif _session.status == _session.Status.RUNNING:
		for entry in _timing.entries:
			if entry.laps == _session.race_laps-1:
				flag = "white"
				break
	if _starter.flag != flag: _starter.set_flag(flag)

func _apply_environment() -> void:
	_environment_host = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _environment_host != null:
		_previous_environment = _environment_host.environment
		_track_environment = _previous_environment.duplicate() if _previous_environment != null else Environment.new()
	else:
		_environment_host = WorldEnvironment.new()
		_environment_host.name = "ChicagolandEnvironment"
		add_child(_environment_host)
		_track_environment = Environment.new()
		_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_track_environment.ambient_light_color = Color(0.8,0.86,1.0)
		_track_environment.ambient_light_energy = 0.65
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://content/tracks/chicagoland/chicagoland_sky.gdshader")
	var chicagoland_sky := Sky.new()
	chicagoland_sky.sky_material = sky_material
	_track_environment.background_mode = Environment.BG_SKY
	_track_environment.sky = chicagoland_sky
	_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_track_environment.ambient_light_color = Color(0.82,0.83,0.80)
	_track_environment.ambient_light_energy = 0.42
	_environment_host.environment = _track_environment
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if _sun != null:
		_previous_sun_energy = _sun.light_energy
		_sun.light_energy = 0.85

func _exit_tree() -> void:
	# Restore the host when changing tracks; never mutate the shared sky resource.
	if is_instance_valid(_environment_host) and _environment_host.get_parent() != self:
		if _environment_host.environment == _track_environment:
			_environment_host.environment = _previous_environment
	if is_instance_valid(_sun):
		_sun.light_energy = _previous_sun_energy

func _prepare_materials() -> void:
	_road_samples = JSON.parse_string(FileAccess.get_file_as_string(TRACK_DIRECTORY + "banking.json")).samples
	_groove_points = JSON.parse_string(FileAccess.get_file_as_string(TRACK_DIRECTORY + "ai/race_line.json")).points
	_lap_length = JSON.parse_string(FileAccess.get_file_as_string(TRACK_DIRECTORY + "manifest.json")).length_m
	_road_material = ShaderMaterial.new()
	_road_material.shader = preload("res://content/tracks/chicagoland/asphalt.gdshader")
	_road_material.set_shader_parameter("asphalt_texture", SurfaceMaterials.ASPHALT)
	_road_material.set_shader_parameter("lap_length", _lap_length)
	_apron_material = SurfaceMaterials.paving(false, false, 1.19)
	_pit_asphalt = SurfaceMaterials.paving(false, false, 1.04)
	_pit_concrete = SurfaceMaterials.paving(false, true, 0.62)
	_pit_grass = ShaderMaterial.new()
	_pit_grass.shader = preload("res://content/tracks/chicagoland/grounds.gdshader")
	_pit_grass.set_shader_parameter("turf_detail",Surfaces.GRASS)
	_pit_grass.set_shader_parameter("use_infield_layout", false)
	_pit_grass.set_shader_parameter("event_paint",EVENT_PAINT)
	_outer_wall_material = _wall_material(Color("c6c0b1"), _lap_length)
	_outer_wall_material.set_shader_parameter("event_paint",EVENT_PAINT)
	_pit_wall_material = _wall_material(Color("b8b7ab"), 0.0)

func _wall_material(tint: Color, lap_length: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/chicagoland/concrete_wall.gdshader")
	material.set_shader_parameter("concrete_texture", SurfaceMaterials.CONCRETE)
	material.set_shader_parameter("concrete_tint", tint)
	material.set_shader_parameter("lap_length", lap_length)
	return material

func _strip_material(data: Dictionary) -> Material:
	match data.name:
		"RacingSurface": return _road_material
		"OuterWall": return _outer_wall_material
		"Apron": return _apron_material
	var strip_name: String = data.name
	if strip_name.begins_with("PitWall"):
		return _pit_wall_material
	if strip_name.begins_with("PitSurface_"):
		match data.colour:
			"#535451": return _pit_asphalt
			"#a3a398": return _pit_concrete
			"#647b43": return _pit_grass
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(data.colour)
	material.roughness = 0.95
	material.metallic_specular = 0.10
	if data.get("double_sided", false):
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _road_row_uvs(row: Array, station: float, banking: float) -> PackedVector4Array:
	var inner := _v(row[-1])
	var across := ((_v(row[0]) - inner) * Vector3(1, 0, 1)).normalized()
	var sample := station / _lap_length * (_groove_points.size() - 1)
	var i := mini(int(sample), _groove_points.size() - 2)
	var groove := _v(_groove_points[i]).lerp(_v(_groove_points[i + 1]), sample - i)
	var groove_offset := (groove - inner).dot(across)
	var uvs := PackedVector4Array()
	for point in row:
		uvs.append(Vector4(station, (_v(point) - inner).dot(across), groove_offset, banking))
	return uvs

func _strip_uvs(rows: Array, strip_name: String) -> Array[PackedVector4Array]:
	var uvs: Array[PackedVector4Array] = []
	for i in range(rows.size()):
		var row: Array = rows[i]
		if strip_name == "RacingSurface":
			var sample: Dictionary = _road_samples[i % _road_samples.size()]
			var station := float(sample.distance_m) if i < _road_samples.size() else _lap_length
			uvs.append(_road_row_uvs(row, station, float(sample.banking_deg)))
			continue
		var row_uvs := PackedVector4Array()
		if strip_name == "OuterWall":
			var station := float(_road_samples[i].distance_m) if i < _road_samples.size() else _lap_length
			for point in row:
				row_uvs.append(Vector4(station, float(point[1]) - float(row[1][1]), 0, 0))
		elif strip_name.begins_with("PitWall_"):
			if i > 0:
				_pit_wall_distance += _v(row[0]).distance_to(_v(rows[i - 1][0]))
			for point in row:
				row_uvs.append(Vector4(_pit_wall_distance, float(point[1]) - float(row[0][1]), 0, 0))
		else:
			for point in row:
				row_uvs.append(Vector4(point[0], point[2], 0, 0))
		uvs.append(row_uvs)
	return uvs

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var strip_name: String = data.name
	var is_wall := strip_name == "OuterWall" or strip_name.begins_with("PitWall")
	var uvs := _strip_uvs(rows, strip_name)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(_strip_material(data))
	var wall_profile := Surfaces.wall_profile(rows,_outer_wall_material) if data.name == "OuterWall" else PackedVector2Array()
	for i in range(rows.size()-1):
		for j in range(rows[i].size()-1):
			for corner: Vector2i in STRIP_TRIANGLES:
				var row := i + corner.x
				var column := j + corner.y
				var uv := uvs[row][column]
				# Wall caps and horizontal tops use concrete grain without face weathering.
				var face_uv := uv.y
				if is_wall and (strip_name.begins_with("PitWallCap") or
						j % 2 == (0 if strip_name == "OuterWall" else 1)):
					face_uv = -1.0
				builder.set_uv(Vector2(uv.x, face_uv))
				if strip_name == "RacingSurface":
					builder.set_uv2(Vector2(uv.z, uv.w))
				elif strip_name == "OuterWall":
					builder.set_uv2(wall_profile[row] if j == 1 else Vector2.ZERO)
				builder.add_vertex(_v(rows[row][column]))
	builder.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = strip_name
	instance.mesh = builder.commit()
	# Coplanar pavement, paint and service surfaces receive shadows from
	# scenery and cars without contributing shallow-angle self-shadow bands.
	if not is_wall:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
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

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])


