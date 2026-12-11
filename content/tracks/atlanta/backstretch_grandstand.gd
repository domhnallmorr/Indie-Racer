@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Approximation of the former Weaver stand and central skybox for the 2001 era.
## The planted earth bank continues beyond both ends of the silver seating.
const STAND_HALF_LENGTH := 238.0
const BANK_HALF_LENGTH := 292.0
const FRONT_Z := -277.0

func build(paving: Material) -> void:
	for entry in [["deck","9ca39f"],["seats","c8ccc8"],["steel","a7afaa"],
		["supports","69736c"],["ivory","d4d1c4"],["glass","34484a"],
		["roof","a8aaa3"],["lamps","e1e0cc"]]:
		_material(entry[0],entry[1])
	_materials.glass.roughness = .32
	_build_bank(paving)
	for bay in range(34):
		_placement = _frame(Vector3(-231.0+bay*14.0,0,0))
		_seating_bay(bay)
	_placement = _frame(Vector3.ZERO)
	_central_skybox()
	_finish()

func _frame(local_origin: Vector3) -> Transform3D:
	var basis := Basis(Vector3.LEFT,Vector3.UP,Vector3.FORWARD)
	return Transform3D(basis,Vector3(0,0,FRONT_Z)+basis*local_origin)

func _seating_bay(bay: int) -> void:
	# Low terraced seating lies just above the earth slope, rather than on the
	# tall open towers used by the neighboring Elliott grandstand.
	for row in range(36):
		var y := 4.9+row*.37
		var z := row*.88+(2.8 if row >= 18 else 0.0)
		_box("deck",Vector3(0,y,z),Vector3(14,.14,.88))
		_box("deck",Vector3(0,y-.185,z-.44),Vector3(14,.37,.10))
		_box("seats",Vector3(0,y+.33,z+.14),Vector3(12.65,.12,.43))
		_box("seats",Vector3(0,y+.54,z+.39),Vector3(12.65,.18,.08))
		_box("deck",Vector3(-6.6,y-.17,z-.20),Vector3(.8,.12,.42))
	_box("deck",Vector3(0,11.3,16.8),Vector3(14,.20,3.7))
	_box("deck",Vector3(0,18.2,36.0),Vector3(14,.22,4))
	_rail(Vector3(-6.6,4.9,0),Vector3(-6.6,11.19,14.96))
	_rail(Vector3(-6.6,11.56,18.64),Vector3(-6.6,17.85,33.6))
	_rail(Vector3(-7,4.9,-.55),Vector3(7,4.9,-.55))
	_rail(Vector3(-7,18.2,37.8),Vector3(7,18.2,37.8))
	# Shallow frame feet meet the bank; visible side bracing supports the rim.
	for x in [-6.8,6.8]:
		for z in [0.0,12.0,24.0,36.0]:
			var ground := _bank_profile(z)
			var top := 4.9+maxf(0,z-(2.8 if z>16 else 0))*.37/.88
			_beam("supports",Vector3(x,ground-.15,z),Vector3(x,top,z),.18)
	if bay == 0 or bay == 33:
		var x := -7.0 if bay == 0 else 7.0
		_rail(Vector3(x,4.9,-.3),Vector3(x,11.19,14.96))
		_rail(Vector3(x,11.56,18.64),Vector3(x,18.2,37.8))
	if bay % 6 == 2:
		# Walk-up access to the front of the stand.
		for step in range(22):
			_box("deck",Vector3(0,.5+step*.2,-9.6+step*.43),Vector3(2.6,.14,.45))
		for side in [-1.0,1.0]:
			_rail(Vector3(side*1.22,.5,-9.6),Vector3(side*1.22,4.7,-.57))

func _central_skybox() -> void:
	# A compact central building, with four horizontal window bands and pale
	# projecting floor slabs. Width/storeys are inferred from the supplied image.
	_box("ivory",Vector3(0,17.0,47),Vector3(66,5,16))
	for floor_index in range(4):
		var y := 20.0+floor_index*3.2
		var width := 66.0-floor_index*2.0
		var front := 38.5+floor_index*.55
		_box("ivory",Vector3(0,y,47),Vector3(width,3.2,17.0-floor_index*1.1))
		_box("glass",Vector3(0,y+.15,front-.12),Vector3(width-1.2,1.95,.16))
		_box("ivory",Vector3(0,y-1.22,front-.52),Vector3(width+1.0,.60,1.2))
		for pane in range(23):
			var x := -width*.5+.6+pane*(width-1.2)/22.0
			_box("steel",Vector3(x,y+.15,front-.25),Vector3(.09,2.05,.20))
		# Return windows keep the building recognizable on the corner approach.
		for side in [-1.0,1.0]:
			_box("glass",Vector3(side*(width*.5+.04),y+.15,47),Vector3(.12,1.95,12.6-floor_index*.8))
			for z in [42.0,45.0,48.0,51.0]:
				_box("ivory",Vector3(side*(width*.5+.13),y+.15,z),Vector3(.16,2.0,.10))
	_box("ivory",Vector3(0,31.45,47),Vector3(62,1.0,15.5))
	_box("roof",Vector3(0,32.05,47),Vector3(63,.22,16.5))
	# Solid end stair cores tie the central tower to the rear concourse.
	for side in [-1.0,1.0]:
		_box("ivory",Vector3(side*33.9,23.7,50),Vector3(3.8,13.2,10))
		_box("roof",Vector3(side*33.9,30.4,50),Vector3(4.2,.22,10.4))
		for floor_index in range(3):
			_box("glass",Vector3(side*33.9,20.3+floor_index*3.2,44.91),Vector3(1.5,1.7,.12))
	for x in [-19.0,0.0,19.0]:
		_box("supports",Vector3(x,32.7,49),Vector3(3.8,1.1,2.8))

func _bank_profile(z: float) -> float:
	var profile := [Vector2(-12,-.16),Vector2(-6,1),Vector2(0,4.1),
		Vector2(10,8.25),Vector2(20,11.65),Vector2(30,15.85),
		Vector2(36,17.5),Vector2(48,17.5),Vector2(56,14.7),
		Vector2(68,8),Vector2(84,-.16)]
	for i in range(profile.size()-1):
		if z <= profile[i+1].x:
			return lerpf(profile[i].y,profile[i+1].y,inverse_lerp(profile[i].x,profile[i+1].x,z))
	return -.16

func _bank_vertex(x: float,z: float) -> Vector3:
	# Full height beneath all seats, then a rounded 48 m grassy end slope.
	var fade := 1.0-smoothstep(STAND_HALF_LENGTH+6.0,BANK_HALF_LENGTH,absf(x))
	var height := -.16+(_bank_profile(z)+.16)*fade
	var waviness := sin(x*.043)*sin(z*.18)*.10*fade
	return Vector3(-x,height+waviness,FRONT_Z-z)

func _build_bank(paving: Material) -> void:
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/homestead/ground_surface.gdshader")
	grass.set_shader_parameter("base_color",Color("697648"))
	grass.set_shader_parameter("secondary_color",Color("85835b"))
	var planted := SurfaceTool.new()
	planted.begin(Mesh.PRIMITIVE_TRIANGLES)
	planted.set_material(grass)
	var paved := SurfaceTool.new()
	paved.begin(Mesh.PRIMITIVE_TRIANGLES)
	paved.set_material(paving)
	for column in range(146):
		var x := -BANK_HALF_LENGTH+column*4.0
		for row in range(48):
			var z := -12.0+row*2.0
			# Include the stairs and skybox footprint, leaving the end slopes planted.
			var surface := paved if absf(x+2.0) <= STAND_HALF_LENGTH and z < 56.0 else planted
			var a := _bank_vertex(x,z)
			var b := _bank_vertex(x+4,z)
			var c := _bank_vertex(x+4,z+2)
			var d := _bank_vertex(x,z+2)
			for vertex in [a,b,c,a,c,d]:
				surface.set_smooth_group(0)
				surface.set_color(Color(0,0,0))
				surface.set_uv(Vector2(vertex.x,vertex.z))
				surface.add_vertex(vertex)
	planted.generate_normals()
	paved.generate_normals()
	var bank := MeshInstance3D.new()
	bank.name = "GrassBank"
	bank.mesh = paved.commit(planted.commit())
	add_child(bank)
	if not Engine.is_editor_hint(): bank.create_trimesh_collision()
