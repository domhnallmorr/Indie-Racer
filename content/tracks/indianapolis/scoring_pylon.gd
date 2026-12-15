@tool
extends Node3D
## Two-faced, 33-place scoring tower with paired rotating caution beacons.
const ROWS := 33
var captions: Array[Label3D] = []
var places: Array[Label3D] = []
var beacons: Array[Node3D] = []

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var pose: Dictionary = data.scoring_pylon
	var p: Array = pose.position
	position = Vector3(p[0],p[1],p[2])
	rotation_degrees.y = float(pose.heading_deg)
	# Local Z runs along the straight. The narrow mast sits on the divider;
	# the elevated display faces approaching cars and clears the road below.
	_box("Foot",Vector3(.5,.5,2.3),Vector3(0,.25,0),"bcbdb4")
	_box("Mast",Vector3(.34,29,.4),Vector3(0,14.5,0),"a7ada8")
	_box("Display",Vector3(2.15,23,.65),Vector3(0,16,0),"171e22")
	_box("Header",Vector3(2.2,2.1,.69),Vector3(0,28.6,0),"dedfd6")
	_box("Cap",Vector3(2.45,.15,.85),Vector3(0,29.7,0),"697575")
	for side in [-1.0,1.0]:
		var board := Node3D.new()
		board.position = Vector3(0,0,side*.35)
		board.rotation_degrees.y = 0 if side > 0 else 180
		add_child(board)
		_label(board,"IMS",Vector3(0,28.8,.02),.012,Color("17374b"))
		captions.append(_label(board,"IMS",Vector3(0,26.9,.015),.007,Color("f1d58c")))
		for i in range(ROWS):
			places.append(_label(board,"%02d  --" % (i+1),Vector3(0,26.05-i*.64,.015),.0065,Color("eeeece")))
		_box("LampBase",Vector3(.51,.15,.51),Vector3(side*.87,29.84,0),"444a50")
		var rotor := Node3D.new()
		rotor.position = Vector3(side*.87,30.13,0)
		add_child(rotor)
		var lamp := MeshInstance3D.new()
		var lens := SphereMesh.new()
		lens.radius = .24
		lens.height = .46
		lamp.mesh = lens
		var amber := StandardMaterial3D.new()
		amber.albedo_color = Color("ffac19")
		amber.emission_enabled = true
		amber.emission = Color("ff9800")
		amber.emission_energy_multiplier = 3.2
		lamp.material_override = amber
		lamp.position.z = .14
		rotor.add_child(lamp)
		# Opaque back plate cuts the light off as the reflector turns away.
		var plate := MeshInstance3D.new()
		var cover := BoxMesh.new()
		cover.size = Vector3(.53,.49,.09)
		plate.mesh = cover
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color("49505a")
		plate.material_override = steel
		plate.position.z = -.13
		rotor.add_child(plate)
		rotor.rotation.y = side*.84
		rotor.hide()
		beacons.append(rotor)
	_box("Flagpole",Vector3(.05,3,.05),Vector3(0,31.2,0),"bfc7c8")
	set_process(false)

func show_order(caption: String,numbers: PackedStringArray) -> void:
	for header in captions: header.text = caption
	for i in range(ROWS):
		var value := "%02d  %2s" % [i+1,numbers[i] if i < numbers.size() else "--"]
		for row in [i,i+ROWS]:
			if places[row].text != value: places[row].text = value

func caution(on: bool) -> void:
	for beacon in beacons: beacon.visible = on
	set_process(on)

func _process(delta: float) -> void:
	for beacon in beacons:
		beacon.rotate_y(delta*TAU*1.6)

func _box(title: String, size: Vector3, at: Vector3, colour: String) -> void:
	var instance := MeshInstance3D.new()
	instance.name = title
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(colour)
	material.roughness = .85
	instance.material_override = material
	add_child(instance)

func _label(parent: Node3D, value: String, at: Vector3, scale: float, colour: Color) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.position = at
	label.font_size = 64
	label.pixel_size = scale
	label.modulate = colour
	label.outline_size = 0
	label.no_depth_test = false
	parent.add_child(label)
	return label
