@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
const HORIZON = preload("res://content/tracks/texas/horizon.gd")
const PRAIRIE_SKY = preload("res://content/tracks/texas/prairie_sky.gdshader")
const PRAIRIE_GROUND = preload("res://content/tracks/texas/prairie_ground.gdshader")

var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 1350.0
var _road_material: ShaderMaterial
var _paved_material: ShaderMaterial
var _race_line: Array = []
var _lap_length := 2414.016
var _environment_host: WorldEnvironment
var _previous_environment: Environment
var _texas_environment: Environment

func _ready() -> void:
	_apply_environment()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/texas/geometry.json"))
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/texas/ai/reference_paths.json"))
	var line: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/texas/ai/race_line.json"))
	_race_line = line.points
	_lap_length = reference.reference_length_m
	_road_material = ShaderMaterial.new()
	_road_material.shader = preload("res://content/tracks/texas/asphalt.gdshader")
	var turns: Array = reference.bank_turn_sections
	_road_material.set_shader_parameter("turn_limits",Vector4(turns[0][0],turns[0][1],turns[1][0],turns[1][1]))
	_road_material.set_shader_parameter("lap_length",_lap_length)
	_paved_material = _road_material.duplicate()
	_paved_material.set_shader_parameter("racing_surface",false)
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/texas/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	var road_rows: Array
	for strip in data.strips:
		_build_strip(strip)
		if strip.name == "RacingSurface":
			road_rows = strip.rows
		elif strip.name == "OuterWall":
			var start_finish := preload("res://content/tracks/texas/start_finish.gd").new()
			start_finish.name = "StartFinish"
			add_child(start_finish)
			start_finish.build(strip.rows, _lap_length)
			var backstretch_access := preload("res://content/tracks/texas/backstretch_access.gd").new()
			backstretch_access.name = "BackstretchAccess"
			add_child(backstretch_access)
			backstretch_access.build(road_rows, strip.rows, _lap_length)
			var paving := preload("res://content/tracks/texas/grandstand_paving.gd").new()
			paving.name = "GrandstandPaving"
			add_child(paving)
			paving.build(strip.rows, _lap_length, $FrontstretchGrandstand, $BackstretchGrandstand, backstretch_access)
	_build_ground()
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/texas/session.json"))
	for box in session.pit_boxes:
		var label := Label3D.new()
		label.text = str(session.pit_boxes.find(box)+1)
		label.position = _v(box.position)+Vector3.UP*.04
		label.rotation_degrees = Vector3(-90,float(box.heading_deg),0)
		label.pixel_size = .045
		add_child(label)

func _apply_environment() -> void:
	if Engine.is_editor_hint():
		return
	_environment_host = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _environment_host == null or _environment_host.environment == null:
		return
	_previous_environment = _environment_host.environment
	_texas_environment = _previous_environment.duplicate()
	var material := ShaderMaterial.new()
	material.shader = PRAIRIE_SKY
	var sky := Sky.new()
	sky.sky_material = material
	_texas_environment.background_mode = Environment.BG_SKY
	_texas_environment.sky = sky
	_environment_host.environment = _texas_environment

func _exit_tree() -> void:
	if is_instance_valid(_environment_host) and _environment_host.environment == _texas_environment:
		_environment_host.environment = _previous_environment

func _build_ground() -> void:
	var material := ShaderMaterial.new()
	material.shader = PRAIRIE_GROUND
	material.set_shader_parameter("turf_detail",Surfaces.GRASS)
	var ground := _ground_plane("Ground",Vector2(1500,1100),-.2,material)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	# Surround the collision footprint with visual terrain that fades to the sky.
	_ground_plane("Prairie",Vector2(7000,7000),HORIZON.FIELD_Y,material)

func _ground_plane(label: String, size: Vector2, height: float, material: Material) -> MeshInstance3D:
	var ground := MeshInstance3D.new()
	ground.name = label
	var plane := PlaneMesh.new()
	plane.size = size
	ground.mesh = plane
	ground.position.y = height
	ground.material_override = material
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	return ground

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := _material(data.colour)
	if data.get("double_sided",false):
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	builder.set_material(mat)
	if data.name == "RacingSurface":
		builder.set_material(_road_material)
	elif data.name in ["Apron","PitLane"]:
		builder.set_material(_paved_material)
	elif data.name == "OuterWall":
		var wall := ShaderMaterial.new()
		wall.shader = preload("res://content/tracks/texas/outer_wall.gdshader")
		wall.set_shader_parameter("concrete", Color(data.colour))
		wall.set_shader_parameter("lap_length", _lap_length)
		builder.set_material(wall)
	if data.name == "PitSeparationGrass":
		var turf := ShaderMaterial.new()
		turf.shader = preload("res://content/tracks/texas/infield_surface.gdshader")
		turf.set_shader_parameter("turf_detail",Surfaces.GRASS)
		turf.set_shader_parameter("surface_kind",1)
		turf.set_shader_parameter("base_color",Color("526c39"))
		turf.set_shader_parameter("secondary_color",Color("798354"))
		builder.set_material(turf)
	for i in range(rows.size()-1):
		for j in range(rows[i].size()-1):
			var a := _v(rows[i][j])
			var b := _v(rows[i+1][j])
			var c := _v(rows[i+1][j+1])
			var d := _v(rows[i][j+1])
			var vertices := [a,c,b,a,d,c]
			var row_indices := [i,i+1,i+1,i,i,i+1]
			for vertex_index in range(6):
				var p: Vector3 = vertices[vertex_index]
				if data.name == "RacingSurface":
					var row_index: int = row_indices[vertex_index]
					var inner := _v(rows[row_index][-1])
					var across := _v(rows[row_index][0])-inner
					across.y = 0
					var width := across.length()
					across /= width
					builder.set_uv(Vector2(_lap_length*row_index/(rows.size()-1),(p-inner).dot(across)))
					builder.set_uv2(Vector2((_v(_race_line[row_index])-inner).dot(across),width))
				elif data.name == "OuterWall":
					var row_index: int = row_indices[vertex_index]
					var height := p.y - float(rows[row_index][1][1]) if j == 1 else -1.0
					builder.set_uv(Vector2(_lap_length * row_index / (rows.size() - 1), height))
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
