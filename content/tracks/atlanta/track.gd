@tool
extends Node3D
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
var camera_positions: Array = []
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 1100.0

var _road_material: ShaderMaterial
var _paved_material: ShaderMaterial
var _wall_material: ShaderMaterial
var _road_distances := PackedFloat32Array()
var _corner_weights := PackedFloat32Array()

func _ready() -> void:
	_configure_environment()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/geometry.json"))
	_prepare_materials(data)
	camera_positions = data.cameras
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	for strip in data.strips:
		_build_strip(strip)
	var stand = preload("res://content/tracks/atlanta/grandstand.gd").new()
	stand.name = "MainGrandstand"
	add_child(stand)
	stand.build(data)
	var turn_three = preload("res://content/tracks/atlanta/turn_three_grandstand.gd").new()
	turn_three.name = "TurnThreeGrandstand"
	add_child(turn_three)
	turn_three.build(data)
	var backstretch = preload("res://content/tracks/atlanta/backstretch_grandstand.gd").new()
	backstretch.name = "BackstretchGrandstand"
	add_child(backstretch)
	backstretch.build()
	var floodlights = preload("res://content/tracks/atlanta/floodlights.gd").new()
	floodlights.name = "Floodlights"
	add_child(floodlights)
	floodlights.build(data,self)
	var infield = preload("res://content/tracks/atlanta/infield.gd").new()
	infield.name = "InfieldSurfaces"
	add_child(infield)
	var buildings = preload("res://content/tracks/atlanta/infield_buildings.gd").new()
	buildings.name = "InfieldBuildings"
	add_child(buildings)
	var towers = preload("res://content/tracks/atlanta/timing_towers.gd").new()
	towers.name = "TimingTowers"
	add_child(towers)
	towers.build(data)
	var fence = preload("res://content/tracks/homestead/catchfence.gd").new()
	fence.name = "OuterCatchFence"
	add_child(fence)
	fence.build(data)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/homestead/ground_surface.gdshader")
	grass.set_shader_parameter("base_color",Color("697648"))
	grass.set_shader_parameter("secondary_color",Color("85835b"))
	ground.material_override = grass
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/session.json"))
	var pit_stations = preload("res://content/tracks/atlanta/pit_stations.gd").new()
	pit_stations.name = "PitStations"
	add_child(pit_stations)
	for box in session.pit_boxes:
		var label := Label3D.new()
		label.text = str(session.pit_boxes.find(box)+1)
		label.position = _v(box.position)+Vector3.UP*.04
		label.rotation_degrees = Vector3(-90,float(box.heading_deg),0)
		label.pixel_size = .045
		add_child(label)

func _configure_environment() -> void:
	var world := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world == null or world.environment == null: return
	world.environment = world.environment.duplicate()
	var sky := Sky.new()
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color("5786af")
	material.sky_horizon_color = Color("becbd0")
	sky.sky_material = material
	world.environment.sky = sky
	world.environment.ambient_light_color = Color("e1e5e7")
	world.environment.ambient_light_energy = .55
	var sun := get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.light_energy = .85
		sun.rotation_degrees = Vector3(-40,155,0)

func _prepare_materials(data: Dictionary) -> void:
	_road_material = ShaderMaterial.new()
	_road_material.shader = preload("res://content/tracks/atlanta/asphalt.gdshader")
	_paved_material = _road_material.duplicate()
	_paved_material.set_shader_parameter("racing_surface",false)
	_wall_material = ShaderMaterial.new()
	_wall_material.shader = preload("res://content/tracks/atlanta/wall.gdshader")
	var rows: Array = data.strips[0].rows
	var centers: Array[Vector3] = []
	for row in rows: centers.append((_v(row[0])+_v(row[-1]))*.5)
	_road_distances.append(0)
	for i in range(1,centers.size()):
		_road_distances.append(_road_distances[-1]+centers[i].distance_to(centers[i-1]))
	var count := centers.size()-1
	for i in range(centers.size()):
		var before := centers[posmod(i-8,count)]
		var p := centers[i]
		var after := centers[(i+8)%count]
		var a := Vector2(p.x-before.x,p.z-before.z)
		var b := Vector2(after.x-p.x,after.z-p.z)
		var curvature := absf(a.angle_to(b))/maxf((a.length()+b.length())*.5,.01)
		_corner_weights.append(clampf(curvature*195,0,1))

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
	if data.name == "RacingSurface": builder.set_material(_road_material)
	if data.name in ["Apron","PitRoad"]: builder.set_material(_paved_material)
	if data.name in ["OuterWall","InnerWall","InnerPitWall"]: builder.set_material(_wall_material)
	var wall_distances := PackedFloat32Array([0.0])
	if data.name in ["InnerWall","InnerPitWall"]:
		for i in range(1,rows.size()):
			wall_distances.append(wall_distances[-1]+_v(rows[i][0]).distance_to(_v(rows[i-1][0])))
	if data.name in ["PitGrassVerge","Turns12GrassVerge","Turns34GrassVerge"]:
		var grass := ShaderMaterial.new()
		grass.shader = preload("res://content/tracks/homestead/ground_surface.gdshader")
		grass.set_shader_parameter("base_color",Color("697648"))
		grass.set_shader_parameter("secondary_color",Color("85835b"))
		builder.set_material(grass)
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
					var inner := _v(rows[row_index][-1])
					var across := _v(rows[row_index][0])-inner
					across.y = 0
					var width := across.length()
					builder.set_uv(Vector2(_road_distances[row_index],(p-inner).dot(across/width)))
					builder.set_uv2(Vector2(_corner_weights[row_index],width))
				elif data.name in ["OuterWall","InnerWall","InnerPitWall"]:
					var distance: float = wall_distances[row_index] if data.name in ["InnerWall","InnerPitWall"] else _road_distances[row_index]
					builder.set_uv(Vector2(distance,p.y-float(rows[row_index][1][1])))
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


