extends "res://content/tracks/homestead/mesh_builder.gd"
## The pivot is the starter's shoulder. The arm, hand, staff and cloth move together.
var flag := ""
var staff: MeshInstance3D
var arm := Node3D.new()
var cloth := MeshInstance3D.new()
var fabric := ShaderMaterial.new()
var elapsed := 0.0

func _ready() -> void:
	for pair in [["shirt","f4f1dc"],["blue","1e3e5a"],["black","20262a"],["skin","c98d66"],["red","b63325"]]:
		_material(pair[0],pair[1])
	_person(Vector3(.04,0,-3.04),true)
	_person(Vector3(-.34,0,-1.47),false)
	_finish()
	arm.position = Vector3(.26,1.42,-3.04)
	add_child(arm)
	_beam("shirt",Vector3.ZERO,Vector3(0,-.09,-.30),.14)
	_beam("skin",Vector3(0,-.09,-.30),Vector3(0,.04,-.60),.105)
	_box("black",Vector3(0,.05,-.62),Vector3(.13,.15,.13))
	_beam("blue",Vector3(0,-.14,-.50),Vector3(0,1.12,-1.33),.036)
	# Keep the moving pieces separate from the stationary uniforms.
	for key in _groups:
		var part := MeshInstance3D.new()
		part.mesh = _groups[key].commit()
		part.material_override = _materials[key]
		if key == "blue": staff = part
		arm.add_child(part)
	_groups.clear()
	var plane := PlaneMesh.new()
	plane.orientation = PlaneMesh.FACE_X
	plane.size = Vector2(1.09,.75)
	plane.subdivide_width = 16
	plane.subdivide_depth = 5
	cloth.mesh = plane
	cloth.position = Vector3(0,.805,-1.1)
	cloth.rotation.x = -.58
	cloth.extra_cull_margin = 1.5
	fabric.shader = preload("res://content/tracks/indianapolis/starter_flag.gdshader")
	cloth.material_override = fabric
	arm.add_child(cloth)
	set_flag("")

func _person(at: Vector3,starter: bool) -> void:
	for side: float in [-1,1]:
		var foot := at+Vector3(side*.15,.06,side*.1)
		_box("black",foot,Vector3(.17,.12,.31))
		_beam("blue",foot,at+Vector3(side*.103,.96,0),.19)
		if not starter or side < 0:
			var elbow := at+Vector3(side*.24,1.12,-.1)
			_beam("shirt",at+Vector3(side*.2,1.43,0),elbow,.14)
			_beam("skin",elbow,at+Vector3(side*.18,1.18,-.34),.1)
	_box("shirt",at+Vector3(0,1.21,0),Vector3(.43,.58,.29))
	_box("blue",at+Vector3(0,.95,0),Vector3(.45,.085,.31))
	_box("red",at+Vector3(0,1.38,.15),Vector3(.35,.07,.012))
	_box("skin",at+Vector3(0,1.62,0),Vector3(.227,.29,.226))
	_box("blue",at+Vector3(0,1.77,-.046),Vector3(.27,.088,.34))
	_box("black",at+Vector3(0,1.65,0),Vector3(.31,.091,.115))

func set_flag(value: String) -> void:
	flag = value
	cloth.visible = not flag.is_empty()
	staff.visible = cloth.visible
	arm.rotation = Vector3.ZERO
	elapsed = 0
	set_process(cloth.visible)
	fabric.set_shader_parameter("checks",flag == "checkered")
	fabric.set_shader_parameter("dye",Color("179b43") if flag == "green" else (Color("ffd523") if flag == "yellow" else Color.WHITE))

func _process(delta: float) -> void:
	elapsed += delta
	arm.rotation.x = -.16+.51*sin(elapsed*8.0)
	arm.rotation.y = .14*sin(elapsed*4.0)
