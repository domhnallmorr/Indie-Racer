@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Turn 4 glass-fronted landmark and lower bleachers, from April 2013 imagery.
## Approximate dimensions fitted to the imported oval; the building is level.
func build(seating_frames: Array[Transform3D],building_frame: Transform3D) -> void:
	for entry in [["deck","999e9c"],["seats","c5c9c6"],["steel","b4b7ae"],
		["supports","646d69"],["sandstone","b9a47c"],["trim","d1c8ac"],
		["glass","344b4c"],["glass_light","384f50"],["glass_dark","304748"],
		["roof","b9b8a8"],["lamps","e5e2cb"]]:
		_material(entry[0],entry[1])
	for key in ["glass","glass_light","glass_dark"]:
		_materials[key].roughness = .28
		_materials[key].metallic_specular = .5
	for bay in range(seating_frames.size()):
		_placement = seating_frames[bay]
		_placement.basis.x *= 1.0/maxf(_placement.basis.z.z,.6)
		_lower_bleachers(bay)
	_placement = building_frame
	_suite_block()
	_finish()

func _lower_bleachers(bay: int) -> void:
	for row in range(24):
		var y := 2.4+row*.46
		var z := row*.85
		_box("deck",Vector3(0,y,z),Vector3(14.5+z*.03,.13,.85))
		_box("seats",Vector3(0,y+.34,z+.15),Vector3(12.6,.12,.42))
		_box("seats",Vector3(0,y+.59,z+.39),Vector3(12.6,.23,.08))
		_box("deck",Vector3(-6.55,y-.21,z-.22),Vector3(.9,.12,.42))
	_box("deck",Vector3(0,13.2,21.8),Vector3(15.2,.22,4))
	_rail(Vector3(-6.7,2.4,0),Vector3(-6.7,13.2,20.4))
	_rail(Vector3(-7,2.4,-.5),Vector3(7,2.4,-.5))
	_rail(Vector3(-7,13.2,23.7),Vector3(7,13.2,23.7))
	for x in [-6.8,6.8]:
		_beam("supports",Vector3(x,-6,0),Vector3(x,13.2,22),.22)
		for z in [0.0,10.0,22.0]:
			var top: float = 2.4+z*.49
			_beam("steel",Vector3(x,-8,z),Vector3(x,top,z),.23)
			_beam("steel",Vector3(-6.8,-5,z),Vector3(6.8,top,z),.14)
			_beam("steel",Vector3(6.8,-5,z),Vector3(-6.8,top,z),.14)
	# Open front framing and repeated paired stair flights, as in the reference.
	if bay % 2 == 0:
		_box("deck",Vector3(0,2.4,-2.2),Vector3(2.4,.18,3.8))
		for side in [-1.0,1.0]:
			for step in range(12):
				_box("deck",Vector3(side*(1.3+step*.34),2.3-step*.19,-2.2),Vector3(.36,.12,2.3))
			_rail(Vector3(side*1.3,2.3,-3.3),Vector3(side*5.05,.2,-3.3))

func _suite_block() -> void:
	# A wide, shallow six-tier curtain wall, distinct from the two-level main
	# grandstand suites. The tan plinth cantilevers over the lower glazed band.
	const WIDTH := 126.0
	const FRONT := 25.0
	const BOTTOM := 17.5
	const FLOOR_HEIGHT := 3.6
	var foundation := -_placement.origin.y-.2
	_box("sandstone",Vector3(0,(39.6+foundation)*.5,34.2),Vector3(WIDTH,39.6-foundation,18))
	_box("glass_dark",Vector3(0,14.2,24.90),Vector3(WIDTH-1.4,4.7,.14))
	_box("sandstone",Vector3(0,14.2,24.65),Vector3(9,5.3,.65))
	for column in range(43):
		var x := -63.0+column*3.0
		_box("trim",Vector3(x,14.2,24.72),Vector3(.10,4.9,.24))
	_box("sandstone",Vector3(0,16.9,33.8),Vector3(WIDTH+2,1.0,20))
	_box("trim",Vector3(0,17.45,24.3),Vector3(WIDTH+2,.18,.65))
	for floor_index in range(6):
		var y := BOTTOM+FLOOR_HEIGHT*(floor_index+.5)
		for pane in range(84):
			var x := -62.25+pane*1.5
			var keys := ["glass","glass","glass_light","glass_dark","glass"]
			var key: String = keys[(pane*7+floor_index*3)%keys.size()]
			_box(key,Vector3(x,y,FRONT-.10),Vector3(1.48,FLOOR_HEIGHT-.12,.14))
		_box("trim",Vector3(0,y-FLOOR_HEIGHT*.5,FRONT-.24),Vector3(WIDTH,.16,.34))
		# Thin transom halfway up each floor, visible against the dark glass.
		_box("steel",Vector3(0,y-.60,FRONT-.23),Vector3(WIDTH,.055,.20))
	for column in range(85):
		var x := -63.0+column*1.5
		var major := column % 7 == 0
		_box("trim" if major else "steel",Vector3(x,28.3,FRONT-.25),Vector3(.28 if major else .10,21.8,.40 if major else .22))
		if major:
			_beam("sandstone",Vector3(x,11.3,26),Vector3(x,17.1,24.0),.40)
	# Return glazing and floor bands make the block readable on corner approach.
	for side in [-1.0,1.0]:
		for floor_index in range(6):
			var y := BOTTOM+FLOOR_HEIGHT*(floor_index+.5)
			_box("glass_dark",Vector3(side*63.08,y,34),Vector3(.12,3.3,15.8))
			_box("trim",Vector3(side*63.18,y-1.8,34),Vector3(.30,.18,18))
		for z in [26.0,29.0,32.0,35.0,38.0,41.0]:
			_box("trim",Vector3(side*63.2,28.3,z),Vector3(.32,21.8,.12))
	_box("trim",Vector3(0,39.4,34),Vector3(WIDTH+1.2,.65,19.3))
	_box("roof",Vector3(0,39.8,34),Vector3(WIDTH+1.7,.20,19.8))
	for light in range(11):
		var x := -59.0+light*11.8
		_beam("steel",Vector3(x,39.8,27),Vector3(x,43.5,26),.15)
		_beam("supports",Vector3(x-2.1,43.5,26),Vector3(x+2.1,43.5,26),.12)
		for lamp in range(5):
			_box("supports",Vector3(x-1.8+lamp*.9,43.5,26),Vector3(.65,.43,.5))
			_box("lamps",Vector3(x-1.8+lamp*.9,43.5,25.72),Vector3(.52,.30,.08))
