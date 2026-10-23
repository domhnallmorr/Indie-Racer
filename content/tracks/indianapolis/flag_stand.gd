@tool
extends "res://content/tracks/indianapolis/water_tower.gd"
## Starter's stand based on the supplied photograph; approximate dimensions.
## X follows the front straight, negative Z projects over the outer wall.
const DECK_HEIGHT := 6.3

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var road: Array = []
	for strip in data.strips:
		if strip.name == "RacingSurface": road = strip.rows
	var edge := _v(road[0][0])
	var outward := (edge-_v(road[0][-1]))*Vector3(1,0,1)
	outward = outward.normalized()
	basis = Basis(Vector3.UP.cross(outward),Vector3.UP,outward)
	position = edge+outward*1.1
	position.y = -.18
	for spec in [["Structure","777d73"],["Railings","c1c4b4"],["Deck","595e55"],
		["Hardware","333e3d"],["Lights","dcdcc7"],["Footing","a4a69a"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(spec[1])
		material.roughness = .8
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(material)
		batches[spec[0]] = builder
	_box("Footing",Vector3(0,.23,0),Vector3(1.1,.46,1.0))
	_box("Structure",Vector3(0,3.25,0),Vector3(.36,6.1,.4))
	# Column flanges and bolted base plate.
	for z in [-.23,.23]: _box("Structure",Vector3(0,3.2,z),Vector3(.55,5.95,.07))
	_box("Hardware",Vector3(0,.5,0),Vector3(.8,.08,.72))
	for x in [-.3,.3]:
		for z in [-.26,.26]: _bar("Railings",Vector3(x,.54,z),Vector3(x,.64,z),.045)
	# Cantilever braces stay above the catchfence where they cross the wall.
	for x in [-.78,.78]:
		_bar("Structure",Vector3(0,5.65,0),Vector3(x,6.15,-2.6),.09)
		_bar("Structure",Vector3(0,5.65,0),Vector3(x,6.15,.2),.075)
	# Capsule-shaped deck, rounded railing ends and a low continuous toe board.
	var outline: Array[Vector3] = []
	for end in range(2):
		for step in range(13):
			var angle := PI*float(step)/12+PI*end
			outline.append(Vector3(cos(angle)*1.1,0,(-2.5 if end == 1 else -.3)+sin(angle)*1.1))
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(outline.size()):
		var a := outline[i]
		var b := outline[(i+1)%outline.size()]
		var up := Vector3.UP*DECK_HEIGHT
		var low := up-Vector3.UP*.18
		var center := Vector3(0,DECK_HEIGHT,-1.4)
		for p in [center,b+up,a+up,center-Vector3.UP*.18,a+low,b+low,
			a+low,a+up,b+up,a+low,b+up,b+low]: deck.add_vertex(p)
		for height in [.12,.58,1.08]:
			_bar("Railings",a+up+Vector3.UP*height,b+up+Vector3.UP*height,.028)
		if i%4 == 0:
			_bar("Railings",a+up,a+up+Vector3.UP*1.08,.035)
	deck.generate_normals()
	_append("Deck",deck.commit(),Transform3D.IDENTITY)
	# Intermediate rails along the two straight sides of the basket.
	for x in [-1.1,1.1]:
		for z in [-1.0,-1.8]:
			_bar("Railings",Vector3(x,DECK_HEIGHT,z),Vector3(x,DECK_HEIGHT+1.08,z),.03)
	# Ladder on the grandstand side, terminating at the rear of the platform.
	for x in [-.27,.27]:
		_bar("Structure",Vector3(x,.4,.78),Vector3(x,7.35,.78),.035)
	for rung in range(20):
		var y := .5+rung*.3
		_bar("Railings",Vector3(-.27,y,.78),Vector3(.27,y,.78),.023)
	# Slender mast above the platform and crossarm with two floodlight heads.
	_bar("Structure",Vector3(0,6.3,.18),Vector3(0,10.7,.18),.065,10)
	_bar("Structure",Vector3(-.95,9.6,.18),Vector3(.95,9.6,.18),.045)
	for x in [-.85,.85]:
		_box("Structure",Vector3(x,9.65,-.02),Vector3(.48,.12,.55))
		_box("Lights",Vector3(x,9.58,-.03),Vector3(.39,.025,.43))
	_bar("Hardware",Vector3(.1,6.45,.25),Vector3(.1,10.25,.25),.018)
	# Compact track-facing timing camera on a hanging bracket.
	_bar("Structure",Vector3(1.1,6.3,-2.3),Vector3(1.1,5.65,-2.3),.03)
	_box("Railings",Vector3(1.1,5.62,-2.43),Vector3(.19,.18,.35))
	_box("Hardware",Vector3(1.1,5.62,-2.61),Vector3(.11,.11,.025))
	for key in batches:
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = batches[key].commit()
		add_child(instance)
	batches.clear()

func _box(material: String, center: Vector3, size: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_append(material,mesh,Transform3D(Basis.IDENTITY,center))
