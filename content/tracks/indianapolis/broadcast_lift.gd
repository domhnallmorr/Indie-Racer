@tool
extends "res://content/tracks/indianapolis/water_tower.gd"
## Authored broadcast cherry picker behind the Turn 1 end of South Vista.
## Local X follows the circuit and negative Z points toward the track.
const REFERENCE_M := 744.0
const SETBACK_M := 52.0
const PLATFORM_HEIGHT_M := 31.0
var track_edge := Vector3.ZERO
var platform_center := Vector3(0,PLATFORM_HEIGHT_M,-14.0)

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var road: Array = []
	for strip in data.strips:
		if strip.name == "RacingSurface": road = strip.rows
	var at := REFERENCE_M/4023.36*(road.size()-1)
	var i := int(at)
	track_edge = _v(road[i][0]).lerp(_v(road[i+1][0]),at-i)
	var inner := _v(road[i][-1]).lerp(_v(road[i+1][-1]),at-i)
	var outward := (track_edge-inner)*Vector3(1,0,1)
	outward = outward.normalized()
	basis = Basis(Vector3.UP.cross(outward),Vector3.UP,outward)
	position = track_edge+outward*SETBACK_M
	position.y = -.18
	for spec in [["Paint","d67b25"],["Rails","e8b647"],["Tyres","242727"],
		["Steel","646c6d"],["Chrome","c1c8c7"],["Camera","303c43"],
		["Lens","172c39"],["Operator","425d76"],["Skin","b98a68"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(spec[1])
		material.roughness = .38 if spec[0] in ["Chrome","Lens"] else .82
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(material)
		batches[spec[0]] = builder
	# Wide four-wheel carrier, counterweight, engine cover and slew pedestal.
	_box("Steel",Vector3(0,.95,0),Vector3(7,.55,2.55))
	_box("Paint",Vector3(1.8,1.65,0),Vector3(2.7,1.05,2.4))
	_box("Paint",Vector3(-2.6,1.45,0),Vector3(1.5,.65,2.5))
	for x in [-2.45,2.45]:
		for side in [-1.0,1.0]:
			_bar("Tyres",Vector3(x,.78,side*1.2),Vector3(x,.78,side*1.8),.78,20)
			_bar("Steel",Vector3(x,.78,side*1.79),Vector3(x,.78,side*1.84),.39,16)
			_bar("Chrome",Vector3(x,.78,side*1.84),Vector3(x,.78,side*1.87),.13,10)
	for x in [1.0,1.3,1.6,1.9,2.2,2.5]:
		_box("Tyres",Vector3(x,1.75,1.211),Vector3(.12,.55,.03))
	_bar("Steel",Vector3(-.6,1.25,0),Vector3(-.6,1.6,0),1.05,24)
	_box("Paint",Vector3(-.6,2.05,0),Vector3(1.8,1.0,1.4))
	# Deployed stabilisers and broad ground pads sit clear of the stand stairs.
	for x in [-2.0,2.0]:
		for side in [-1.0,1.0]:
			var foot := Vector3(x,.15,side*3.1)
			_box("Steel",foot,Vector3(1.05,.18,1.05))
			_beam("Paint",Vector3(x,1.05,side),Vector3(x,.7,side*3.1),.3,.32)
			_bar("Chrome",foot+Vector3.UP*.1,foot+Vector3.UP*.8,.105,10)
			_bar("Steel",foot+Vector3.UP*.65,foot+Vector3.UP*1.15,.18,10)
	# Nested rectangular boom sections, visible collars, hydraulic ram and jib.
	var pivot := Vector3(-.6,2.4,0)
	var shoulder := Vector3(-.6,18.5,-5.8)
	var tip := Vector3(-.6,30.3,-10.8)
	_beam("Paint",pivot,shoulder,1.05,.9)
	_beam("Rails",shoulder-Vector3(0,1.2,-.43),tip,.68,.63)
	_beam("Steel",shoulder-Vector3(0,.4,-.14),shoulder+Vector3(0,.4,-.14),1.18,1.0)
	_beam("Paint",tip,Vector3(-.6,31.45,-13.2),.38,.42)
	_bar("Steel",Vector3(-1.35,2.1,.2),Vector3(-1.35,7.8,-1.8),.19,12)
	_bar("Chrome",Vector3(-1.35,7.8,-1.8),Vector3(-1.35,11.4,-3.2),.105,12)
	for joint in [pivot,shoulder,tip]:
		_bar("Steel",joint-Vector3(.66,0,0),joint+Vector3(.66,0,0),.23,12)
		_bar("Chrome",joint-Vector3(.69,0,0),joint-Vector3(.66,0,0),.12,12)
	_bar("Tyres",pivot+Vector3(.59,0,.25),shoulder+Vector3(.59,0,.25),.045)
	_bar("Tyres",shoulder+Vector3(.44,0,.25),tip+Vector3(.44,0,.25),.04)
	# Level camera basket with toe boards, two rails and gate uprights.
	_box("Steel",platform_center,Vector3(2.8,.18,1.9))
	for x in [-1.35,1.35]:
		_box("Rails",platform_center+Vector3(x,.18,0),Vector3(.08,.3,1.9))
		for z in [-.9,0.0,.9]:
			_bar("Rails",platform_center+Vector3(x,.1,z),platform_center+Vector3(x,1.2,z),.035)
		for y in [.65,1.2]:
			_bar("Rails",platform_center+Vector3(x,y,-.9),platform_center+Vector3(x,y,.9),.035)
	for z in [-.9,.9]:
		_box("Rails",platform_center+Vector3(0,.18,z),Vector3(2.7,.3,.08))
		for y in [.65,1.2]:
			_bar("Rails",platform_center+Vector3(-1.35,y,z),platform_center+Vector3(1.35,y,z),.035)
	# Large broadcast camera, lens hood, tripod, viewfinder and rear pan handle.
	var camera := platform_center+Vector3(.25,1.48,-.45)
	for foot in [Vector3(-.45,.1,.25),Vector3(.85,.1,.25),Vector3(.25,.1,-.8)]:
		_bar("Steel",platform_center+foot,camera-Vector3(0,.18,0),.035)
	_box("Camera",camera,Vector3(.52,.42,.68))
	_box("Chrome",camera+Vector3(0,.24,.03),Vector3(.36,.07,.36))
	_box("Camera",camera+Vector3(0,0,-.58),Vector3(.49,.35,.52))
	_box("Lens",camera+Vector3(0,0,-.847),Vector3(.4,.26,.025))
	_box("Camera",camera+Vector3(-.36,.12,.08),Vector3(.22,.17,.27))
	_bar("Tyres",camera+Vector3(.22,-.13,.3),camera+Vector3(.38,-.28,.75),.035)
	# Operator stands behind the viewfinder, hands on camera and pan control.
	var person := platform_center+Vector3(-.22,.1,.38)
	for x in [-.15,.15]:
		_bar("Operator",person+Vector3(x,.08,0),person+Vector3(x,.82,0),.095)
		_box("Tyres",person+Vector3(x,.04,-.06),Vector3(.2,.1,.32))
	_box("Operator",person+Vector3(0,1.08,0),Vector3(.47,.61,.3))
	var head := SphereMesh.new()
	head.radius = .14
	head.height = .35
	head.radial_segments = 12
	head.rings = 6
	_append("Skin",head,Transform3D(Basis.IDENTITY,person+Vector3(0,1.57,-.03)))
	_box("Camera",person+Vector3(0,1.73,-.06),Vector3(.31,.08,.37))
	for x in [-.25,.25]:
		var elbow := person+Vector3(x,1.03,-.25)
		var hand := person+Vector3(x,1.2,-.55)
		_bar("Operator",person+Vector3(x,1.3,0),elbow,.075)
		_bar("Operator",elbow,hand,.065)
		_bar("Skin",hand,hand+Vector3(0,0,-.12),.055)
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

func _beam(material: String, a: Vector3, b: Vector3, width: float, depth: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width,a.distance_to(b),depth)
	_append(material,mesh,Transform3D(Basis(Quaternion(Vector3.UP,(b-a).normalized())),(a+b)*.5))
