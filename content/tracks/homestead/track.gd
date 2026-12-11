@tool
extends Node3D
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
const TurfBlades := preload("res://content/tracks/homestead/turf_blades.gd")

var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 1100.0
var _road_material: ShaderMaterial
var _paved_material: ShaderMaterial
var _apron_material: ShaderMaterial
var _wall_material: ShaderMaterial
var _verge_material: ShaderMaterial
var _turf_blades: TurfBlades
var _road_distances := PackedFloat32Array()
var _corner_weights := PackedFloat32Array()

func _ready() -> void:
	_configure_environment()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/geometry.json"))
	_prepare_materials(data)
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://content/tracks/homestead/tv_cameras.gd").new(data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	_turf_blades = TurfBlades.new()
	_turf_blades.name = "TurfBlades"
	add_child(_turf_blades)
	for strip in data.strips:
		_build_strip(strip)
	var pit_wall = preload("res://content/tracks/homestead/pit_wall.gd").new()
	pit_wall.name = "FrontstretchPitWall"
	add_child(pit_wall)
	pit_wall.build(data, _verge_material, _turf_blades)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	var ground_material := _turf_material(Color("657b43"), Color("7c7f48"))
	ground.material_override = ground_material
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	var infield = preload("res://content/tracks/homestead/infield.gd").new()
	infield.name = "HomesteadInfield"
	add_child(infield)
	infield.build(_turf_blades, ground.position.y)
	_turf_blades.build(ground_material, _verge_material)
	var victory_lane = preload("res://content/tracks/homestead/victory_lane.gd").new()
	victory_lane.name = "VictoryLane"
	add_child(victory_lane)
	victory_lane.build()
	var pit_garages = preload("res://content/tracks/homestead/pit_garages.gd").new()
	pit_garages.name = "PitGarageTerraces"
	add_child(pit_garages)
	pit_garages.build()
	var stands = preload("res://content/tracks/homestead/grandstand.gd").new()
	stands.name = "MainGrandstand"
	add_child(stands)
	stands.build()
	var fence = preload("res://content/tracks/homestead/catchfence.gd").new()
	fence.name = "OuterCatchFence"
	add_child(fence)
	fence.build(data)
	var palms = preload("res://content/tracks/homestead/palms.gd").new()
	palms.name = "BackstretchPalms"
	add_child(palms)
	palms.build(data)
	var flags = preload("res://content/tracks/homestead/backstretch_flags.gd").new()
	flags.name = "BackstretchFlags"
	add_child(flags)
	flags.build(data)
	var service_area = preload("res://content/tracks/homestead/backstretch_service_area.gd").new()
	service_area.name = "BackstretchServiceArea"
	add_child(service_area)
	service_area.build(data)
	var details = preload("res://content/tracks/homestead/trackside_details.gd").new()
	details.name = "TracksideDetails"
	add_child(details)
	details.build(data, victory_lane, infield.PADDOCK_ELEVATION)
	_wall_lettering(data)
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/session.json"))
	var stations = preload("res://content/tracks/homestead/pit_stations.gd").new()
	stations.name = "PitStations"
	stations.outline_material = _paved_material.duplicate()
	stations.outline_material.set_shader_parameter("stall_paint",true)
	add_child(stations)
	for box in session.pit_boxes:
		var label := Label3D.new()
		label.text = str(session.pit_boxes.find(box)+1)
		label.position = _v(box.position)+Vector3.UP*.04
		label.rotation_degrees = Vector3(-90,float(box.heading_deg),0)
		label.pixel_size = .045
		label.modulate = Color(.91,.88,.80,.82)
		label.outline_size = 5
		label.outline_modulate = Color(.15,.15,.14,.62)
		add_child(label)

func _configure_environment() -> void:
	var world := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world == null or world.environment == null: return
	world.environment = world.environment.duplicate()
	var sky := Sky.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/homestead/florida_sky.gdshader")
	sky.sky_material = material
	world.environment.sky = sky
	world.environment.ambient_light_color = Color("d8e4e7")
	world.environment.ambient_light_energy = .55
	var sun := get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.light_energy = .85
		sun.rotation_degrees = Vector3(-40,155,0)

func _prepare_materials(data: Dictionary) -> void:
	_verge_material = _turf_material(Color("647d41"), Color("7e8547"))
	_road_material = ShaderMaterial.new()
	_road_material.shader = preload("res://content/tracks/homestead/asphalt.gdshader")
	_paved_material = _road_material.duplicate()
	_paved_material.set_shader_parameter("racing_surface",false)
	_paved_material.set_shader_parameter("pavement_color",Vector3(.42,.42,.39))
	_apron_material = _paved_material.duplicate()
	_apron_material.set_shader_parameter("apron_repairs",true)
	_wall_material = ShaderMaterial.new()
	_wall_material.shader = preload("res://content/tracks/homestead/wall.gdshader")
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

func _wall_lettering(data: Dictionary) -> void:
	var rows: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall": rows = strip.rows
	for target in [-180.0,145.0]:
		var nearest := 0
		var best := INF
		for i in range(rows.size()):
			var p := _v(rows[i][1])
			if p.z > 180 and absf(p.x-target) < best:
				best = absf(p.x-target)
				nearest = i
		var p := _v(rows[nearest][1])
		var outward := (_v(rows[nearest][0])-p).normalized()
		var label := Label3D.new()
		label.name = "WallSpeedwayName"
		label.text = "HOMESTEAD-MIAMI SPEEDWAY"
		label.font_size = 128
		label.pixel_size = .006
		label.outline_size = 0
		label.modulate = Color("214b4c")
		label.position = p+Vector3.UP*.65-outward*.018
		label.basis = Basis(Vector3.UP,atan2(-outward.x,-outward.z))
		add_child(label)

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _turf_material(base: Color, dry: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/homestead/ground_surface.gdshader")
	material.set_shader_parameter("surface_kind",1)
	material.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	material.set_shader_parameter("base_color",base)
	material.set_shader_parameter("secondary_color",dry)
	return material

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := _material(data.colour)
	if data.get("double_sided",false):
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	builder.set_material(mat)
	if data.name == "RacingSurface": builder.set_material(_road_material)
	if data.name == "Apron": builder.set_material(_apron_material)
	if data.name in ["PitRoad","PitExitRoad","PitExitConnector","PitExitMerge","PitEntryRoad","PitEntryApproach","PitEntryConnector","PitLaneInnerApron","PitCanopyPad"]: builder.set_material(_paved_material)
	var is_verge: bool = data.name in ["GroundPitExitVerge","GroundPitEntryVerge","GroundInnerWallVerge"]
	if is_verge:
		builder.set_material(_verge_material)
	if data.name in ["OuterWall","InnerWall","InnerWallCaps"]: builder.set_material(_wall_material)
	var wall_distance := 0.0
	for i in range(rows.size()-1):
		if i > 0: wall_distance += _v(rows[i][0]).distance_to(_v(rows[i-1][0]))
		for j in range(rows[i].size()-1):
			var a := _v(rows[i][j])
			var b := _v(rows[i+1][j])
			var c := _v(rows[i+1][j+1])
			var d := _v(rows[i][j+1])
			if is_verge:
				_turf_blades.add_verge(a, b, c, d)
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
				elif data.name == "Apron":
					var edge := _v(rows[row_index][0])
					var across := Vector2(p.x-edge.x,p.z-edge.z)
					builder.set_uv(Vector2(_road_distances[row_index],across.length()))
				elif data.name == "OuterWall":
					builder.set_uv(Vector2(_road_distances[row_index],p.y-float(rows[row_index][1][1])))
					builder.set_uv2(Vector2(0.0,1.0 if j == 1 else 0.0))
				elif data.name in ["InnerWall","InnerWallCaps"]:
					var distance := wall_distance
					if row_index > i: distance += _v(rows[i+1][0]).distance_to(_v(rows[i][0]))
					builder.set_uv(Vector2(distance,p.y-float(rows[row_index][0][1])))
					# Only the inner pit-lane straight has bare concrete. Keep this
					# flag constant across each quad, including its upper cap.
					builder.set_uv2(Vector2(1.0 if data.name == "InnerWall" and float(data.sample_distances_m[i]) >= 2168.184386 else 0.0,0))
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
		if data.name in ["RacingSurface","Apron","PitRoad","PitExitRoad","PitExitConnector","PitExitMerge","PitEntryRoad","PitEntryApproach","PitEntryConnector","PitLaneInnerApron","PitCanopyPad","GroundPitExitVerge","GroundPitEntryVerge","GroundInnerWallVerge"]:
			# This mesh contains only the road skin; barriers are separate bodies.
			# Vehicle contact handling can verify spurious lateral triangle-edge
			# normals against the walkable face before applying a wall impulse.
			instance.get_child(0).set_meta("drivable_surface",true)
		if data.get("double_sided",false):
			var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
			shape.backface_collision = true

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])


