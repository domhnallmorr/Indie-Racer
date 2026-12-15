@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
const Floodlights = preload("res://content/tracks/nashville/floodlights.gd")
const Scenery = preload("res://content/tracks/nashville/scenery.gd")
const PAVEMENT = preload("res://content/tracks/nashville/pavement.gdshader")
const CONCRETE_TEXTURE = preload("res://content/tracks/kansas/textures/concrete.png")
const ASPHALT_TEXTURE = preload("res://content/tracks/kansas/textures/asphalt.png")
const GRASS_TEXTURE = preload("res://content/tracks/kansas/textures/grass.png")
const RACE_REFERENCE_LAP_SECONDS := 25.0
const NIGHT_PROGRESS := 0.75

enum Finish { RACING_CONCRETE, PIT_CONCRETE, ASPHALT, WALL, PAINT, GRASS }

var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 1000.0
var _environment_host: WorldEnvironment
var _previous_environment: Environment
var _track_environment: Environment
var _sky_material: ShaderMaterial
var _sun: DirectionalLight3D
var _previous_sun_energy := 1.2
var _previous_sun_color := Color.WHITE
var _previous_sun_transform := Transform3D.IDENTITY
var _previous_sun_visibility := true
var _floodlights: Floodlights
var _scenery: Scenery
var _materials: Dictionary = {}
var _grass_surface: ShaderMaterial
var _road_stations := PackedFloat32Array()
var _groove := PackedVector2Array()
var _lap_length := 0.0
var _lighting_session: Node
var _lap_timing: Node
var _lighting_duration := 0.0
var _lighting_progress := 0.0
var _race_lighting := false

func _ready() -> void:
	set_process(false)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/nashville/geometry.json"))
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/nashville/session.json"))
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/nashville/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	_floodlights = Floodlights.new()
	_floodlights.name = "Floodlights"
	add_child(_floodlights)
	_scenery = Scenery.new()
	_scenery.name = "Scenery"
	add_child(_scenery)
	var grounds := _ground_material(true)
	_grass_surface = _ground_material(false)
	_scenery.build(data, _floodlights, grounds)
	var stations := preload("res://content/tracks/nashville/pit_stations.gd").new()
	stations.name = "PitStations"
	add_child(stations)
	stations.build(session.pit_boxes, data.strips)
	for strip in data.strips:
		if strip.name == "RacingSurface":
			_prepare_road_coordinates(strip.rows)
			break
	for strip in data.strips:
		_build_strip(strip, grounds)
		if strip.name == "OuterWall":
			_build_flag_stand(strip.rows[0])
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	ground.material_override = grounds
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	_apply_environment()

func _build_flag_stand(finish_wall: Array) -> void:
	var inside := _v(finish_wall[2])
	var outside := _v(finish_wall[3])
	var outward := ((outside - inside) * Vector3(1, 0, 1)).normalized()
	var stand := preload("res://content/tracks/atlanta/flag_stand.gd").new()
	stand.name = "FlagStand"
	add_child(stand)
	stand.build(outside, outward)

func _ground_material(use_layout: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/nashville/grounds.gdshader")
	material.set_shader_parameter("infield_layout", preload("res://content/tracks/nashville/infield_layout.svg"))
	material.set_shader_parameter("grass_texture", GRASS_TEXTURE)
	material.set_shader_parameter("asphalt_texture", ASPHALT_TEXTURE)
	material.set_shader_parameter("use_infield_layout", use_layout)
	return material

func _apply_environment() -> void:
	_environment_host = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _environment_host != null:
		_previous_environment = _environment_host.environment
		_track_environment = _previous_environment.duplicate() if _previous_environment != null else Environment.new()
	else:
		_environment_host = WorldEnvironment.new()
		_environment_host.name = "NashvilleEnvironment"
		add_child(_environment_host)
		_track_environment = Environment.new()
		_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_track_environment.ambient_light_color = Color(0.8,0.86,1.0)
		_track_environment.ambient_light_energy = 0.65
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = preload("res://content/tracks/nashville/nashville_sky.gdshader")
	_sky_material.set_shader_parameter("linearize_twilight",
		RenderingServer.get_current_rendering_method() != "gl_compatibility")
	var nashville_sky := Sky.new()
	nashville_sky.radiance_size = Sky.RADIANCE_SIZE_32
	nashville_sky.sky_material = _sky_material
	_track_environment.background_mode = Environment.BG_SKY
	_track_environment.sky = nashville_sky
	_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_track_environment.ambient_light_color = Color(0.82,0.83,0.80)
	_track_environment.ambient_light_energy = 0.42
	_environment_host.environment = _track_environment
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if _sun != null:
		_previous_sun_energy = _sun.light_energy
		_previous_sun_color = _sun.light_color
		_previous_sun_transform = _sun.transform
		_previous_sun_visibility = _sun.visible
		_sun.light_energy = 0.85

func configure_session_lighting(session: Node, timing: Node) -> void:
	if session.session_type not in [session.SessionType.RACE, session.SessionType.PRACTICE]:
		return
	_lighting_session = session
	_lap_timing = timing
	_race_lighting = session.session_type == session.SessionType.RACE
	_lighting_duration = RACE_REFERENCE_LAP_SECONDS * session.race_laps if _race_lighting else session.practice_duration_seconds
	session.finished.connect(_finish_lighting)
	if _race_lighting:
		_scenery.configure_race(session, timing)
		session.checkered_flag.connect(_finish_lighting)
	if _lighting_duration <= 0.0 or session.status == session.Status.FINISHED:
		_finish_lighting()
		return
	_apply_session_lighting(0.0)
	set_process(true)

func _process(_delta: float) -> void:
	if _lighting_session.status != _lighting_session.Status.RUNNING:
		return
	var elapsed: float = _lap_timing.clock if _race_lighting else (
		_lighting_session.practice_duration_seconds - _lighting_session.remaining_seconds)
	var progress := minf(elapsed / _lighting_duration, NIGHT_PROGRESS)
	if progress >= NIGHT_PROGRESS:
		_finish_lighting()
	elif progress >= _lighting_progress + 0.005:
		_apply_session_lighting(progress)

func _finish_lighting() -> void:
	if _lighting_progress < NIGHT_PROGRESS:
		_apply_session_lighting(NIGHT_PROGRESS)
	set_process(false)

func _apply_session_lighting(progress: float) -> void:
	_lighting_progress = progress
	var sunset := smoothstep(0.0, 0.45, progress)
	var twilight := lerpf(0.58 if _race_lighting else 0.0, 1.0, sunset)
	var night := smoothstep(0.28 if _race_lighting else 0.38, NIGHT_PROGRESS, progress)
	var lamps := smoothstep(0.12 if _race_lighting else 0.30, 0.64, progress)
	var intensity := lerpf(0.35 if _race_lighting else 0.0, 1.0, lamps)
	_sky_material.set_shader_parameter("twilight", twilight)
	_sky_material.set_shader_parameter("night", night)
	_track_environment.ambient_light_color = Color("d1d4cc").lerp(Color("acbbd4"), night)
	_track_environment.ambient_light_energy = lerpf(0.42, 0.28, night)
	if is_instance_valid(_sun):
		var elevation := lerpf(-16.0 if _race_lighting else -48.0, -2.0, sunset)
		_sun.rotation_degrees = Vector3(elevation, -119.0, 0.0)
		_sun.light_color = Color.WHITE.lerp(Color("ffb480"), twilight)
		_sun.light_energy = lerpf(0.59 if _race_lighting else 0.85, 0.25, sunset) * (1.0 - night)
		_sun.visible = night < 1.0
	_floodlights.set_intensity(intensity)
	_scenery.set_night_lighting(night)
	for material in _materials.values():
		if material is ShaderMaterial:
			material.set_shader_parameter("floodlight_intensity", intensity)

func _exit_tree() -> void:
	# Restore the host when changing tracks; never mutate the shared sky resource.
	if is_instance_valid(_environment_host) and _environment_host.get_parent() != self:
		if _environment_host.environment == _track_environment:
			_environment_host.environment = _previous_environment
	if is_instance_valid(_sun):
		_sun.light_energy = _previous_sun_energy
		_sun.light_color = _previous_sun_color
		_sun.transform = _previous_sun_transform
		_sun.visible = _previous_sun_visibility

func _prepare_road_coordinates(rows: Array) -> void:
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/nashville/banking.json"))
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/nashville/ai/reference_paths.json"))
	var race: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/nashville/ai/race_line.json"))
	var line: Array = race.points
	var count: int = rows.size() - 1
	_lap_length = float(reference.reference_length_m)
	for sample in banking.samples:
		_road_stations.append(float(sample.distance_m))
	_road_stations.append(_lap_length)
	for i in range(rows.size()):
		var index := i % count
		var outside := _xz(_v(rows[i][0]))
		var width := _xz(_v(rows[i][-1])) - outside
		# The race line is sampled uniformly by station and closes at start/finish.
		var sample := _road_stations[index] / _lap_length * (line.size() - 1)
		var point := _xz(_v(line[floori(sample)])).lerp(_xz(_v(line[ceili(sample)])), fposmod(sample, 1.0))
		var centre := _xz(_v(reference.reference_path[index]))
		var before := centre - _xz(_v(reference.reference_path[posmod(index - 8, count)]))
		var after := _xz(_v(reference.reference_path[(index + 8) % count])) - centre
		var curvature := absf(before.angle_to(after)) / maxf((before.length() + after.length()) * 0.5, 0.01)
		_groove.append(Vector2((point - outside).dot(width.normalized()), clampf(curvature * 105.0, 0.0, 1.0)))

func _strip_finish(name_: String, colour: String) -> Finish:
	if name_ == "RacingSurface":
		return Finish.RACING_CONCRETE
	if name_ == "OuterWall" or name_.begins_with("PitWall") or name_.begins_with("InnerWall"):
		return Finish.WALL
	match colour:
		"#a3a398": return Finish.PIT_CONCRETE
		"#62615c", "#535451": return Finish.ASPHALT
		"#eee6cd", "#d8bd60": return Finish.PAINT
		_: return Finish.GRASS

func _material(finish: Finish, colour: String) -> Material:
	if finish == Finish.GRASS:
		return _grass_surface
	var key := "%d:%s" % [finish, colour]
	if _materials.has(key):
		return _materials[key]
	var paving := ShaderMaterial.new()
	paving.shader = PAVEMENT
	paving.set_shader_parameter("finish", finish)
	paving.set_shader_parameter("lap_length", _lap_length)
	paving.set_shader_parameter("floodlight_intensity", 0.0)
	paving.set_shader_parameter("finish_texture", ASPHALT_TEXTURE if finish == Finish.ASPHALT else CONCRETE_TEXTURE)
	var tint := Color(colour) if finish == Finish.PAINT else Color.WHITE
	if finish == Finish.ASPHALT and colour == "#62615c":
		tint = Color(1.13, 1.13, 1.12)
	elif finish == Finish.PIT_CONCRETE:
		tint = Color(0.85, 0.85, 0.81)
	elif finish == Finish.WALL:
		tint = Color(1.18, 1.14, 1.05) if colour == "#d6cec0" else Color(1.03, 1.03, 0.99)
	paving.set_shader_parameter("tint", tint)
	_materials[key] = paving
	return paving

func _strip_attributes(rows: Array, finish: Finish, closed_wall: bool) -> Array:
	var attributes: Array = []
	var wall_station := 0.0
	for i in range(rows.size()):
		var row: Array = rows[i]
		var origin := _v(row[0])
		var base_height := origin.y
		if finish == Finish.WALL:
			if i > 0:
				wall_station += _xz(origin - _v(rows[i - 1][0])).length()
			for point in row:
				base_height = minf(base_height, float(point[1]))
		var colours := PackedColorArray()
		var coordinates := PackedVector2Array()
		for point in row:
			var position := _v(point)
			var uv := _xz(position)
			if finish == Finish.RACING_CONCRETE:
				uv = Vector2(_road_stations[i], _xz(position - origin).length())
			elif finish == Finish.WALL:
				uv = Vector2(_road_stations[i] if closed_wall else wall_station, position.y - base_height)
			coordinates.append(uv)
			colours.append(_floodlights.coverage(position))
		attributes.append([coordinates, colours])
	return attributes

func _build_strip(data: Dictionary, grounds: ShaderMaterial) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var finish := _strip_finish(data.name, data.colour)
	var surface := grounds if data.get("ground_layout", false) else _material(finish, data.colour)
	builder.set_material(surface)
	var attributes := _strip_attributes(rows, finish, data.name == "OuterWall") if finish != Finish.GRASS else []
	var wall_profile := Surfaces.wall_profile(rows,surface) if data.name == "OuterWall" else PackedVector2Array()
	for i in range(rows.size()-1):
		for j in range(rows[i].size()-1):
			for corner in [Vector2i(i, j), Vector2i(i + 1, j + 1), Vector2i(i + 1, j),
					Vector2i(i, j), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]:
				if not attributes.is_empty():
					builder.set_uv(attributes[corner.x][0][corner.y])
					builder.set_color(attributes[corner.x][1][corner.y])
				if finish == Finish.RACING_CONCRETE:
					builder.set_uv2(_groove[corner.x])
				elif data.name == "OuterWall":
					builder.set_uv2(wall_profile[corner.x] if j == 1 else Vector2.ZERO)
				builder.add_vertex(_v(rows[corner.x][corner.y]))
	builder.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = data.name
	instance.mesh = builder.commit()
	add_child(instance)
	if data.collision and not Engine.is_editor_hint():
		instance.create_trimesh_collision()
		if data.name in ["RacingSurface","Apron"] or data.get("drivable",false):
			# This mesh contains only the road skin; barriers are separate bodies.
			# Vehicle contact handling can verify spurious lateral triangle-edge
			# normals against the walkable face before applying a wall impulse.
			instance.get_child(0).set_meta("drivable_surface",true)
		if str(data.name).begins_with("PitWall") or str(data.name).begins_with("InnerWall"):
			instance.get_child(0).set_meta("pit_wall",true)
		if data.get("double_sided",false):
			var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
			shape.backface_collision = true

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
