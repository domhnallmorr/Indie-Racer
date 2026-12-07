@tool
extends "res://content/tracks/indianapolis/parking_mesh_builder.gd"
## Period-inspired parking and plaza behind the infield frontstretch stands.

const ASPHALT = preload("res://content/tracks/indianapolis/asphalt.gdshader")
const PARKING_SECTIONS := [Vector2(-397,-306),Vector2(-295,-206)]
const BAY_WIDTH := 2.75
const BAY_LENGTH := 5.2
const SURFACE_Y := .035
const WALKWAY_FRONT := 8.5

func _ready() -> void:
	var pagoda := get_parent().get_node("Pagoda") as Node3D
	# Local +X runs inward from the Pagoda. Local +Z points toward Turn 1.
	position = Vector3(pagoda.position.x,-.20,pagoda.position.z)
	rotation_degrees.y = pagoda.rotation_degrees.y+180.0
	for entry in [["paint","d6cdb6"],
			["roof","a3a39b"],["glass","334851"],["steel","747873"],
			["timber","a48a6f"],["tyres","282929"],["silver","b6b9b6"],
			["maroon","793c41"],["navy","3e526a"],["sand","aaa28f"],
			["white","deddd5"],["red","b53637"],["blue","5b7182"]]:
		_material(entry[0],entry[1])
	_paving_material("asphalt",Color("757473"))
	_paving_material("concrete",Color("a7a49a"),6.0)
	_build_parking()
	_build_plaza()
	_plant_trees()
	_finish()

func walkway_edge() -> Vector3:
	return to_global(Vector3(WALKWAY_FRONT,0,0))

func _paving_material(key: String,tone: Color,panel_size: float = 0.0) -> void:
	var material := ShaderMaterial.new()
	material.shader = ASPHALT
	material.set_shader_parameter("asphalt_tone",tone)
	material.set_shader_parameter("concrete_panel_m",panel_size)
	_materials[key] = material

func _build_parking() -> void:
	# A pedestrian strip behind the stands and a separate service drive.
	_pave("concrete",WALKWAY_FRONT,13.5,-436,-43)
	_pave("asphalt",13.5,21.5,-428,-43)
	for z in [-407.0,-315.0,-210.0,-111.0]:
		for i in range(7):
			_box("paint",Vector3(14.5+i,SURFACE_Y+.006,z),Vector3(.34,.008,2.4))
	for crossing in [Vector2(-405,-397),Vector2(-306,-295),Vector2(-206,-198)]:
		_pave("asphalt",21.5,63.0,crossing.x,crossing.y)
	for section: Vector2 in PARKING_SECTIONS:
		_pave("asphalt",24.0,41.0,section.x,section.y)
		_pave("asphalt",44.0,63.0,section.x,section.y)
		for border in [41.09,43.91]:
			_box("concrete",Vector3(border,.095,(section.x+section.y)*.5),Vector3(.18,.19,section.y-section.x))
		var count := floori((section.y-section.x-2.0)/BAY_WIDTH)
		for row in range(4):
			var x: float = [27.2,38.0,47.0,59.7][row]
			for i in range(count+1):
				var z := section.x+1.0+i*BAY_WIDTH
				_box("paint",Vector3(x,SURFACE_Y+.006,z),Vector3(BAY_LENGTH,.008,.085))
				if i < count and posmod(i*7+row*5+roundi(section.x),17) in [0,2,7,10]:
					var heading := PI*.5 if (i+row)%3 != 0 else -PI*.5
					_parked_car(Vector3(x,SURFACE_Y,z+BAY_WIDTH*.5),heading,(i+row)%5)

func _build_plaza() -> void:
	# Keep the middle of Pagoda Plaza open for pedestrian movement.
	_pave("asphalt",14.0,83.0,-43.0,53.0)
	_pave("asphalt",65.0,74.0,53.0,91.0)
	for z in [-40.5,50.5]:
		_box("concrete",Vector3(48.5,.04,z),Vector3(69.0,.078,3.8))
	_box("concrete",Vector3(80.0,.04,5.0),Vector3(4.0,.078,87.0))
	_plaza_bricks()
	for z in [-33.0,-22.0,34.0,44.0]:
		_vendor(Vector2(70.0,z),"blue" if z < 0 else "red")
	for z in [-27.0,-16.0,22.0,33.0,43.0]:
		_picnic_table(Vector2(61.0,z))

func _plaza_bricks() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/indianapolis/bricks.gdshader")
	_materials["BrickLine"] = material
	var ribbon := _surface("BrickLine")
	for point in [Vector2(16,-.4572),Vector2(82,-.4572),Vector2(82,.4572),
			Vector2(16,-.4572),Vector2(82,.4572),Vector2(16,.4572)]:
		ribbon.set_uv(point)
		ribbon.set_normal(Vector3.UP)
		ribbon.add_vertex(Vector3(point.x,SURFACE_Y+.009,point.y))

func _vendor(at: Vector2,trim: String) -> void:
	_placement = Transform3D(Basis.IDENTITY,Vector3(at.x,SURFACE_Y,at.y))
	_box("roof",Vector3(.3,1.14,0),Vector3(1.7,2.28,3.1))
	_box("concrete",Vector3(-.72,.59,0),Vector3(.46,1.18,3.25))
	_box("timber",Vector3(-.92,1.19,0),Vector3(.75,.075,3.30))
	_box(trim,Vector3(-.24,2.52,0),Vector3(3.35,.24,3.52))
	_box("white",Vector3(-.30,2.67,0),Vector3(3.50,.09,3.62))
	for z in [-1.57,1.57]:
		_box("steel",Vector3(-1.78,1.26,z),Vector3(.09,2.52,.09))
	_placement = Transform3D.IDENTITY

func _picnic_table(at: Vector2) -> void:
	_placement = Transform3D(Basis.IDENTITY,Vector3(at.x,SURFACE_Y,at.y))
	_box("timber",Vector3(0,.76,0),Vector3(.74,.085,1.78))
	for x in [-.63,.63]:
		_box("timber",Vector3(x,.46,0),Vector3(.26,.06,1.78))
		for z in [-.60,.60]:
			_beam("steel",Vector3(x,.04,z),Vector3(x*.42,.73,z),.052)
	_placement = Transform3D.IDENTITY

func _plant_trees() -> void:
	var planting := get_parent().get_node_or_null("BackstretchTrees/SmallOrnamental") as MultiMeshInstance3D
	if planting == null:
		return
	var points := [
		Vector2(42.5,-378),Vector2(42.5,-347),Vector2(42.5,-320),
		Vector2(42.5,-278),Vector2(42.5,-247),Vector2(42.5,-220),
		Vector2(86,-31),Vector2(87,-11),Vector2(87,14),Vector2(86,36),
	]
	var trees := MultiMesh.new()
	trees.transform_format = MultiMesh.TRANSFORM_3D
	trees.mesh = planting.multimesh.mesh
	trees.instance_count = points.size()
	for i in range(points.size()):
		var point: Vector2 = points[i]
		trees.set_instance_transform(i,Transform3D(Basis(Vector3.UP,i*1.8),Vector3(point.x,0,point.y)))
	var batch := MultiMeshInstance3D.new()
	batch.name = "ConcourseTrees"
	batch.multimesh = trees
	add_child(batch)

func _pave(key: String,x0: float,x1: float,z0: float,z1: float) -> void:
	_box(key,Vector3((x0+x1)*.5,SURFACE_Y*.5,(z0+z1)*.5),Vector3(x1-x0,SURFACE_Y,z1-z0))
