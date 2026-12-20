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

const RACE_REFERENCE_LAP_SECONDS := 24.18
const NIGHT_PROGRESS := 0.78
const LIGHTING_UPDATE_STEP := 0.002

var _road_material: ShaderMaterial
var _paved_material: ShaderMaterial
var _wall_material: ShaderMaterial
var _road_distances := PackedFloat32Array()
var _corner_weights := PackedFloat32Array()
var _groove_fractions := PackedFloat32Array()
var _environment: Environment
var _sky_material: ShaderMaterial
var _sun: DirectionalLight3D
var _floodlights: Node3D
var _main_grandstand: Node3D
var _lighting_session: Node
var _lap_timing: Node
var _lighting_duration := 0.0
var _lighting_progress := 0.0

func _ready() -> void:
	set_process(false)
	_configure_environment()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/geometry.json"))
	_floodlights = preload("res://content/tracks/atlanta/floodlights.gd").new()
	_floodlights.prepare_lighting(data)
	_prepare_materials(data)
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://content/tracks/atlanta/tv_cameras.gd").new(data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	var pit_wall_back_z := 0.0
	for strip in data.strips:
		_build_strip(strip)
		if strip.name == "OuterWall":
			_build_grandstand_paving(strip.rows)
			_build_flag_stand(strip.rows[0])
		elif strip.name == "InnerPitWall":
			pit_wall_back_z = float(strip.rows[strip.rows.size()/2][1][2])
	_main_grandstand = preload("res://content/tracks/atlanta/grandstand.gd").new()
	_main_grandstand.name = "MainGrandstand"
	add_child(_main_grandstand)
	_main_grandstand.build(data)
	var turn_three = preload("res://content/tracks/atlanta/turn_three_grandstand.gd").new()
	turn_three.name = "TurnThreeGrandstand"
	add_child(turn_three)
	turn_three.build(data)
	var backstretch = preload("res://content/tracks/atlanta/backstretch_grandstand.gd").new()
	backstretch.name = "BackstretchGrandstand"
	add_child(backstretch)
	backstretch.build(_paved_material)
	_floodlights.name = "Floodlights"
	add_child(_floodlights)
	_floodlights.build(data,self)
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
	var grass := preload("res://content/tracks/atlanta/turf.tres")
	ground.material_override = grass
	add_child(ground)
	var tree_line = preload("res://content/tracks/atlanta/turn_tree_line.gd").new()
	tree_line.name = "TurnTreeLine"
	add_child(tree_line)
	tree_line.build(data, ground.position.y)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()
	var pit_stations = preload("res://content/tracks/atlanta/pit_stations.gd").new()
	pit_stations.name = "PitStations"
	add_child(pit_stations)
	var infield = preload("res://content/tracks/atlanta/infield.gd").new()
	infield.name = "InfieldSurfaces"
	add_child(infield)
	infield.build(pit_stations.stations, pit_wall_back_z)
	var apron_details = preload("res://content/tracks/atlanta/pit_apron_details.gd").new()
	apron_details.name = "PitApronDetails"
	add_child(apron_details)
	apron_details.build(pit_stations.stations)

func _configure_environment() -> void:
	var world := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world == null or world.environment == null: return
	_environment = world.environment.duplicate()
	world.environment = _environment
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = preload("res://content/tracks/atlanta/georgia_sky.gdshader")
	sky.sky_material = _sky_material
	_environment.sky = sky
	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_environment.fog_depth_begin = 160.0
	_environment.fog_depth_end = 2100.0
	_environment.fog_density = .82
	_environment.fog_sky_affect = 0.0
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	_apply_lighting(0.0)

func configure_session_lighting(session: Node, timing: Node) -> void:
	if _environment == null or session.session_type not in [session.SessionType.RACE, session.SessionType.PRACTICE]:
		return
	_lighting_session = session
	_lap_timing = timing
	if session.session_type == session.SessionType.RACE:
		_lighting_duration = RACE_REFERENCE_LAP_SECONDS * session.race_laps
	else:
		_lighting_duration = session.practice_duration_seconds
	session.finished.connect(_finish_lighting)
	if _lighting_duration > 0.0 and session.status != session.Status.FINISHED:
		set_process(true)
	else:
		_finish_lighting()

func _process(_delta: float) -> void:
	if _lighting_session.status != _lighting_session.Status.RUNNING:
		return
	var elapsed: float = _lap_timing.clock if _lighting_session.session_type == _lighting_session.SessionType.RACE else (
		_lighting_session.practice_duration_seconds - _lighting_session.remaining_seconds)
	var progress := minf(elapsed / _lighting_duration, NIGHT_PROGRESS)
	if progress >= NIGHT_PROGRESS:
		_finish_lighting()
	elif progress >= _lighting_progress + LIGHTING_UPDATE_STEP:
		_apply_lighting(progress)

func _finish_lighting() -> void:
	if _lighting_progress < NIGHT_PROGRESS:
		_apply_lighting(NIGHT_PROGRESS)
	set_process(false)

func _apply_lighting(progress: float) -> void:
	_lighting_progress = progress
	var sunset := smoothstep(0.0, 0.48, progress)
	var night := smoothstep(0.40, NIGHT_PROGRESS, progress)
	var horizon := Color("d3e2ea").lerp(Color("ffb57d"), sunset).lerp(Color("293654"), night)
	_sky_material.set_shader_parameter("horizon",horizon)
	_sky_material.set_shader_parameter("zenith",Color("326fb0").lerp(Color("445986"), sunset).lerp(Color("080e22"), night))
	_sky_material.set_shader_parameter("ground",Color("2c3029").lerp(Color("101523"), night))
	_sky_material.set_shader_parameter("cloud_base",Color("acbfce").lerp(Color("977583"),sunset).lerp(Color("1d2943"),night))
	_sky_material.set_shader_parameter("cloud_top",Color("fffdfa").lerp(Color("ffd1a0"),sunset).lerp(Color("384460"),night))
	_environment.fog_light_color = horizon
	_environment.fog_light_energy = lerpf(.76,.44,night)
	_environment.ambient_light_color = Color("cedff6").lerp(Color("b2c5e9"), night)
	_environment.ambient_light_energy = lerpf(0.48, 0.18, night)
	if _sun != null:
		_sun.rotation_degrees = Vector3(lerpf(-40.0, 2.0, sunset), lerpf(155.0, 180.0, sunset), 0.0)
		_sun.light_color = Color("fff3df").lerp(Color("ffad70"), sunset)
		_sun.light_energy = lerpf(1.05, 0.44, sunset) * (1.0 - night)
		_sun.visible = night < 1.0
	if _main_grandstand != null:
		_main_grandstand.set_night_lighting(smoothstep(0.43, 0.69, progress), night)
	if _floodlights != null:
		var intensity := smoothstep(0.42, 0.67, progress)
		_floodlights.set_intensity(intensity)
		for material in [_road_material, _paved_material, _wall_material]:
			material.set_shader_parameter("floodlight_intensity", intensity)

func _prepare_materials(data: Dictionary) -> void:
	_road_material = ShaderMaterial.new()
	_road_material.shader = preload("res://content/tracks/atlanta/asphalt.gdshader")
	_road_material.set_shader_parameter("aggregate",preload("res://content/tracks/kansas/textures/asphalt.png"))
	_paved_material = _road_material.duplicate()
	_paved_material.set_shader_parameter("racing_surface",false)
	_wall_material = ShaderMaterial.new()
	_wall_material.shader = preload("res://content/tracks/atlanta/wall.gdshader")
	_wall_material.set_shader_parameter("concrete",preload("res://content/tracks/kansas/textures/concrete.png"))
	var rows: Array = data.strips[0].rows
	_groove_fractions = Surfaces.groove_fractions(rows,"atlanta")
	var centers: Array[Vector3] = []
	for row in rows:
		centers.append((_v(row[0])+_v(row[-1]))*.5)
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

func _build_flag_stand(finish_wall: Array) -> void:
	# The imported wall starts at lap distance zero, centered on the finish stripe.
	var inner_top := _v(finish_wall[2])
	var outer_top := _v(finish_wall[3])
	var outward := ((outer_top-inner_top)*Vector3(1,0,1)).normalized()
	var stand = preload("res://content/tracks/atlanta/flag_stand.gd").new()
	stand.name = "FlagStand"
	add_child(stand)
	stand.build(outer_top, outward)

func _build_grandstand_paving(wall: Array) -> void:
	var frontstretch: Array = []
	var turn_three: Array = []
	var backstretch: Array = []
	var bank_start := 0
	var bank_end := 0
	for i in range(wall.size()-1):
		var row: Array = wall[i]
		var outer := _v(row[0])
		var inner := _v(row[1])
		var outward := ((outer-inner)*Vector3(1,0,1)).normalized()
		if outer.z > 50.0 and inner.x >= -464.0 and inner.x <= 253.0:
			if inner.x > 0:
				bank_start = i
			# Allow for the wider, straight Turn 4 suite block behind the curved seats.
			var depth := lerpf(62.0, 56.0, smoothstep(-365.0, -343.0, inner.x))
			var rear := outer+outward*depth
			var toe := outer+outward*16.0
			var front := outer+outward*7.0
			frontstretch.append([[rear.x, -.14, rear.z], [toe.x, -.14, toe.z],
				[front.x, maxf(-.14, outer.y-1.6), front.z], row[0]])
		elif outer.x < -258.0 and outer.z < 10.0:
			var rear := outer+outward*64.0
			var toe := outer+outward*10.0
			turn_three.append([[rear.x, -.14, rear.z], [toe.x, -.14, toe.z], row[0]])
		elif outer.z < -250.0 and absf(outer.x) < 241.0:
			if backstretch.is_empty():
				bank_end = i
			# Terminate inside the paved bank slope so the two surfaces meet.
			backstretch.append([[outer.x, -.14, -269.0], row[0]])
	# The frontstretch straddles the start/finish seam in the imported samples.
	frontstretch.sort_custom(func(a: Array, b: Array) -> bool: return a[-1][0] < b[-1][0])
	_build_paving_strip("FrontstretchPaving", frontstretch)
	_build_paving_strip("TurnThreePaving", turn_three)
	_build_paving_strip("BackstretchPaving", backstretch)
	_build_turns12_bank(wall.slice(bank_start,bank_end+1))

func _build_turns12_bank(wall: Array) -> void:
	var rows: Array = []
	var start_x := _v(wall.front()[0]).x
	var end_x := _v(wall.back()[0]).x
	for sample in wall:
		var edge := _v(sample[0])
		var inner := _v(sample[1])
		var outward := ((edge-inner)*Vector3(1,0,1)).normalized()
		# Match the paved cross-sections at both shared wall samples.
		var blend := smoothstep(start_x if edge.z > 0 else end_x, 300.0, edge.x)
		var row: Array = []
		# A narrow shoulder carries the light poles. Round the slope into
		# the flat turf, sinking the last sample just below the ground plane.
		for i in range(12,-1,-1):
			var t := i/12.0
			var offset := 3.6 + t*2.7*(edge.y+.2)
			var slope := outward*offset
			slope.y = lerpf(-.08, -.24-edge.y, smoothstep(0.0,1.0,t))
			var apron := outward*(7.0+9.0*t)
			apron.y = lerpf(-1.6,-.14-edge.y,t)
			if edge.z < 0:
				apron = Vector3(0,-.14-edge.y,-269.0-edge.z)*(.35+.65*t)
			var point := edge+apron.lerp(slope,blend)
			row.append([point.x,point.y,point.z])
		row.append(sample[0])
		rows.append(row)
	_build_strip({"name":"Turns12GrassBank","rows":rows,"collision":false}, preload("res://content/tracks/atlanta/turf.tres"))

func _build_paving_strip(label: String, rows: Array) -> void:
	# Close the ends of the sloped apron down to the surrounding ground.
	var ground_row := func(row: Array) -> Array:
		return row.map(func(point: Array) -> Array: return [point[0], -.2, point[2]])
	rows.push_front(ground_row.call(rows[0]))
	rows.append(ground_row.call(rows[-1]))
	_build_strip({"name":label, "rows":rows, "collision":false}, _paved_material)

func _build_strip(data: Dictionary, mat: Material = null) -> void:
	var rows: Array = data.rows
	if mat == null:
		var base_material := _material(data.colour)
		if data.get("double_sided",false):
			base_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat = base_material
	if data.name == "RacingSurface": mat = _road_material
	if data.name in ["Apron","Turn4Apron","FrontstretchApron","PitRoad"]: mat = _paved_material
	if data.name in ["OuterWall","InnerWall","InnerPitWall"]: mat = _wall_material
	var wall_distances := PackedFloat32Array([0.0])
	if data.name in ["InnerWall","InnerPitWall"]:
		for i in range(1,rows.size()):
			wall_distances.append(wall_distances[-1]+_v(rows[i][0]).distance_to(_v(rows[i-1][0])))
	if data.name in ["PitGrassVerge","Turns12GrassVerge","Turns34GrassVerge"]:
		var grass := preload("res://content/tracks/atlanta/turf.tres")
		mat = grass
	var baked_lighting := mat in [_road_material, _paved_material, _wall_material]
	var light_rows: Array[PackedFloat32Array] = []
	if baked_lighting:
		for row in rows:
			var values := PackedFloat32Array()
			for point in row:
				values.append(_floodlights.surface_light(_v(point)))
			light_rows.append(values)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(mat)
	for i in range(rows.size() - 1):
		# Fan the rounded apron into the single edge of the flat strip at
		# each end. Both collision meshes then share the exact same edge.
		var count_a: int = rows[i].size()-1
		var count_b: int = rows[i+1].size()-1
		var segments := maxi(count_a,count_b)
		for j in range(segments):
			var a := maxi(0,j+count_a-segments)
			var b := maxi(0,j+count_b-segments)
			var c := maxi(0,j+1+count_b-segments)
			var d := maxi(0,j+1+count_a-segments)
			var row_indices := [i,i+1,i+1,i,i,i+1]
			var column_indices := [a,c,b,a,d,c]
			for k in range(3 if b == c else 0,3 if a == d else 6):
				var row_index: int = row_indices[k]
				var p := _v(rows[row_index][column_indices[k]])
				if baked_lighting:
					var groove := _groove_fractions[row_index] if data.name == "RacingSurface" else 0.0
					builder.set_color(Color(light_rows[row_index][column_indices[k]], groove, 0.0))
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
					# Columns 1 and 2 form the outer wall's road-facing panel.
					# Zero on the cap, rear and pit walls keeps them free of rubber.
					var contact_face: bool = data.name == "OuterWall" and j == 1
					builder.set_uv2(Vector2(distance/_road_distances[-1],1.0+_corner_weights[row_index]) if contact_face else Vector2.ZERO)
				else:
					builder.set_uv(Vector2(p.x,p.z))
				builder.add_vertex(p)
	builder.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = data.name
	instance.mesh = builder.commit()
	if data.name == "PitRoad":
		# The pavement still receives shadows from the wall, cars and crew.
		# Exclude it from the shadow map to avoid bands from self-shadowing.
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	if data.collision and not Engine.is_editor_hint():
		instance.create_trimesh_collision()
		if data.name == "RacingSurface":
			# Vehicle contact handling uses this to verify walkable faces.
			instance.get_child(0).set_meta("drivable_surface",true)
		if data.get("double_sided",false):
			var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
			shape.backface_collision = true

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])


