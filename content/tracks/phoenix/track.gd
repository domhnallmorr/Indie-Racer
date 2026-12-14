@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
var camera_positions: Array = []
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 800.0
var _stations: Array = []

func _ready() -> void:
	_configure_desert_environment()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/geometry.json"))
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/banking.json"))
	for sample in banking.samples: _stations.append(float(sample.distance_m))
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/source.json"))
	_stations.append(float(source.source_reference_length_m))
	camera_positions = data.cameras
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	for strip in data.strips:
		_build_strip(strip)
	var scenery := Node3D.new()
	scenery.name = "InfieldAndFence"
	scenery.set_script(preload("res://content/tracks/phoenix/scenery.gd"))
	add_child(scenery)
	scenery.build(data)
	var suites := Node3D.new()
	suites.name = "Turn1Suites"
	suites.set_script(preload("res://content/tracks/phoenix/turn1_suites.gd"))
	add_child(suites)
	suites.build(data)
	var stands := Node3D.new()
	stands.name = "FrontStraightGrandstands"
	stands.set_script(preload("res://content/tracks/phoenix/front_grandstands.gd"))
	add_child(stands)
	stands.build(data)
	var turn2 := Node3D.new()
	turn2.name = "Turn2Grandstand"
	turn2.set_script(preload("res://content/tracks/phoenix/turn2_grandstand.gd"))
	add_child(turn2)
	turn2.build(data)
	var bridge := Node3D.new()
	bridge.name = "Turn4BridgeAndBank"
	bridge.set_script(preload("res://content/tracks/phoenix/turn4_bridge.gd"))
	add_child(bridge)
	bridge.build()
	var backstretch_bank := Node3D.new()
	backstretch_bank.name = "BackstretchBankAndStands"
	backstretch_bank.set_script(preload("res://content/tracks/phoenix/backstretch_bank.gd"))
	add_child(backstretch_bank)
	backstretch_bank.build(data)
	var hill := Node3D.new()
	hill.name = "Turn4Hill"
	hill.set_script(preload("res://content/tracks/phoenix/turn4_hill.gd"))
	add_child(hill)
	hill.build()
	var backstretch_hill := Node3D.new()
	backstretch_hill.name = "BackstretchHill"
	backstretch_hill.set_script(preload("res://content/tracks/phoenix/turn4_hill.gd"))
	backstretch_hill.hill_center = Vector3(-100, 0, -365)
	backstretch_hill.hill_basis = Basis.IDENTITY
	backstretch_hill.hill_width = 340.0
	backstretch_hill.hill_depth = 145.0
	backstretch_hill.hill_height = 38.0
	backstretch_hill.broad_ridge = true
	backstretch_hill.far_end_extension = Vector2(-110, 65)
	backstretch_hill.terrain_seed = 2202
	backstretch_hill.shrub_count = 1500
	add_child(backstretch_hill)
	backstretch_hill.build()
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	var desert_ground := ShaderMaterial.new()
	desert_ground.shader = preload("res://content/tracks/phoenix/desert_ground.gdshader")
	ground.material_override = desert_ground
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/session.json"))
	var pit_stations := Node3D.new()
	pit_stations.name = "PitStations"
	pit_stations.set_script(preload("res://content/tracks/phoenix/pit_stations.gd"))
	add_child(pit_stations)
	for box in session.pit_boxes:
		var label := Label3D.new()
		label.text = str(session.pit_boxes.find(box)+1)
		label.position = _v(box.position)+Vector3.UP*.04
		label.rotation_degrees = Vector3(-90,float(box.heading_deg),0)
		label.pixel_size = .045
		add_child(label)

func _configure_desert_environment() -> void:
	var world := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world == null or world.environment == null:
		return
	# Duplicate the shared environment so other tracks retain their own sky.
	world.environment = world.environment.duplicate()
	world.environment.sky = preload("res://content/tracks/phoenix/desert_sky.tres")

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _groove_centres(rows: Array) -> PackedFloat32Array:
	# The closed reference line is sampled uniformly in lap station.
	var line: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/ai/race_line.json")).points
	var centres := PackedFloat32Array()
	for i in range(rows.size()):
		var sample := float(_stations[i]) / float(_stations.back()) * (line.size() - 1)
		var index := mini(floori(sample), line.size() - 2)
		var point := _v(line[index]).lerp(_v(line[index + 1]), sample - index)
		var outer := _v(rows[i][0])
		var across := _v(rows[i].back()) - outer
		centres.append((point - outer).dot(across) / across.length_squared())
	return centres

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var centres := _groove_centres(rows) if data.name == "RacingSurface" else PackedFloat32Array()
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat: Material = _material(data.colour)
	if data.name in ["RacingSurface", "Apron", "PitRoad", "PitOutPaved"]:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://content/tracks/phoenix/road_asphalt.gdshader")
		mat.set_shader_parameter("racing_surface", data.name == "RacingSurface")
		if data.name == "RacingSurface":
			mat.set_shader_parameter("lap_length", float(_stations.back()))
			mat.set_shader_parameter("aggregate_scan", preload("res://content/tracks/phoenix/textures/asphalt_track_diffuse.jpg"))
			mat.set_shader_parameter("aggregate_normal", preload("res://content/tracks/phoenix/textures/asphalt_track_nor_gl.jpg"))
			mat.set_shader_parameter("aggregate_roughness", preload("res://content/tracks/phoenix/textures/asphalt_track_rough.jpg"))
	elif data.name in ["PitOutGrass", "PitOutInfieldGrass"]:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://content/tracks/phoenix/grass.gdshader")
		mat.set_shader_parameter("turf_detail",Surfaces.GRASS)
	elif data.name == "OuterWall":
		mat = ShaderMaterial.new()
		mat.shader = preload("res://content/tracks/phoenix/blue_wall.gdshader")
		mat.set_shader_parameter("concrete_color", preload("res://content/tracks/phoenix/textures/concrete_wall_006_diffuse.jpg"))
		mat.set_shader_parameter("concrete_normal", preload("res://content/tracks/phoenix/textures/concrete_wall_006_nor_gl.jpg"))
		mat.set_shader_parameter("concrete_roughness", preload("res://content/tracks/phoenix/textures/concrete_wall_006_rough.jpg"))
	if data.get("double_sided",false) and mat is StandardMaterial3D:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	builder.set_material(mat)
	var wall_distance := 0.0
	for i in range(rows.size()-1):
		var segment := _v(rows[i][0]).distance_to(_v(rows[i+1][0]))
		var cross_distance := 0.0
		for j in range(rows[i].size()-1):
			var a := _v(rows[i][j])
			var b := _v(rows[i+1][j])
			var c := _v(rows[i+1][j+1])
			var d := _v(rows[i][j+1])
			var face_width := a.distance_to(d)
			var points := [a, b, c, d]
			for corner in [0,2,1,0,3,2]:
				var p: Vector3 = points[corner]
				var next_row: bool = corner == 1 or corner == 2
				var row_index: int = i + (1 if next_row else 0)
				var column: int = j + (1 if corner >= 2 else 0)
				if data.name == "OuterWall":
					builder.set_smooth_group(j)
					builder.set_uv(Vector2(wall_distance + (segment if next_row else 0.0), cross_distance + (face_width if column > j else 0.0)))
					builder.set_uv2(Vector2(0.0, p.y - float(rows[row_index][1][1])))
				else:
					builder.set_uv(Vector2(p.x,p.z))
				if data.name == "RacingSurface":
					builder.set_uv2(Vector2(_stations[row_index], float(column) / (rows[row_index].size()-1)))
					builder.set_color(Color(centres[row_index], 1, 1))
				builder.add_vertex(p)
			cross_distance += face_width
		wall_distance += segment
	builder.generate_normals()
	if data.name in ["RacingSurface", "OuterWall"]:
		builder.generate_tangents()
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


