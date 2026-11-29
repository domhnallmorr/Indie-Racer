@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Authored from the supplied Street View and the venue's Victory Lane tour.
## Local +Z faces pit road; the glass-fronted building is on the viewer's right.
func build() -> void:
	position = Vector3(-15.19039,.25,152)
	rotation_degrees.y = .73799
	for entry in [["ochre","cc984e"],["blue","3888a4"],["teal","367c78"],
			["cream","e0ded0"],["steel","a9b5b1"],["navy","244c5b"],
			["black","252d30"],["white","eeeee3"],["concrete","989b90"],
			["glass","608b91"]]:
		_material(entry[0],entry[1],true)
	_box("concrete",Vector3(-5,-.13,2),Vector3(84,.26,22))
	_plaza()
	_podium()
	_building()
	_pylon()
	for x in [-45.0,35.0]: _floodlight(x)
	_finish()
	_sign("VictoryLaneSign","VICTORY LANE",Vector3(-29,1.1,3.12),.037)
	_sign("TerraceSign","VICTORY LANE",Vector3(-29,5.35,-.76),.023)
	_sign("BuildingSign","HOMESTEAD-MIAMI",Vector3(16,3.4,3.74),.018)
	set_meta("reference_layout","blue tower, terrace, checkerboard plaza, sloped glass building")

func _plaza() -> void:
	# Separate tiles in two shared material meshes; no coplanar full overlays.
	for x in range(51):
		for z in range(6):
			var center := Vector3(-44.25+x*1.5,.012,3.75+z*1.5)
			_quad("white" if (x+z)%2 == 0 else "black",center+Vector3(-.75,0,-.75),
				center+Vector3(.75,0,-.75),center+Vector3(.75,0,.75),center+Vector3(-.75,0,.75))
	for x in range(-44,35,3):
		_cylinder("white",Vector3(x,.55,12.1),.16,1.1)
		if x < 32: _beam("steel",Vector3(x,.65,12.1),Vector3(x+3,.65,12.1),.035)

func _podium() -> void:
	_box("ochre",Vector3(-29,4.1,-7),Vector3(29,8.2,10))
	_box("teal",Vector3(-29,2.0,-.9),Vector3(29,4,2.4))
	_box("cream",Vector3(-29,4.45,-.35),Vector3(30,.35,3.7))
	_box("blue",Vector3(-29,.65,1.6),Vector3(30,1.3,2.6))
	_box("navy",Vector3(-29,1.1,2.96),Vector3(13,1.0,.12))
	_box("navy",Vector3(-29,5.35,-.85),Vector3(13,.65,.15))
	for y in [.2,.4,.6]:
		_box("cream",Vector3(-43.5,y*.5,1.8-y*3),Vector3(2.8,y,1.0))
	# Accessible raised terrace, guardrails and darker roof deck behind it.
	_rail(Vector3(-43,4.65,1.2),Vector3(-14,4.65,1.2))
	_rail(Vector3(-43,4.65,1.2),Vector3(-43,4.65,-3))
	_box("navy",Vector3(-29,8.27,-7),Vector3(29,.18,10))
	_rail(Vector3(-43,8.4,-2.2),Vector3(-15,8.4,-2.2))
	_rail(Vector3(-43,8.4,-11.8),Vector3(-15,8.4,-11.8))
	# Rounded blue tower and large white cantilever canopy.
	_box("cream",Vector3(-10,6.9,-5),Vector3(5.2,13.8,5.3))
	_cylinder("blue",Vector3(-10,6.5,-1.8),2.35,13)
	_box("blue",Vector3(-10,6.5,-3),Vector3(4.7,13,3))
	for y in [2.5,5.2,7.9,10.6]: _box("cream",Vector3(-8.3,y,.0),Vector3(.25,.32,.11))
	_box("cream",Vector3(-10,14.0,-3),Vector3(14,.4,8))
	for x in [-16.0,-4.0]:
		_beam("steel",Vector3(-10,11.7,-3),Vector3(x,13.8,.9),.18)
		_beam("steel",Vector3(x,14.2,.9),Vector3(x,15,.9),.055)
	_beam("steel",Vector3(-16,15,.9),Vector3(-4,15,.9),.045)
	_box("navy",Vector3(-10,14.4,1.12),Vector3(13.6,.55,.08))
	# Short open gate separates the tower from the adjoining building.
	for x in range(-6,0): _beam("cream",Vector3(x,.1,1.9),Vector3(x,2.6,1.9),.055)
	_beam("cream",Vector3(-6,2.1,1.9),Vector3(0,2.1,1.9),.05)

func _building() -> void:
	_box("ochre",Vector3(16,1.7,-4.5),Vector3(32,3.4,13))
	_box("ochre",Vector3(16,6.6,-10.7),Vector3(32,6.5,.6))
	_box("cream",Vector3(16,3.55,-4.4),Vector3(33,.35,13.7))
	_box("cream",Vector3(16,11.65,-3.2),Vector3(33,.5,15.4))
	# Main glass skin leans forward toward pit road, divided by thin mullions.
	var glass: StandardMaterial3D = _materials.glass
	glass.metallic = .65
	glass.roughness = .2
	glass.metallic_specular = .8
	for i in range(13):
		var x0 := i*32.0/13
		var x1 := (i+1)*32.0/13
		_quad("glass",Vector3(x0,3.8,2.12),Vector3(x1,3.8,2.12),
			Vector3(x1,11.4,4.2),Vector3(x0,11.4,4.2))
	for i in range(14):
		var x := i*32.0/13
		_beam("cream",Vector3(x,3.7,2.18),Vector3(x,11.5,4.27),.10)
	for fraction in [0.0,.333,.666,1.0]:
		var y := lerpf(3.8,11.4,fraction)
		var z := lerpf(2.12,4.2,fraction)+.06
		_beam("steel",Vector3(0,y,z),Vector3(32,y,z),.09)
	for x in [0.0,32.0]:
		_quad("glass",Vector3(x,3.8,2.1),Vector3(x,3.8,-10.4),
			Vector3(x,11.4,-10.4),Vector3(x,11.4,4.2))
	for i in range(8):
		var x := 2+i*4.0
		_box("navy",Vector3(x,1.95,2.08),Vector3(1.65,1.65,.1))
		_box("glass",Vector3(x,1.95,2.15),Vector3(1.35,1.35,.08))
	for x in [8.0,24.0]: _awning(x)

func _awning(x: float) -> void:
	for i in range(16):
		var a := PI*i/16.0
		var b := PI*(i+1)/16.0
		var pa := Vector3(x-3*cos(a),3.65+1.5*sin(a),2.25)
		var pb := Vector3(x-3*cos(b),3.65+1.5*sin(b),2.25)
		_quad("navy",pa,pb,pb+Vector3(0,0,1.4),pa+Vector3(0,0,1.4))
		_quad("navy",Vector3(x,3.65,3.66),pa+Vector3(0,0,1.41),pb+Vector3(0,0,1.41),Vector3(x,3.65,3.66))

func _pylon() -> void:
	_box("black",Vector3(16,17.5,-17),Vector3(4.3,35,1.8))
	for x in [13.75,18.25]: _box("steel",Vector3(x,17.5,-17),Vector3(.15,35,2))
	for row in range(12):
		_box("navy",Vector3(16,31-row*2.0,-15.98),Vector3(3.8,1.7,.15))
	_box("teal",Vector3(16,35,-17),Vector3(6,2.4,2.4))
	_sign("ScoringTowerSign","HOMESTEAD",Vector3(16,35,-15.75),.017)
	for row in range(12): _sign("TowerPosition%02d" % row,str(row+1),Vector3(14.7,31-row*2.0,-15.85),.028)

func _floodlight(x: float) -> void:
	_cylinder("steel",Vector3(x,5.8,11),.13,11.6)
	for side in [-1.0,1.0]:
		_beam("steel",Vector3(x,11.4,11),Vector3(x+side*2.1,12.2,11),.12)
		_box("black",Vector3(x+side*2.1,12.2,11),Vector3(1.4,.16,.8))
		_box("cream",Vector3(x+side*2.1,12.1,11),Vector3(1.2,.025,.65))

func _quad(key: String,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	# Keep directly emitted faces separate from append_from's indexed primitives.
	# Mixing them would leave the unindexed plaza/glass faces unreferenced.
	var face_key := key+"_faces"
	_materials[face_key] = _materials[key]
	var builder := _surface(face_key)
	for p in [a,c,b,a,d,c]:
		builder.set_normal((c-a).cross(b-a).normalized())
		builder.add_vertex(p)

func _cylinder(key: String,center: Vector3,radius: float,height: float) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 20
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,cylinder.get_mesh_arrays())
	_surface(key).append_from(mesh,0,Transform3D(Basis.IDENTITY,center))

func _sign(node_name: String,words: String,where: Vector3,pixel: float) -> void:
	var label := Label3D.new()
	label.name = node_name
	label.text = words
	label.position = where
	label.pixel_size = pixel
	label.font_size = 48
	label.modulate = Color("eeeee4")
	label.outline_size = 2
	add_child(label)
