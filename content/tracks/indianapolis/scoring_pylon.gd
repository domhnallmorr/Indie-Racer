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
	# The imported anchor is on the racing-side wall. Centre the tower
	# across the two walls, with local Z along the signalling passage.
	position -= basis.x*(.55*.5+1.32*.5)
	_pedestal()
	_box("Display",Vector3(2.15,23,.65),Vector3(0,16,0),"171e22")
	_box("Header",Vector3(2.2,2.1,.69),Vector3(0,28.6,0),"171e22")
	_box("Cap",Vector3(2.45,.15,.85),Vector3(0,29.7,0),"697575")
	# Both faces carry the race panel above the live lamp display.
	var panel := QuadMesh.new()
	panel.size = Vector2(2.04,2.04)
	var print_finish := StandardMaterial3D.new()
	print_finish.albedo_texture = preload("res://content/tracks/indianapolis/indy_500_2001.svg")
	print_finish.roughness = .86
	panel.material = print_finish
	for side in [-1.0,1.0]:
		var board := Node3D.new()
		board.position = Vector3(0,0,side*.35)
		board.rotation_degrees.y = 0 if side > 0 else 180
		add_child(board)
		var badge := MeshInstance3D.new()
		badge.name = "RacePanel"
		badge.mesh = panel
		badge.position = Vector3(0,28.58,.01)
		board.add_child(badge)
		captions.append(_label(board,"LAP",Vector3(0,26.9,.015),.007,Color("f1d58c")))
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

func _pedestal() -> void:
	var concrete := ShaderMaterial.new()
	concrete.shader = preload("res://content/tracks/indianapolis/pylon_concrete.gdshader")
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(concrete)
	surface.set_smooth_group(-1)
	for side: float in [-1,1]:
		# Rounded inspection opening through each cheek, then the curved
		# haunches running down to the cap of the existing divider.
		var profile := PackedVector2Array([Vector2(-5.4,0),Vector2(5.4,0)])
		for i in range(25):
			var angle := i*PI/48.0
			profile.append(Vector2(5.4-4.04*sin(angle),.52+3.89*(1.0-cos(angle))))
		# Trace the slot as a notch from the top, then fill the lintel.
		profile.append(Vector2(.43,4.41))
		for corner in range(2):
			for j in range(7):
				var angle := PI+corner*PI*.5+j*PI/12
				profile.append(Vector2(-((-.24 if corner == 0 else .24)+.19*cos(angle)),1.27+.19*sin(angle)))
		profile.append(Vector2(-.43,4.41))
		for i in range(26,1,-1):
			var p := profile[i]
			profile.append(Vector2(-p.x,p.y))
		_extrude(surface,profile,side)
		var lintel := PackedVector2Array([Vector2(-.43,4.41),Vector2(.43,4.41)])
		for corner in range(2):
			for j in range(7):
				var angle := -corner*PI*.5-j*PI/12
				lintel.append(Vector2((.24 if corner == 0 else -.24)+.19*cos(angle),3.12+.19*-sin(angle)))
		_extrude(surface,lintel,side)
		var outside := 1.225 if side > 0 else 1.035
		_box("Plaque",Vector3(.035,.43,.52),Vector3(side*(outside+.018),2.97,-side*.88),"4a4031")
		for line in range(4):
			_box("Inscription",Vector3(.01,.018,.34 if line else .42),Vector3(side*(outside+.04),3.09-line*.077,-side*.88),"b09662")
	_box("Foot",Vector3(2.27,.38,2.74),Vector3(.095,4.32,0),"8c8a7b")
	_box("Plinth",Vector3(2.45,.18,2.84),Vector3(.095,4.49,0),"383d40")
	surface.generate_normals()
	var base := MeshInstance3D.new()
	base.name = "Pedestal"
	base.mesh = surface.commit()
	add_child(base)

func _extrude(surface: SurfaceTool,outline: PackedVector2Array,side: float) -> void:
	var triangles := Geometry2D.triangulate_polygon(outline)
	assert(not triangles.is_empty())
	var outside := 1.225 if side > 0 else 1.035
	for x in [.68,outside]:
		for i in triangles:
			var p := outline[i]
			surface.add_vertex(Vector3(side*x,p.y,p.x))
	for i in range(outline.size()):
		var a := outline[i]
		var b := outline[(i+1)%outline.size()]
		for vertex in [Vector3(.68,a.y,a.x),Vector3(outside,a.y,a.x),Vector3(outside,b.y,b.x),
				Vector3(.68,a.y,a.x),Vector3(outside,b.y,b.x),Vector3(.68,b.y,b.x)]:
			surface.add_vertex(Vector3(vertex.x*side,vertex.y,vertex.z))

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
