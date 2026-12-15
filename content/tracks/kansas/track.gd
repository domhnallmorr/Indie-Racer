@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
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
const SurfaceMaterials = preload("res://content/tracks/kansas/surface_materials.gd")
const NR2003_FENCE_SURFACE := 2053
var _road_material: ShaderMaterial
var _apron_material: ShaderMaterial
var _pit_material: ShaderMaterial
var _concrete_material: ShaderMaterial
var _grass_material: ShaderMaterial
var _wall_material: ShaderMaterial
var _road_distances := PackedFloat32Array()

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/kansas/geometry.json"))
	_prepare_materials(data)
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/kansas/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	var fence_strips := _infield_fence_strips()
	var infield_fence: Array = []
	for strip in data.strips:
		var is_fence := fence_strips.has(strip.name)
		if is_fence and fence_strips[strip.name]:
			infield_fence.append(strip.rows)
		_build_strip(strip, is_fence)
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
	var scenery := preload("res://content/tracks/kansas/scenery.gd").new()
	scenery.name = "Scenery"
	add_child(scenery)
	scenery.build(data, infield_fence)
	_apply_environment()
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/kansas/session.json"))
	var pit_stations := preload("res://content/tracks/kansas/pit_stations.gd").new()
	pit_stations.name = "PitStations"
	add_child(pit_stations)
	pit_stations.build(session.pit_boxes, data.strips)

func _apply_environment() -> void:
	_environment_host = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _environment_host != null:
		_previous_environment = _environment_host.environment
		_track_environment = _previous_environment.duplicate() if _previous_environment != null else Environment.new()
	else:
		_environment_host = WorldEnvironment.new()
		_environment_host.name = "KansasEnvironment"
		add_child(_environment_host)
		_track_environment = Environment.new()
		_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_track_environment.ambient_light_color = Color(0.8,0.86,1.0)
		_track_environment.ambient_light_energy = 0.65
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://content/tracks/kansas/kansas_sky.gdshader")
	var kansas_sky := Sky.new()
	kansas_sky.sky_material = sky_material
	_track_environment.background_mode = Environment.BG_SKY
	_track_environment.sky = kansas_sky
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

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _prepare_materials(data: Dictionary) -> void:
	_road_material = SurfaceMaterials.paving(true)
	_apron_material = SurfaceMaterials.paving(false,false,1.16)
	_pit_material = SurfaceMaterials.paving()
	_concrete_material = SurfaceMaterials.paving(false,true)
	_grass_material = SurfaceMaterials.grounds(false)
	_road_distances.clear()
	var centers: Array[Vector3] = []
	for strip in data.strips:
		if strip.name == "RacingSurface":
			for row in strip.rows: centers.append((_v(row[0])+_v(row[-1]))*.5)
	_road_distances.append(0)
	for i in range(1,centers.size()):
		_road_distances.append(_road_distances[-1]+centers[i].distance_to(centers[i-1]))
	_road_material.set_shader_parameter("lap_length", _road_distances[-1])
	_wall_material = ShaderMaterial.new()
	_wall_material.shader = preload("res://content/tracks/kansas/outer_wall.gdshader")
	_wall_material.set_shader_parameter("lap_length", _road_distances[-1])
	_wall_material.set_shader_parameter("wall_grain", Surfaces.CONCRETE)

func _infield_fence_strips() -> Dictionary:
	# The generated strips keep the source section and wall indices in their names.
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/kansas/pit_source.json"))
	var strips := {}
	for section_index in range(source.segments.size()):
		var walls: Array = source.segments[section_index].walls
		for wall_index in range(walls.size()):
			if walls[wall_index].surface == NR2003_FENCE_SURFACE:
				var suffix := "%02d_%02d" % [section_index, wall_index]
				strips["PitWall_" + suffix] = true
				strips["PitWallCap_" + suffix + "_0"] = false
				strips["PitWallCap_" + suffix + "_1"] = false
	return strips

func _build_strip(data: Dictionary, collision_only: bool) -> void:
	if collision_only and Engine.is_editor_hint():
		return
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat: Material = _material(data.colour)
	if data.name == "OuterWall":
		_wall_material.set_shader_parameter("concrete", Color(data.colour))
		mat = _wall_material
	if data.name == "RacingSurface": mat = _road_material
	if data.name == "Apron": mat = _apron_material
	if data.name == "PitRoad": mat = _pit_material
	if str(data.name).begins_with("PitSurface_"):
		if data.colour == "#535451": mat = _pit_material
		if data.colour == "#a3a398": mat = _concrete_material
	if data.get("nr2003_pits",false) and data.colour == "#647b43":
		mat = _grass_material
	if data.get("double_sided",false) and mat is StandardMaterial3D:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	builder.set_material(mat)
	var groove := Surfaces.groove_fractions(rows,"kansas") if data.name == "RacingSurface" else PackedFloat32Array()
	var turns := PackedFloat32Array()
	if data.name == "RacingSurface":
		for i in range(rows.size()): turns.append(Surfaces.turn_weight(rows,i,195.0))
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
					builder.set_uv(Vector2(_road_distances[row_index],(p-inner).dot(across.normalized())))
					builder.set_uv2(Vector2(across.length(), turns[row_index]))
				elif data.name == "OuterWall":
					# Only column pair 1–2 is the track-facing wall face.
					var height := p.y - float(rows[row_index][1][1]) if j == 1 else -1.0
					builder.set_uv(Vector2(_road_distances[row_index], height))
					builder.set_uv2(wall_profile[row_index] if j == 1 else Vector2.ZERO)
				else:
					builder.set_uv(Vector2(p.x,p.z))
				builder.add_vertex(p)
	builder.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = data.name
	instance.mesh = builder.commit()
	instance.visible = not collision_only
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


