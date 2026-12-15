@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 800.0
var _environment_host: WorldEnvironment
var _previous_environment: Environment
var _track_environment: Environment
var _sun: DirectionalLight3D
var _previous_sun_energy := 1.2
var _road_material: ShaderMaterial
var _paved_material: ShaderMaterial
var _wall_material: ShaderMaterial
var _grass_material: ShaderMaterial
var _corner_weights := PackedFloat32Array()
var _multisampled_viewport: Viewport

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/pikes_peak/geometry.json"))
	_prepare_materials(data)
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/pikes_peak/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	for strip in data.strips:
		_build_strip(strip)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	var prairie := ShaderMaterial.new()
	prairie.shader = preload("res://content/tracks/pikes_peak/prairie.gdshader")
	prairie.set_shader_parameter("turf_detail",Surfaces.GRASS)
	prairie.set_shader_parameter("infield_layout", preload("res://content/tracks/pikes_peak/infield_layout.svg"))
	prairie.set_shader_parameter("backstretch", true)
	ground.material_override = prairie
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	# Keep the existing flat ground collider for cars beyond the barrier.
	ground.mesh = _build_prairie_mesh()
	var scenery := preload("res://content/tracks/pikes_peak/scenery.gd").new()
	scenery.name = "Scenery"
	add_child(scenery)
	scenery.build(data)
	_apply_environment()
	var stations := preload("res://content/tracks/pikes_peak/pit_stations.gd").new()
	stations.name = "PitStations"
	add_child(stations)

func _build_prairie_mesh() -> ArrayMesh:
	# The close-spaced rows resolve the berms outside the backstretch. The rest
	# of the original 10 km ground only needs a flat border.
	var columns := PackedFloat32Array([-5000.0])
	for x in range(-1200, 1201, 16):
		columns.append(float(x))
	columns.append(5000.0)
	var rows := PackedFloat32Array([-5000.0])
	for z in range(-1050, -197, 8):
		rows.append(float(z))
	rows.append(5000.0)

	var terrain := FastNoiseLite.new()
	terrain.seed = 6117
	terrain.frequency = 0.0065
	var points := PackedVector3Array()
	for z in rows:
		for x in columns:
			var envelope := (1.0 - smoothstep(770.0, 1200.0, absf(x))) * +				smoothstep(-1050.0, -850.0, z) * (1.0 - smoothstep(-285.0, -202.0, z))
			var berm_center := -312.0 + 31.0 * sin(x * 0.014)
			var berm := exp(-pow((z - berm_center) / 51.0, 2.0)) * (4.8 + 3.2 * sin(x * 0.019 + 1.4))
			var rise := 19.0 * (1.0 - smoothstep(-690.0, -305.0, z))
			var relief := maxf(0.0, berm + rise + terrain.get_noise_2d(x, z) * 7.5)
			points.append(Vector3(x, relief * envelope, z))

	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(0)
	for point in points:
		mesh.add_vertex(point)
	for row in range(rows.size() - 1):
		for column in range(columns.size() - 1):
			var a := row * columns.size() + column
			var b := a + columns.size()
			for index in [a, a + 1, b, a + 1, b + 1, b]:
				mesh.add_index(index)
	mesh.generate_normals()
	return mesh.commit()

func _apply_environment() -> void:
	if not Engine.is_editor_hint():
		var viewport := get_viewport()
		if viewport.msaa_3d == Viewport.MSAA_DISABLED:
			viewport.msaa_3d = Viewport.MSAA_4X
			_multisampled_viewport = viewport
	_environment_host = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _environment_host != null:
		_previous_environment = _environment_host.environment
		_track_environment = _previous_environment.duplicate() if _previous_environment != null else Environment.new()
	else:
		_environment_host = WorldEnvironment.new()
		_environment_host.name = "ColoradoEnvironment"
		add_child(_environment_host)
		_track_environment = Environment.new()
		_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_track_environment.ambient_light_color = Color(0.8,0.86,1.0)
		_track_environment.ambient_light_energy = 0.65
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://content/tracks/pikes_peak/front_range.gdshader")
	var colorado_sky := Sky.new()
	colorado_sky.sky_material = sky_material
	_track_environment.background_mode = Environment.BG_SKY
	_track_environment.sky = colorado_sky
	_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_track_environment.ambient_light_color = Color(0.82,0.83,0.80)
	_track_environment.ambient_light_energy = 0.42
	_environment_host.environment = _track_environment
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if _sun != null:
		_previous_sun_energy = _sun.light_energy
		_sun.light_energy = 0.85

func _exit_tree() -> void:
	if is_instance_valid(_multisampled_viewport) and _multisampled_viewport.msaa_3d == Viewport.MSAA_4X:
		_multisampled_viewport.msaa_3d = Viewport.MSAA_DISABLED
	# Restore the host when changing tracks; never mutate the shared sky resource.
	if is_instance_valid(_environment_host) and _environment_host.get_parent() != self:
		if _environment_host.environment == _track_environment:
			_environment_host.environment = _previous_environment
	if is_instance_valid(_sun):
		_sun.light_energy = _previous_sun_energy

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _prepare_materials(data: Dictionary) -> void:
	_road_material = ShaderMaterial.new()
	_road_material.shader = preload("res://content/tracks/pikes_peak/asphalt.gdshader")
	_road_material.set_shader_parameter("aggregate",Surfaces.STONE)
	_road_material.set_shader_parameter("road_tone",Vector3(.32,.305,.275))
	_paved_material = _road_material.duplicate()
	_paved_material.set_shader_parameter("racing_surface", false)
	_wall_material = ShaderMaterial.new()
	_wall_material.shader = preload("res://content/tracks/pikes_peak/wall.gdshader")
	_wall_material.set_shader_parameter("concrete",Surfaces.CONCRETE)
	_grass_material = ShaderMaterial.new()
	_grass_material.shader = preload("res://content/tracks/pikes_peak/prairie.gdshader")
	_grass_material.set_shader_parameter("turf_detail",Surfaces.GRASS)
	_grass_material.set_shader_parameter("use_layout", false)
	var centers: Array[Vector3] = []
	for strip in data.strips:
		if strip.name == "RacingSurface":
			for row in strip.rows: centers.append((_v(row[0])+_v(row[-1]))*.5)
	var count := centers.size()-1
	for i in range(centers.size()):
		var a := centers[i]-centers[posmod(i-8,count)]
		var b := centers[(i+8)%count]-centers[i]
		var curvature := absf(Vector2(a.x,a.z).angle_to(Vector2(b.x,b.z)))/maxf((a.length()+b.length())*.5,.01)
		_corner_weights.append(clampf(curvature*170,0,1))

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := _material(data.colour)
	if data.get("double_sided",false):
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	builder.set_material(mat)
	var is_wall: bool = data.name in ["OuterWall", "InnerWall"]
	if data.name == "RacingSurface": builder.set_material(_road_material)
	if data.name in ["Apron", "PitRoad", "PitEntryCrossing"]: builder.set_material(_paved_material)
	if is_wall: builder.set_material(_wall_material)
	if str(data.name).begins_with("PitVerge"): builder.set_material(_grass_material)
	var distances := PackedFloat32Array([0.0])
	for i in range(1,rows.size()):
		distances.append(distances[-1]+_v(rows[i][0]).distance_to(_v(rows[i-1][0])))
	var groove := Surfaces.groove_fractions(rows,"pikes_peak") if data.name == "RacingSurface" else PackedFloat32Array()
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
				if data.name == "RacingSurface":
					builder.set_color(Color(0,groove[row_index],0))
					var inner := _v(rows[row_index][-1])
					var across := _v(rows[row_index][0])-inner
					across.y = 0
					builder.set_uv(Vector2(distances[row_index],(p-inner).dot(across.normalized())))
					builder.set_uv2(Vector2(_corner_weights[row_index],across.length()))
				elif is_wall:
					builder.set_uv(Vector2(distances[row_index],p.y-float(rows[row_index][1 if data.name == "OuterWall" else 0][1])))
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
		if data.name == "RacingSurface":
			# This mesh contains only the road skin; barriers are separate bodies.
			# Vehicle contact handling can verify spurious lateral triangle-edge
			# normals against the walkable face before applying a wall impulse.
			instance.get_child(0).set_meta("drivable_surface",true)
		if data.get("double_sided",false):
			var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
			shape.backface_collision = true

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])


