@tool
extends Node3D
## Repeated scenery shares one mesh per model. Positions are track-local metres.
const RV = preload("res://content/tracks/mile_oval/camping/rvs.gd")
const FABRIC = preload("res://content/tracks/indianapolis/grandstand_flags.gdshader")
const PAINT := ["dedcd2","a6afb1","31414e","973d38","313234","ccaf86","344c43","355479"]
const TEAM := ["183d78","b73029","f2e7cb","edb126","365993","f2ede1","316255"]
const FLAGS := ["c9302b","f0b52c","204989","ffffff","e3e3da","fbf4df","183e78","ffffff"]
const SHIRTS := ["bf4634","426fa3","e2d9c2","ce9c39","467b70","912d46","878e91"]
var _flags := ShaderMaterial.new()
var _poses: Dictionary = {}
var _colours: Dictionary = {}
var _flag_designs := PackedColorArray()
var _fan_designs := PackedColorArray()
var _rng := RandomNumberGenerator.new()
var _cube := BoxMesh.new().surface_get_arrays(0)
var _material := StandardMaterial3D.new()

func _init() -> void:
	_rng.seed = 20010902
	_flags.shader = FABRIC
	_material.vertex_color_use_as_albedo = true
	_material.roughness = .86

func _put(key: String, pose: Transform3D, colour := Color.WHITE) -> void:
	if not _poses.has(key):
		_poses[key] = []
		_colours[key] = PackedColorArray()
	_poses[key].append(pose)
	_colours[key].append(colour)

func camper(pose: Transform3D, kind: int) -> void:
	_put(RV.MODEL_NAMES[kind],pose)

func car(at: Vector3, yaw: float, distant := false) -> void:
	var kind := "Parking" if distant else ("Pickup" if _rng.randf() < .38 else "Sedan")
	_put(kind,Transform3D(Basis(Vector3.UP,yaw),at),Color(PAINT[_rng.randi_range(0,PAINT.size()-1)]).srgb_to_linear())

func tent(at: Vector3, yaw: float, colour: int) -> void:
	_put("Canopy",Transform3D(Basis(Vector3.UP,yaw),at),Color(TEAM[colour % TEAM.size()]).srgb_to_linear())

func flag(top: Vector3, national := false) -> void:
	var design := 7 if national else _rng.randi_range(0,7)
	_put("Flags",Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*1.35),top),Color(FLAGS[design]))
	_flag_designs.append(Color(design/8.0,_rng.randf(),0,1))

func fans(at: Vector3, basis: Basis, count: int) -> void:
	for i in range(count):
		var pos := at+basis.x*((i-(count-1)*.5)*.81)+basis.z*_rng.randf_range(-.24,.24)
		var height := _rng.randf_range(.85,1.08)
		_put("Fans",Transform3D(basis.scaled(Vector3.ONE*height),pos+Vector3.UP*.84*height),
			Color(SHIRTS[_rng.randi_range(0,SHIRTS.size()-1)]))
		_fan_designs.append(Color(_rng.randf(),_rng.randf(),_rng.randf(),_rng.randf()))

func finish() -> void:
	add_to_group("track_wind_visuals")
	var models := RV.new()
	for kind in RV.MODEL_NAMES.size():
		var key: String = RV.MODEL_NAMES[kind]
		if _poses.has(key):
			_batch(key,models.make_rv(kind))
	models.free()
	for key in ["Parking","Sedan","Pickup","Canopy"]:
		if not _poses.has(key): continue
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(_material)
		if key == "Canopy":
			_canopy(surface)
		else:
			_vehicle(surface,key)
		surface.index()
		_batch(key,surface.commit())
	if _poses.has("Fans"):
		var sprite := QuadMesh.new()
		sprite.size = Vector2(.76,1.68)
		var crowd := preload("res://shared/materials/grandstand_crowd.gd").create()
		crowd.set_shader_parameter("standing_only",true)
		sprite.material = crowd
		_batch("Fans",sprite,_fan_designs)
	if _poses.has("Flags"):
		var cloth := PlaneMesh.new()
		cloth.orientation = PlaneMesh.FACE_Z
		cloth.size = Vector2(1.65,.92)
		cloth.center_offset = Vector3(.825,-.46,0)
		cloth.subdivide_width = 11
		cloth.material = _flags
		_batch("Flags",cloth,_flag_designs)
	_poses.clear()
	_colours.clear()
	_fan_designs.clear()
	_flag_designs.clear()

func _batch(key: String, model: Mesh, custom := PackedColorArray()) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = key not in RV.MODEL_NAMES
	multi.use_custom_data = not custom.is_empty()
	multi.mesh = model
	multi.instance_count = _poses[key].size()
	for i in multi.instance_count:
		multi.set_instance_transform(i,_poses[key][i])
		if multi.use_colors: multi.set_instance_color(i,_colours[key][i])
		if multi.use_custom_data: multi.set_instance_custom_data(i,custom[i])
	var batch := MultiMeshInstance3D.new()
	batch.name = key
	batch.multimesh = multi
	# The headless renderer does not retain per-instance transforms. Keep
	# campsite footprints available for the collision and placement checks.
	if key in RV.MODEL_NAMES: batch.set_meta("placements",_poses[key])
	if key in ["Flags","Fans","Parking"]:
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if key == "Flags": batch.extra_cull_margin = 3.0
	add_child(batch)

func set_track_wind(world_mps: Vector3) -> void:
	var local := global_basis.inverse()*world_mps
	var wind := Vector2(local.x,local.z)
	_flags.set_shader_parameter("wind_direction",wind.normalized() if wind.length() > .1 else Vector2(.71,.71))
	_flags.set_shader_parameter("wind_strength",clampf(wind.length()*.1,.18,1.0))

func _block(surface: SurfaceTool, pos: Vector3, size: Vector3, shade := 1.0, rotation := Basis.IDENTITY) -> void:
	surface.set_color(Color(shade,shade,shade))
	for i in _cube[Mesh.ARRAY_INDEX]:
		surface.set_normal(rotation*_cube[Mesh.ARRAY_NORMAL][i])
		surface.add_vertex(pos+rotation*(_cube[Mesh.ARRAY_VERTEX][i]*size))

func _vehicle(surface: SurfaceTool, kind: String) -> void:
	var pickup := kind == "Pickup"
	var top := 1.83 if pickup else 1.49
	var cab := Vector3(0,0,-.52 if pickup else .05)
	_block(surface,Vector3(0,.66,0),Vector3(1.89,.8,4.78))
	_block(surface,cab+Vector3.UP*(top+1.0)*.5,Vector3(1.66,top-.99,2.1),.18)
	_block(surface,cab+Vector3.UP*top,Vector3(1.72,.10,2.12))
	if kind == "Parking": return
	for side: float in [-1,1]:
		_block(surface,cab+Vector3(side*.84,top-.22,0),Vector3(.06,.46,.12))
		_block(surface,cab+Vector3(0,(top+1)*.5,side*1.25),Vector3(1.68,.09,top-.82),.24,Basis(Vector3.RIGHT,side*.88))
		for axle in [-1.52,1.52]:
			_block(surface,Vector3(.88*side,.35,axle),Vector3(.24,.70,.65),.06)
			_block(surface,Vector3(1.01*side,.35,axle),Vector3(.04,.31,.31),.65)
	if pickup: _block(surface,Vector3(0,1.065,1.52),Vector3(1.64,.025,1.54),.22)

func _canopy(surface: SurfaceTool) -> void:
	for side: float in [-1,1]:
		_block(surface,Vector3(side*1.1,2.73,0),Vector3(2.35,.10,4.45),1,Basis(Vector3.BACK,-side*.35))
		_block(surface,Vector3(side*2.18,2.22,0),Vector3(.10,.29,4.45))
		_block(surface,Vector3(0,2.22,side*2.18),Vector3(4.36,.29,.10))
		for end in [-1,1]:
			_block(surface,Vector3(side*2.1,1.13,end*2.1),Vector3(.067,2.26,.067),.48)
		_block(surface,Vector3(side*.85,.38,0),Vector3(.08,.76,.65),.46)
	_block(surface,Vector3(0,.76,0),Vector3(2.4,.11,.86),.85)
	_block(surface,Vector3(.7,.23,.95),Vector3(.85,.46,.54),.55)
