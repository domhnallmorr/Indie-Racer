@tool
extends Node3D
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
var camera_positions: Array = []
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 800.0

func _ready() -> void:
	_configure_desert_environment()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/geometry.json"))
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
	var bridge := Node3D.new()
	bridge.name = "Turn4BridgeAndBank"
	bridge.set_script(preload("res://content/tracks/phoenix/turn4_bridge.gd"))
	add_child(bridge)
	bridge.build()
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

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := _material(data.colour)
	if data.get("double_sided",false):
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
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


