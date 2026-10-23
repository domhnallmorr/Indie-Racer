@tool
extends "res://content/tracks/indianapolis/turn2_suites.gd"
## Approximate maintenance workshop from user photos; identity is unconfirmed.
## Local X points away from the oval; the front facade is X=0, 30 m behind wall.
const FRONT_SETBACK := 30.0
const SITE_HALF_LENGTH := 43.0
var reference_distance := 0.0

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/reference_paths.json"))
	reference_distance = (reference.bank_turn_sections[1][1]+reference.bank_turn_sections[2][0])*.5
	var road: Array = []
	for strip in data.strips:
		if strip.name == "RacingSurface": road = strip.rows
	var at := reference_distance/4023.36*(road.size()-1)
	var index := int(at)
	var outer := _v(road[index][0]).lerp(_v(road[index+1][0]),at-index)
	var inner := _v(road[index][-1]).lerp(_v(road[index+1][-1]),at-index)
	var outward := outer-inner
	outward.y = 0
	outward = outward.normalized()
	position = outer+outward*(FRONT_SETBACK+.5)
	position.y = -.17
	basis = Basis(outward,Vector3.UP,Vector3(-outward.z,0,outward.x))
	for spec in [["Block","93968b"],["Base","777e71"],["Roof","737568"],
		["Trim","d6d9cf"],["Vent","697b76"],["Glass","354b4b"],
		["Dark","202621"],["Red","9d3535"],["Paving","666963"],
		["Tyres","202420"],["Green","315e46"],["Seat","b6aa87"],
		["CarBlue","344d61"],["CarWhite","c8cac2"],["Hedge","4c6030"]]:
		var material: Material = StandardMaterial3D.new()
		material.albedo_color = Color(spec[1])
		material.roughness = .88
		if spec[0] in ["Block","Base"]:
			var masonry := ShaderMaterial.new()
			masonry.shader = preload("res://content/tracks/indianapolis/maintenance_masonry.gdshader")
			masonry.set_shader_parameter("base_colour",Color(spec[1]))
			material = masonry
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_smooth_group(-1)
		builder.set_material(material)
		batches[spec[0]] = builder
	# Forecourt and parallel access road sit beyond the track fence/grass verge.
	_box("Paving",Vector3(-11,.035,0),Vector3(23,.07,80))
	_box("Paving",Vector3(-24,.035,0),Vector3(5,.07,90))
	_box("Trim",Vector3(-.65,.13,0),Vector3(1.2,.26,67))
	# Main shed: actual facade openings with dark interiors and solid returns.
	_box("Dark",Vector3(8,.12,-12),Vector3(16,.2,42))
	_box("Block",Vector3(17.8,2.6,-12),Vector3(.4,5.2,42))
	for z in [-33.0,9.0]:
		_box("Block",Vector3(9,2.6,z),Vector3(18,5.2,.4))
	_box("Block",Vector3(.15,4.5,-12),Vector3(.3,1.4,42))
	for span in [[-33.,-26.3],[-21.7,-12.3],[-7.7,.7],[5.3,9.]]:
		var z: float = (span[0]+span[1])*.5
		var length: float = span[1]-span[0]
		_box("Block",Vector3(.15,2.2,z),Vector3(.3,3.2,length))
		_box("Base",Vector3(.15,.4,z),Vector3(.34,.8,length))
	for z in [-24.,-10.,3.]:
		_box("Dark",Vector3(4,1.9,z),Vector3(.12,3.8,4.6))
		_box("Vent",Vector3(.0,3.85,z),Vector3(.15,.14,4.8))
		for dz in [-2.5,2.5]:
			_box("Red",Vector3(-.7,.65,z+dz),Vector3(.13,1.3,.13))
	# Centre roller door left partly raised, with horizontal slat detail.
	_box("Trim",Vector3(-.02,3.3,-10),Vector3(.14,1.0,4.55))
	for y in range(8):
		_box("Vent",Vector3(-.10,2.84+y*.12,-10),Vector3(.02,.018,4.5))
	for z in [-18.5,-15.,7.2]:
		_box("Vent",Vector3(-.04,3.25,z),Vector3(.08,1.15,.85))
		for slat in range(9):
			_box("Trim",Vector3(-.09,2.76+slat*.12,z),Vector3(.035,.024,.78))
	for z in [-16.0,-5.0]:
		_box("Vent",Vector3(-.03,1.1,z),Vector3(.1,2.2,.9))
		_box("Trim",Vector3(-.12,1.1,z+.3),Vector3(.06,.06,.13))
	_roof_hip(Vector3(9,5.2,-12),Vector2(19.6,43.6),1.65)
	# Attached lower office wing with white-framed windows and a glazed door.
	_box("Block",Vector3(7,1.7,21),Vector3(14,3.4,24))
	_box("Base",Vector3(-.02,.4,21),Vector3(.08,.8,24))
	for z in [11.2,14.2,17.2,20.2,27.,30.]:
		_box("Trim",Vector3(-.10,1.95,z),Vector3(.13,1.3,1.75))
		_box("Glass",Vector3(-.18,1.95,z),Vector3(.04,1.12,1.56))
		_box("Trim",Vector3(-.21,1.95,z),Vector3(.04,1.12,.06))
	_box("Trim",Vector3(-.12,1.2,23.7),Vector3(.15,2.4,1.45))
	_box("Glass",Vector3(-.22,1.2,23.7),Vector3(.06,2.2,1.22))
	_roof_hip(Vector3(7,3.4,21),Vector2(15.5,25.5),1.35)
	for z in [-32.5,-14.,8.5,32.5]:
		var height := 3.4 if z > 9 else 5.2
		_box("Trim",Vector3(-.42,height*.5,z),Vector3(.12,height,.12))
	_box("Vent",Vector3(11,7.2,-24),Vector3(.16,1.2,.16))
	_box("Vent",Vector3(12,7.5,-7),Vector3(.07,2.0,.07))
	# Compact groundskeeping carts, low bushes and a few period-neutral cars.
	for z in [-27.,-3.,5.5]: _cart(Vector3(-3,0,z))
	for z in [13.,17.5,28.5]:
		_box("Base",Vector3(-2,.18,z),Vector3(1.8,.35,2.6))
		_box("Hedge",Vector3(-2,.7,z),Vector3(1.5,1.0,2.35))
	for i in range(5):
		var car := Vector3(-14,0,-23+i*10)
		var colour := "CarBlue" if i%2 == 0 else "CarWhite"
		_box(colour,car+Vector3(0,.65,0),Vector3(4.3,.7,1.85))
		_box("Glass",car+Vector3(.1,1.18,0),Vector3(2.15,.65,1.65))
		_box(colour,car+Vector3(.1,1.53,0),Vector3(2.25,.10,1.72))
		for x in [-1.35,1.35]:
			for z in [-.88,.88]: _wheel(car+Vector3(x,.37,z),.35)
	for key in batches:
		var builder: SurfaceTool = batches[key]
		builder.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = builder.commit()
		add_child(mesh)
	batches.clear()

func _roof_hip(center: Vector3, size: Vector2, rise: float) -> void:
	var x := size.x*.5
	var z := size.y*.5
	var a := center+Vector3(-x,0,-z)
	var b := center+Vector3(x,0,-z)
	var c := center+Vector3(x,0,z)
	var d := center+Vector3(-x,0,z)
	var r1 := center+Vector3(0,rise,-z+x)
	var r2 := center+Vector3(0,rise,z-x)
	var builder: SurfaceTool = batches["Roof"]
	for p in [a,b,r1,b,r2,r1,b,c,r2,c,d,r2,d,r1,r2,d,a,r1]: builder.add_vertex(p)
	_box("Trim",center,Vector3(size.x,.18,size.y))

func _cart(at: Vector3) -> void:
	_box("Green",at+Vector3(0,.48,0),Vector3(2.1,.5,1.15))
	_box("Seat",at+Vector3(.15,.87,0),Vector3(.7,.2,1.0))
	_box("Seat",at+Vector3(.5,1.13,0),Vector3(.15,.55,1.0))
	_box("Dark",at+Vector3(-.55,1.08,0),Vector3(.12,.7,.12))
	for x in [-.7,.7]:
		for z in [-.55,.55]: _wheel(at+Vector3(x,.25,z),.23)

func _wheel(at: Vector3, radius: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = .18
	mesh.radial_segments = 10
	var builder: SurfaceTool = batches["Tyres"]
	builder.append_from(mesh,0,Transform3D(Basis(Vector3.RIGHT,PI*.5),at))
