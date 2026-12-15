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
var _pit_grass: ShaderMaterial
var _pit_wall: ShaderMaterial
const Paving = preload("res://content/tracks/kansas/surface_materials.gd")
var _pit_asphalt := Paving.paving()
var _pit_concrete := Paving.paving(false,true)

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/kentucky/geometry.json"))
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/kentucky/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	_pit_grass = ShaderMaterial.new()
	_pit_grass.shader = preload("res://content/tracks/kentucky/grounds.gdshader")
	_pit_grass.set_shader_parameter("turf_detail",Surfaces.GRASS)
	_pit_grass.set_shader_parameter("use_infield_layout",false)
	for strip in data.strips:
		_build_strip(strip)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	var grounds := ShaderMaterial.new()
	grounds.shader = preload("res://content/tracks/kentucky/grounds.gdshader")
	grounds.set_shader_parameter("turf_detail",Surfaces.GRASS)
	grounds.set_shader_parameter("infield_layout", preload("res://content/tracks/kentucky/infield_layout.svg"))
	ground.material_override = grounds
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	var scenery := preload("res://content/tracks/kentucky/scenery.gd").new()
	scenery.name = "Scenery"
	add_child(scenery)
	scenery.build(data)
	_apply_environment()

func _apply_environment() -> void:
	_environment_host = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _environment_host != null:
		_previous_environment = _environment_host.environment
		_track_environment = _previous_environment.duplicate() if _previous_environment != null else Environment.new()
	else:
		_environment_host = WorldEnvironment.new()
		_environment_host.name = "KentuckyEnvironment"
		add_child(_environment_host)
		_track_environment = Environment.new()
		_track_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_track_environment.ambient_light_color = Color(0.8,0.86,1.0)
		_track_environment.ambient_light_energy = 0.65
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://content/tracks/kentucky/kentucky_sky.gdshader")
	var kentucky_sky := Sky.new()
	kentucky_sky.sky_material = sky_material
	_track_environment.background_mode = Environment.BG_SKY
	_track_environment.sky = kentucky_sky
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

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	if data.name in ["RacingSurface","OuterWall","Apron"] or str(data.name).begins_with("PitWall"):
		var material: ShaderMaterial
		match data.name:
			"RacingSurface": material = Surfaces.paving(Vector3(.17,.175,.165),true)
			"Apron": material = Surfaces.paving(Vector3(.218,.215,.198),false)
			"OuterWall": material = Surfaces.painted_wall(Color(data.colour))
			_:
				if not _pit_wall: _pit_wall = Surfaces.painted_wall(Color(data.colour))
				material = _pit_wall
		Surfaces.build_strip(builder,data,"kentucky",material)
	else:
		var mat := _material(data.colour)
		if data.get("double_sided",false):
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if data.get("surface_material","") == "grass":
			builder.set_material(_pit_grass)
		elif data.colour in ["#535451","#a3a398"]:
			builder.set_material(_pit_concrete if data.colour == "#a3a398" else _pit_asphalt)
		else:
			builder.set_material(mat)
		for i in range(rows.size()-1):
			for j in range(rows[i].size()-1):
				var a := _v(rows[i][j])
				var b := _v(rows[i+1][j])
				var c := _v(rows[i+1][j+1])
				var d := _v(rows[i][j+1])
				for p in [a,c,b,a,d,c]:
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


