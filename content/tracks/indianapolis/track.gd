@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions retain the imported samples and shared edge vertices.
## Build visuals in the 3D editor too; physics is only needed during play.
var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 1750.0
var _grass_material: ShaderMaterial
var _spectator_bank_material: ShaderMaterial
var _road_material: ShaderMaterial
var _wall_material: ShaderMaterial
var _paving_materials: Dictionary = {}
var _racing_line: Array = []
var _sun: DirectionalLight3D
var _original_sun_rotation: Vector3
var _original_sun_color: Color
var _original_shadow_distance: float
var _world: WorldEnvironment
var _original_environment: Environment
const ASPHALT = preload("res://content/tracks/indianapolis/asphalt.gdshader")
const SPEEDWAY_SKY = preload("res://content/tracks/indianapolis/speedway_sky.gdshader")
const SPECTATOR_BANK = preload("res://content/tracks/indianapolis/spectator_bank.gd")
const SPECTATOR_GROUPS = preload("res://content/tracks/indianapolis/spectator_groups.gd")

func _ready() -> void:
	set_meta("show_pace_car_label",false)
	if not Engine.is_editor_hint():
		_apply_afternoon_light()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/indianapolis/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	_prepare_surface_materials()
	for strip in data.strips:
		_build_strip(strip)
		if strip.name == "PitWall":
			_signal_trough(strip.rows)
		if strip.name == "PitEntryAccess":
			var walkway: Vector3 = $TerraceInfield.walkway_edge()
			$PitStations.build_workstation_apron(_v(strip.rows[0][0]),
				$Grandstands/TowerTerrace,to_local(walkway))
	var bank := SPECTATOR_BANK.build(data)
	_build_strip(bank)
	var mounds := SPECTATOR_BANK.turn_mounds(data)
	for mound in mounds:
		_build_strip(mound)
	var mode := str(get_tree().root.get_meta("roster_selection",{}).get("session_mode","practice"))
	if not Engine.is_editor_hint() and mode in ["practice","qualifying","race"]:
		var weekend := preload("res://content/tracks/indianapolis/race_day.gd").new()
		weekend.name = "RaceDay"
		add_child(weekend)
		weekend.build(bank,mode)
	if not Engine.is_editor_hint() and mode == "race":
		var spectators := SPECTATOR_GROUPS.new()
		spectators.name = "InfieldSpectators"
		spectators.build(bank)
		add_child(spectators)
		for mound in mounds:
			var group := SPECTATOR_GROUPS.new()
			group.name = str(mound.name)+"Spectators"
			group.build(mound,mound.spectator_sites)
			add_child(group)
	if not Engine.is_editor_hint() and preload("res://game/vehicle/indy_road_lookup.gd").enabled():
		var lookup = preload("res://game/vehicle/indy_road_lookup.gd").new()
		lookup.build(get_node("RacingSurface"),self)
		set_meta("ai_road_lookup",lookup)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	var distant_grass := _grass_material.duplicate() as ShaderMaterial
	distant_grass.set_shader_parameter("horizon_fade_m", Vector2(620.0, 2850.0))
	ground.material_override = distant_grass
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	var museum := get_node_or_null("HallOfFameMuseum")
	if museum != null:
		ground.mesh = _ground_with_opening(museum.tunnel_ground_opening(),plane.size*.5)

func _ground_with_opening(opening: Rect2,half_size: Vector2) -> ArrayMesh:
	# Only the visible ground is cut for the Gate 2 approach. The original
	# ground collider continues to support the oval and its grass verges.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := opening.position.x
	var x1 := opening.end.x
	var z0 := opening.position.y
	var z1 := opening.end.y
	for patch in [Vector4(-half_size.x,-half_size.y,x0,half_size.y),
			Vector4(x1,-half_size.y,half_size.x,half_size.y),
			Vector4(x0,-half_size.y,x1,z0),
			Vector4(x0,z1,x1,half_size.y)]:
		var a := Vector3(patch.x,0,patch.y)
		var b := Vector3(patch.z,0,patch.y)
		var c := Vector3(patch.z,0,patch.w)
		var d := Vector3(patch.x,0,patch.w)
		for vertex in [a,b,c,a,c,d]:
			mesh.set_normal(Vector3.UP)
			mesh.add_vertex(vertex)
	return mesh.commit()

func configure_session_lighting(session: Node,timing: Node) -> void:
	var signals := preload("res://content/tracks/indianapolis/race_signals.gd").new()
	signals.name = "RaceSignals"
	add_child(signals)
	signals.configure(session,timing,_road_material,_wall_material)
	if has_node("RaceDay"): $RaceDay.assign_numbers(timing.entries)
	if has_node("RaceDay") and session.session_type == session.SessionType.RACE:
		var crew := preload("res://content/tracks/indianapolis/board_crew.gd").new()
		crew.name = "BoardCrew"
		add_child(crew)
		crew.configure(session,timing.entries,$PitStations.stations)

func _apply_afternoon_light() -> void:
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if _sun != null:
		_original_sun_rotation = _sun.rotation
		_original_sun_color = _sun.light_color
		_original_shadow_distance = _sun.directional_shadow_max_distance
		_sun.rotation_degrees = Vector3(-32, -154, 0)
		_sun.light_color = Color("#fff0db")
		_sun.directional_shadow_max_distance = 450.0
	_world = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _world != null and _world.environment != null:
		_original_environment = _world.environment
		var afternoon := _original_environment.duplicate() as Environment
		afternoon.ambient_light_energy = 0.57
		var sky_material := ShaderMaterial.new()
		sky_material.shader = SPEEDWAY_SKY
		var sky := Sky.new()
		sky.process_mode = Sky.PROCESS_MODE_REALTIME
		sky.sky_material = sky_material
		afternoon.sky = sky
		_world.environment = afternoon

func _exit_tree() -> void:
	if is_instance_valid(_sun):
		_sun.rotation = _original_sun_rotation
		_sun.light_color = _original_sun_color
		_sun.directional_shadow_max_distance = _original_shadow_distance
	if is_instance_valid(_world) and _original_environment != null:
		_world.environment = _original_environment

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _prepare_surface_materials() -> void:
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/reference_paths.json"))
	var racing: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/race_line.json"))
	_racing_line = racing.points
	_road_material = ShaderMaterial.new()
	_road_material.shader = ASPHALT
	_road_material.set_shader_parameter("road_grain",Surfaces.STONE)
	_road_material.set_shader_parameter("racing_surface",true)
	var starts := Vector4.ZERO
	var ends := Vector4.ZERO
	for i in range(4):
		starts[i] = reference.bank_turn_sections[i][0]
		ends[i] = reference.bank_turn_sections[i][1]
	_road_material.set_shader_parameter("turn_starts",starts)
	_road_material.set_shader_parameter("turn_ends",ends)
	_grass_material = ShaderMaterial.new()
	_grass_material.shader = preload("res://content/tracks/indianapolis/grass.gdshader")
	_grass_material.set_shader_parameter("turf_detail",Surfaces.GRASS)
	_grass_material.set_shader_parameter("mowing_strength",0.068)
	_grass_material.set_shader_parameter("mowing_axis",Vector2(1.0,0.33))
	_grass_material.set_shader_parameter("atlas",preload("res://content/tracks/mile_oval/backstraight/material_atlas.png"))
	_spectator_bank_material = _grass_material.duplicate()
	_spectator_bank_material.set_shader_parameter("show_worn_paths",true)
	_spectator_bank_material.set_shader_parameter("worn_paths",SPECTATOR_BANK.path_mask())

func _surface_material(data: Dictionary) -> Material:
	if data.name == "RacingSurface": return _road_material
	if data.name == "InfieldSpectatorBank": return _spectator_bank_material
	if data.colour == "#50643a": return _grass_material
	if data.collision and data.colour in ["#4b4c4b", "#555653"]:
		if not _paving_materials.has(data.colour):
			var material := ShaderMaterial.new()
			material.shader = ASPHALT
			var tone := Vector3(.39,.395,.39) if data.colour == "#555653" else Vector3(.355,.36,.355)
			material.set_shader_parameter("asphalt_tone",tone)
			_paving_materials[data.colour] = material
		return _paving_materials[data.colour]
	var material := _material(data.colour)
	if data.get("double_sided",false): material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

# The 1994 pit rebuild left a narrow signalling trough between concrete walls.
# Follow the imported track-side barrier, including its slight curve at pit exit.
func _signal_trough(source: Array) -> void:
	const GAP := 1.32
	const WIDTH := .36
	var wall := []
	var floor_rows := []
	# Skip the collapsed cap rows. Return the new wall into the existing noses
	# instead of leaving an open channel at either end of the fast lane.
	for i in range(1,source.size()-1):
		var row: Array = source[i]
		var edge := _v(row[1])
		var inward := (edge-_v(row[0])).normalized()
		var offset := GAP * smoothstep(0.0,4.0,float(mini(i-1,source.size()-2-i)))
		var a := edge+inward*offset
		var b := a+inward*WIDTH
		var up := _v(row[2])-edge
		wall.append([_xyz(a),_xyz(b),_xyz(b+up),_xyz(a+up),_xyz(a)])
		# Represent the recessed bottom in shade above the continuous pit pavement.
		floor_rows.append([_xyz(edge+Vector3.UP*.055),_xyz(a+Vector3.UP*.055)])
	wall.push_front([wall[0][0],wall[0][0],wall[0][0],wall[0][0],wall[0][0]])
	wall.append([wall[-1][0],wall[-1][0],wall[-1][0],wall[-1][0],wall[-1][0]])
	_build_strip({"name":"PitWallReturn","rows":wall,"colour":"#ddd9cf","collision":true,"double_sided":true})
	_build_strip({"name":"SignalTrough","rows":floor_rows,"colour":"#514f49","collision":false,"double_sided":true})

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	if data.name in ["OuterWall","InnerWall","PitWall","PitWallReturn"]:
		var wall := Surfaces.painted_wall(Color(data.colour))
		if data.name == "OuterWall": _wall_material = wall
		Surfaces.build_strip(builder,data,"indianapolis",wall)
	else:
		builder.set_material(_surface_material(data))
		var racing_surface: bool = data.name == "RacingSurface"
		var spectator_bank: bool = data.name == "InfieldSpectatorBank"
		var bricks: bool = data.name == "YardOfBricks"
		if bricks:
			var brick_material := ShaderMaterial.new()
			brick_material.shader = preload("res://content/tracks/indianapolis/bricks.gdshader")
			builder.set_material(brick_material)
		var uv_origin := _v(rows[0][0])
		var uv_forward := (_v(rows[1][0])-uv_origin).normalized()
		var uv_across := (_v(rows[0][-1])-uv_origin).normalized()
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
					builder.set_uv(Vector2(p.x,p.z))
					if racing_surface:
						var row_index: int = row_indices[vertex_index]
						var edge := _v(rows[row_index][-1])
						var outward := _v(rows[row_index][0])-edge
						outward.y = 0
						var width := outward.length()
						outward /= width
						builder.set_uv(Vector2(4023.36*row_index/(rows.size()-1),(p-edge).dot(outward)))
						builder.set_uv2(Vector2((_v(_racing_line[row_index])-edge).dot(outward),width))
					if spectator_bank:
						var station := lerpf(data.start_m,data.end_m,float(row_indices[vertex_index])/(rows.size()-1))
						var depth := j+int(vertex_index in [1,4,5])
						builder.set_uv2((Vector2(station,depth)-SPECTATOR_BANK.PATH_ORIGIN)/SPECTATOR_BANK.PATH_AREA)
					if bricks:
						builder.set_uv(Vector2((p-uv_origin).dot(uv_forward),(p-uv_origin).dot(uv_across)))
					builder.add_vertex(p)
	builder.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = data.name
	instance.mesh = builder.commit()
	add_child(instance)
	if data.collision and not Engine.is_editor_hint():
		instance.create_trimesh_collision()
		if data.name == "RacingSurface":
			preload("res://content/tracks/indianapolis/road_collision.gd").apply(instance)
			# This mesh contains only the road skin; barriers are separate bodies.
			# Vehicle contact handling can verify spurious lateral triangle-edge
			# normals against the walkable face before applying a wall impulse.
			instance.get_child(0).set_meta("drivable_surface",true)
		if data.get("double_sided",false):
			var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
			shape.backface_collision = true

func _xyz(p: Vector3) -> Array:
	return [p.x,p.y,p.z]

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
