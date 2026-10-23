@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Photo-inspired frontstretch bleachers and the cream/teal Speedway Terrace.
## Local +Z is away from the track. Dimensions are scenery approximations.
func build() -> void:
	for entry in [["deck","a8ada9"],["blue_seats","659bc3"],["cream_seats","e0d5ad"],
		["steel","939e9e"],["structure","59676a"],["stucco","d9c59a"],
		["glass","244e55"],["teal","407f80"],["roof","b7bab1"],["lamps","ece7d2"]]:
		_material(entry[0],entry[1])
	_materials.glass.roughness = .25
	_placement = Transform3D(Basis(Vector3.UP,.0129),Vector3(-15,.25,241))
	# Fifty rows, divided by a public cross aisle. Three broad seat-color blocks.
	var bay_width := 14.0
	var length := 700.0
	for row in range(50):
		var z := row*.79 + (3.2 if row >= 24 else 0.0)
		var y := 3.2+row*.43
		_box("deck",Vector3(0,y,z),Vector3(length,.15,.79))
		for bay in range(50):
			var x := -length*.5+(bay+.5)*bay_width
			var key := "cream_seats" if bay >= 17 and bay < 33 else "blue_seats"
			_box(key,Vector3(x,y+.30,z+.12),Vector3(bay_width-1.6,.10,.40))
			_box(key,Vector3(x,y+.57,z+.34),Vector3(bay_width-1.6,.28,.09))
			_box("deck",Vector3(x-bay_width*.5+.65,y-.19,z-.20),Vector3(1.3,.12,.39))
	_box("deck",Vector3(0,13.2,20),Vector3(length,.23,3.25))
	_box("deck",Vector3(0,24.55,43.8),Vector3(length,.25,3.4))
	_box("deck",Vector3(0,3.08,-2.2),Vector3(length,.25,3.7))
	for bay in range(51):
		var x := -350.0+bay*bay_width
		_beam("structure",Vector3(x,2.8,0),Vector3(x,24.3,42),.24)
		for z in [0.0,18.0,31.0,44.5]:
			var top: float = 3.2+z*.48
			_beam("structure",Vector3(x,-.3,z),Vector3(x,top,z),.26)
		if bay < 50:
			_beam("structure",Vector3(x,0,44),Vector3(x+14,24.3,44),.13)
			_beam("structure",Vector3(x+14,0,44),Vector3(x,24.3,44),.13)
		if bay > 0 and bay < 50:
			_rail(Vector3(x,3.25,0),Vector3(x,13.1,18.1))
			_rail(Vector3(x,13.6,22.2),Vector3(x,24.4,42))
	_rail(Vector3(-350,3.2,-4),Vector3(350,3.2,-4))
	_rail(Vector3(-350,24.65,45),Vector3(350,24.65,45))
	for side in [-1.0,1.0]:
		_rail(Vector3(side*350,3.2,0),Vector3(side*350,24.5,42))
	# Visible stair bridges across the open steelwork beneath the lower seats.
	for x in [-322.0,-252.0,-182.0,-112.0,-42.0,42.0,112.0,182.0,252.0,322.0]:
		_box("deck",Vector3(x,3.1,-5),Vector3(4,.18,3))
		for side in [-1.0,1.0]:
			for step in range(16):
				_box("deck",Vector3(x+side*(2.3+step*.32),3.0-step*.19,-5),Vector3(.34,.12,2))
			_rail(Vector3(x+side*2.3,3,-6),Vector3(x+side*7.1,.15,-6))
			_beam("structure",Vector3(x+side*1.7,0,-5),Vector3(x+side*1.7,3.1,-5),.16)
	_suites()
	# Repeated floodlight banks establish the characteristic roofline silhouette.
	for x in range(-336,337,56):
		var base_y := 41.0 if abs(x) < 135 else 24.7
		_beam("steel",Vector3(x,base_y,44),Vector3(x,base_y+7.5,44),.25)
		_beam("structure",Vector3(x-3.2,base_y+7.3,43.7),Vector3(x+3.2,base_y+7.3,43.7),.17)
		for column in range(6):
			for row in range(2):
				_box("structure",Vector3(x-2.6+column*1.04,base_y+7.0+row*.62,43.6),Vector3(.88,.47,.42))
				_box("lamps",Vector3(x-2.6+column*1.04,base_y+7.0+row*.62,43.36),Vector3(.70,.34,.03))
	_finish()

func _suites() -> void:
	# Long cream building with horizontal dark glazing and projecting floor bands.
	_box("stucco",Vector3(0,32.6,49.5),Vector3(260,15.3,13.5))
	for floor_index in range(4):
		var y := 26.9+floor_index*3.75
		_box("stucco",Vector3(0,y-1.55,48.8),Vector3(265,.48,16.4))
		_box("glass",Vector3(0,y,42.68),Vector3(247,2.65,.14))
		for x in range(-120,121,8):
			_box("stucco",Vector3(x,y,42.48),Vector3(.22,2.8,.35))
		for side in [-1.0,1.0]:
			_box("glass",Vector3(side*130.05,y,49.5),Vector3(.12,2.55,11.0))
	_box("roof",Vector3(0,40.5,49.4),Vector3(267,.45,16.8))
	# Small elevated green-glazed control pavilion at the centre of the roof.
	_box("stucco",Vector3(0,42.1,49),Vector3(22,3,10))
	_box("glass",Vector3(0,42.4,43.9),Vector3(20,2.1,.12))
	for x in [-8.0,-4.0,0.0,4.0,8.0]:
		_box("stucco",Vector3(x,42.4,43.7),Vector3(.16,2.4,.25))
	for side in [-1.0,1.0]:
		_box("teal",Vector3(side*5.9,44.2,49),Vector3(12.5,.24,11),Basis(Vector3.BACK,side*-.13))
	var sign := Label3D.new()
	sign.name = "SpeedwayTerraceSign"
	sign.text = "H O M E S T E A D - M I A M I   S P E E D W A Y"
	sign.font_size = 96
	sign.pixel_size = .035
	sign.modulate = Color("244d50")
	sign.outline_size = 0
	sign.transform = _placement*Transform3D(Basis(Vector3.UP,PI),Vector3(0,24.7,42.35))
	add_child(sign)
