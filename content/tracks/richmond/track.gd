@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 650.0
const RACE_REFERENCE_LAP_SECONDS := 17.1
const NIGHT_PROGRESS := 0.72
const SurfaceMaterials = preload("res://content/tracks/richmond/surface_materials.gd")
const Lighting = preload("res://content/tracks/richmond/lighting.gd")
const TeamStations = preload("res://content/tracks/richmond/pit_stations.gd")

var _environment_host: WorldEnvironment
var _previous_environment: Environment
var _track_environment: Environment
var _sky_material: ShaderMaterial
var _sun: DirectionalLight3D
var _previous_sun_energy := 1.2
var _previous_sun_color := Color.WHITE
var _previous_sun_rotation := Vector3.ZERO
var _lighting: Lighting
var _team_stations: TeamStations
var _scenery: Node3D
var _lighting_session: Node
var _lap_timing: Node
var _lighting_progress := 0.0
var _road_material: ShaderMaterial
var _apron_material: ShaderMaterial
var _pit_material: ShaderMaterial
var _grass_material: ShaderMaterial
var _wall_material: ShaderMaterial
var _paint_materials: Dictionary = {}
var _road_stations := PackedFloat32Array()
var _corner_weights := PackedFloat32Array()

func _ready() -> void:
	set_process(false)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/geometry.json"))
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/session.json"))
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/richmond/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	_lighting = Lighting.new()
	_lighting.name = "Floodlights"
	add_child(_lighting)
	for strip in data.strips:
		if strip.name == "OuterWall":
			_lighting.prepare(strip.rows, session.pit_boxes)
	_prepare_materials(data)
	for strip in data.strips:
		_build_strip(strip)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	ground.material_override = SurfaceMaterials.grounds()
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	_scenery = preload("res://content/tracks/richmond/scenery.gd").new()
	_scenery.name = "Scenery"
	add_child(_scenery)
	_scenery.build(data, _lighting)
	_team_stations = TeamStations.new()
	_team_stations.name = "PitStations"
	add_child(_team_stations)
	_team_stations.build(session.pit_boxes)
	_apply_environment()

func _apply_environment() -> void:
	_environment_host = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _environment_host != null:
		_previous_environment = _environment_host.environment
		_track_environment = _previous_environment.duplicate() if _previous_environment != null else Environment.new()
	else:
		_environment_host = WorldEnvironment.new()
		_environment_host.name = "RichmondEnvironment"
		add_child(_environment_host)
		_track_environment = Environment.new()
		_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_track_environment.ambient_light_color = Color(0.8,0.86,1.0)
		_track_environment.ambient_light_energy = 0.65
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = preload("res://content/tracks/richmond/virginia_sky.gdshader")
	_sky_material.set_shader_parameter("twilight", 0.0)
	_sky_material.set_shader_parameter("night", 0.0)
	_sky_material.set_shader_parameter("linearize_race_sky",
		RenderingServer.get_current_rendering_method() != "gl_compatibility")
	var richmond_sky := Sky.new()
	richmond_sky.radiance_size = Sky.RADIANCE_SIZE_32
	richmond_sky.sky_material = _sky_material
	_track_environment.background_mode = Environment.BG_SKY
	_track_environment.sky = richmond_sky
	_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_track_environment.ambient_light_color = Color(0.82,0.83,0.80)
	_track_environment.ambient_light_energy = 0.42
	_environment_host.environment = _track_environment
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if _sun != null:
		_previous_sun_energy = _sun.light_energy
		_previous_sun_color = _sun.light_color
		_previous_sun_rotation = _sun.rotation_degrees
		_sun.light_energy = 0.85

func configure_session_lighting(session: Node, timing: Node) -> void:
	if session.session_type != session.SessionType.RACE:
		return
	_lighting_session = session
	_lap_timing = timing
	_scenery.show_race_crowd()
	_apply_race_lighting(0.0)
	session.finished.connect(_finish_lighting)
	set_process(true)

func _process(_delta: float) -> void:
	if _lighting_session.status != _lighting_session.Status.RUNNING:
		return
	var duration := RACE_REFERENCE_LAP_SECONDS * maxi(1, _lighting_session.race_laps)
	var progress := minf(_lap_timing.clock / duration, NIGHT_PROGRESS)
	if progress >= NIGHT_PROGRESS:
		_finish_lighting()
	elif progress >= _lighting_progress + 0.005:
		_apply_race_lighting(progress)

func _finish_lighting() -> void:
	_apply_race_lighting(NIGHT_PROGRESS)
	set_process(false)

func _apply_race_lighting(progress: float) -> void:
	_lighting_progress = progress
	var night := smoothstep(0.0, NIGHT_PROGRESS, progress)
	var intensity := lerpf(0.78, 1.0, night)
	_sky_material.set_shader_parameter("twilight", 1.0)
	_sky_material.set_shader_parameter("night", night)
	_track_environment.ambient_light_color = Color("acc0e1").lerp(Color("acbbd4"), night)
	_track_environment.ambient_light_energy = lerpf(0.56, 0.37, night)
	if is_instance_valid(_sun):
		_sun.rotation_degrees = Vector3(lerpf(-12.0, -4.0, night), -64.0, 0.0)
		_sun.light_color = Color("ffd2a8")
		_sun.light_energy = lerpf(0.40, 0.0, night)
	_lighting.set_intensity(intensity)
	_team_stations.set_race_light(intensity)
	_scenery.set_race_light(night)
	for material in [_road_material, _apron_material, _pit_material, _wall_material] + _paint_materials.values():
		material.set_shader_parameter("floodlight_intensity", intensity)

func _exit_tree() -> void:
	# Restore the host when changing tracks; never mutate the shared sky resource.
	if is_instance_valid(_environment_host) and _environment_host.get_parent() != self:
		if _environment_host.environment == _track_environment:
			_environment_host.environment = _previous_environment
	if is_instance_valid(_sun):
		_sun.light_energy = _previous_sun_energy
		_sun.light_color = _previous_sun_color
		_sun.rotation_degrees = _previous_sun_rotation

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _prepare_materials(data: Dictionary) -> void:
	_road_material = SurfaceMaterials.paving(true,1.25)
	_apron_material = SurfaceMaterials.paving(false,1.6)
	_pit_material = SurfaceMaterials.paving(false,1.1)
	_grass_material = SurfaceMaterials.grounds(false)
	_wall_material = ShaderMaterial.new()
	_wall_material.shader = preload("res://content/tracks/richmond/concrete_wall.gdshader")
	_wall_material.set_shader_parameter("concrete_texture", SurfaceMaterials.CONCRETE)
	_road_stations.clear()
	_corner_weights.clear()
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/banking.json"))
	for sample in banking.samples: _road_stations.append(float(sample.distance_m))
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/manifest.json"))
	_road_stations.append(float(manifest.length_m))
	var centers: Array[Vector3] = []
	for strip in data.strips:
		if strip.name == "RacingSurface":
			for row in strip.rows: centers.append((_v(row[0])+_v(row[-1]))*.5)
	var count := centers.size()-1
	for i in range(centers.size()):
		var at := i%count
		var a := centers[at]-centers[posmod(at-8,count)]
		var b := centers[(at+8)%count]-centers[at]
		var curvature := absf(Vector2(a.x,a.z).angle_to(Vector2(b.x,b.z)))/maxf((a.length()+b.length())*.5,.01)
		_corner_weights.append(clampf(curvature*95,0,1))

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall: bool = data.name == "OuterWall" or str(data.name).begins_with("PitWall")
	var paint: bool = data.name in ["InnerEdge", "OuterEdge", "Finish"] or data.colour in ["#d8bd60", "#eee6cd"]
	var mat: Material
	if wall:
		mat = _wall_material
	elif paint:
		if not _paint_materials.has(data.colour):
			var marking := ShaderMaterial.new()
			marking.shader = preload("res://content/tracks/richmond/track_paint.gdshader")
			marking.set_shader_parameter("paint_color", Color(data.colour).darkened(0.12))
			_paint_materials[data.colour] = marking
		mat = _paint_materials[data.colour]
	else:
		mat = _material(data.colour)
	if data.name == "RacingSurface": mat = _road_material
	if data.name == "Apron": mat = _apron_material
	if data.name == "PitRoad" or (str(data.name).begins_with("PitSurface_") and data.colour == "#535451"):
		mat = _pit_material
	if data.get("nr2003_pits",false) and data.colour == "#647b43":
		mat = _grass_material
	if data.get("double_sided",false) and mat is StandardMaterial3D:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	builder.set_material(mat)
	var needs_coverage := mat is ShaderMaterial and mat != _grass_material
	var coverage: Dictionary = {}
	var stations := PackedFloat32Array([0.0])
	if wall:
		for i in range(1, rows.size()):
			var offset := _v(rows[i][0]) - _v(rows[i - 1][0])
			stations.append(stations[-1] + Vector2(offset.x, offset.z).length())
	var groove := Surfaces.groove_fractions(rows,"richmond") if data.name == "RacingSurface" else PackedFloat32Array()
	var wall_profile := Surfaces.wall_profile(rows,_wall_material) if data.name == "OuterWall" else PackedVector2Array()
	for i in range(rows.size()-1):
		for j in range(rows[i].size()-1):
			var a := _v(rows[i][j])
			var b := _v(rows[i+1][j])
			var c := _v(rows[i+1][j+1])
			var d := _v(rows[i][j+1])
			var vertices := [a,c,b,a,d,c]
			var row_indices := [i,i+1,i+1,i,i,i+1]
			for k in range(6):
				var p: Vector3 = vertices[k]
				var row_index: int = row_indices[k]
				if needs_coverage:
					if not coverage.has(p):
						coverage[p] = _lighting.coverage(p)
					var light: Color = coverage[p]
					# RGB is reserved for the three light banks.
					if data.name == "RacingSurface": light.a = groove[row_index]
					builder.set_color(light)
				if data.name == "RacingSurface":
					var inner := _v(rows[row_index][-1])
					var across := _v(rows[row_index][0])-inner
					across.y = 0
					builder.set_uv(Vector2(_road_stations[row_index],(p-inner).dot(across.normalized())))
					builder.set_uv2(Vector2(_corner_weights[row_index],across.length()))
				elif wall:
					builder.set_uv(Vector2(stations[row_index], p.y - float(rows[row_index][1 if data.name == "OuterWall" else 0][1])))
					builder.set_uv2(wall_profile[row_index] if data.name == "OuterWall" and j == 1 else Vector2.ZERO)
				else:
					builder.set_uv(Vector2(p.x,p.z))
				builder.add_vertex(p)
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
		if str(data.name).begins_with("PitWall"):
			instance.get_child(0).set_meta("pit_wall",true)
		if data.get("double_sided",false):
			var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
			shape.backface_collision = true

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])


