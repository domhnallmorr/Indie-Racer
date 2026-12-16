@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## 2001-era garage compound. Local X runs infield from the Pagoda and local Z
## runs toward Turn 1. Dimensions are fitted to the oval and period photographs.
const ENTRANCE_STATION := 122.0
const ENTRANCE_WIDTH := 12.0
# East of the Terrace service drive, behind the Pagoda end of the seating.
const MEDIA_CENTRE := Vector3(37,0,-99)
const MEDIA_LENGTH := 90.0
const MEDIA_ROOF := 21.3
const MEDIA_SCREEN := MEDIA_CENTRE + Vector3(-12,MEDIA_ROOF,0)
const SUITE_ROOF := 14.6
const SUITE_PITCH := 19.0
const PAVEMENT_Y := .15
const GARAGE_START := 137.0
const GARAGE_WIDTH := 19.0
const BAY_PITCH := 6.15
const CROSS_PASSAGE := 5.2
const END_WALL := 1.25
const GARAGE_LENGTH := 16*BAY_PITCH+CROSS_PASSAGE+2*END_WALL
const Transporters = preload("res://content/tracks/mile_oval/transporters/transporters.gd")
const ASPHALT = preload("res://content/tracks/indianapolis/asphalt.gdshader")
const MASONRY = preload("res://content/tracks/indianapolis/maintenance_masonry.gdshader")

func _ready() -> void:
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var pose: Dictionary = geometry.pagoda
	position = Vector3(pose.position[0],-.20,pose.position[2])
	rotation_degrees.y = float(pose.heading_deg)+180.0
	for entry in [["concrete","b7b2a7"],["trim","ccc8bd"],["steel","899296"],
			["roof","565756"],["metal_roof","b5bac0"],["shutters","adb0aa"],
			["glass","426268"],["interior","4c4a43"],
			["markings","ded8bf"],["blue_sign","254985"],["sign_checkers","8396b1"],
			["equipment","923b33"]]:
		_material(entry[0],entry[1])
	var block := ShaderMaterial.new()
	block.shader = MASONRY
	block.set_shader_parameter("base_colour",Color("959188"))
	_materials["block"] = block
	for entry: Array in [["paving","847d73"],["asphalt","54575c"]]:
		var surface := ShaderMaterial.new()
		surface.shader = ASPHALT
		surface.set_shader_parameter("asphalt_tone",Color(entry[1]))
		if entry[0] == "paving":
			surface.set_shader_parameter("concrete_panel_m",9.0)
		_materials[entry[0]] = surface
	_build_paving()
	_build_entrance()
	for index in range(3):
		_build_garage(["A","B","C"][index],54.0+index*38.0,index)
	_build_pit_front()
	_build_media_center()
	_build_legends_row()
	_build_support_garages()
	_park_transporters()
	_finish()

func _build_paving() -> void:
	# Pale concrete across the garage courts, with a separate asphalt staging lot.
	_pave("paving",-28.6,12,ENTRANCE_STATION-ENTRANCE_WIDTH*.5,ENTRANCE_STATION+ENTRANCE_WIDTH*.5)
	# Continue the concrete from the workstation apron to the garage shutters.
	_pave("paving",-18.5,12,36,ENTRANCE_STATION-ENTRANCE_WIDTH*.5)
	_pave("paving",-18.5,12,ENTRANCE_STATION+ENTRANCE_WIDTH*.5,284)
	# Retain the open paved link between pit lane and Pagoda Plaza.
	_pave("paving",-18.5,13.5,-53,-33)
	_pave("paving",21.5,54,MEDIA_CENTRE.z-MEDIA_LENGTH*.5-3,MEDIA_CENTRE.z+MEDIA_LENGTH*.5+3)
	_pave("paving",12,164,108,269)
	_pave("paving",12,30,269,284)
	_pave("paving",38,164,91,108)
	_pave("asphalt",164,229,108,264)
	_pave("asphalt",17,31,31,108)
	for edge in [-1,1]:
		_box("markings",Vector3(-3,PAVEMENT_Y+.009,ENTRANCE_STATION+edge*5.45),Vector3(32,.008,.09))
	# Faded paint on the transporter apron leaves a clear drive aisle at its edge.
	for i in range(11):
		_box("markings",Vector3(190+i*3.4,PAVEMENT_Y+.004,220),Vector3(.085,.006,23))
	_box("markings",Vector3(207,PAVEMENT_Y+.004,231.5),Vector3(34,.006,.085))

func _pave(key: String,x0: float,x1: float,z0: float,z1: float) -> void:
	_box(key,Vector3((x0+x1)*.5,PAVEMENT_Y*.5,(z0+z1)*.5),Vector3(x1-x0,PAVEMENT_Y,z1-z0))

func _build_entrance() -> void:
	var z := ENTRANCE_STATION
	var bridge_width := ENTRANCE_WIDTH+1.6
	_box("concrete",Vector3(1.6,5.25,z),Vector3(19.2,.9,bridge_width))
	for side: float in [-1.0,1.0]:
		var pier_z := z+side*(ENTRANCE_WIDTH*.5+.52)
		_box("block",Vector3(1.6,2.50,pier_z),Vector3(18.9,4.85,.88))
		_box("trim",Vector3(1.6,.24,pier_z),Vector3(19.05,.34,1.0))
	for x in [-7.95,11.15]:
		_rail(Vector3(x,5.7,z-bridge_width*.5),Vector3(x,5.7,z+bridge_width*.5))
	for offset in [-4.3,0.0,4.3]:
		_box("steel",Vector3(1.6,4.67,z+offset),Vector3(19.15,.27,.12))
	# The larger blue-and-gold sign debuted in 2001, on both faces.
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia","Liberation Serif","Times New Roman"])
	serif.font_weight = 700
	for face in [-1.0,1.0]:
		var x := -8.04 if face < 0 else 11.24
		_box("trim",Vector3(x,5.22,z),Vector3(.12,1.67,10.8))
		_box("blue_sign",Vector3(x+face*.08,5.22,z),Vector3(.08,1.45,10.57))
		for end in [-1.0,1.0]:
			for tile in range(4):
				var y := 5.66-(tile%2)*.24
				_box("sign_checkers",Vector3(x+face*.127,y,z+end*(4.68-tile*.24)),Vector3(.02,.23,.23))
		var sign := _label("GASOLINE ALLEY",Vector3(x+face*.15,5.23,z),90.0*face,.00745,155,Color("edc15b"))
		sign.font = serif
		sign.outline_size = 6
		sign.outline_modulate = Color("252626")

func _build_garage(letter: String,x: float,block_index: int) -> void:
	var center := GARAGE_START+GARAGE_LENGTH*.5
	_box("trim",Vector3(x,.13,center),Vector3(GARAGE_WIDTH+.28,.11,GARAGE_LENGTH))
	_box("roof",Vector3(x,4.56,center),Vector3(GARAGE_WIDTH+.60,.24,GARAGE_LENGTH+.60))
	_box("trim",Vector3(x,4.45,center),Vector3(GARAGE_WIDTH+.42,.15,GARAGE_LENGTH+.38))
	_box("interior",Vector3(x,2.18,center),Vector3(.3,4.0,GARAGE_LENGTH-.6))
	for end: float in [-1.0,1.0]:
		var z := center+end*(GARAGE_LENGTH*.5-END_WALL*.5)
		_box("block",Vector3(x,2.36,z),Vector3(GARAGE_WIDTH,4.48,END_WALL))
		_label(letter,Vector3(x,3.04,center+end*(GARAGE_LENGTH*.5+.025)),0 if end > 0 else 180,.015,135,Color("252521"))
		for window_offset in [-5.8,5.8]:
			_box("steel",Vector3(x+window_offset,2.99,center+end*(GARAGE_LENGTH*.5+.02)),Vector3(1.42,.70,.08))
			_box("glass",Vector3(x+window_offset,2.99,center+end*(GARAGE_LENGTH*.5+.071)),Vector3(1.29,.57,.035))
	for side: float in [-1.0,1.0]:
		var facade := x+side*(GARAGE_WIDTH*.5-.16)
		_box("block",Vector3(facade,3.96,center),Vector3(.32,1.06,GARAGE_LENGTH-2*END_WALL))
		_box("block",Vector3(facade,1.9,center),Vector3(.35,3.55,CROSS_PASSAGE+.15))
		_box("steel",Vector3(facade+side*.19,1.24,center),Vector3(.08,2.30,1.2))
		for bay in range(16):
			var z := GARAGE_START+END_WALL+(bay+.5)*BAY_PITCH
			if bay >= 8:
				z += CROSS_PASSAGE
			var number := bay+1 if side < 0 else 32-bay
			_build_bay(facade,side,z,"%s-%02d"%[letter,number],(bay+block_index+(1 if side > 0 else 0))%5)
	for z in [center-32,center+2,center+32]:
		_box("steel",Vector3(x+2,4.91,z),Vector3(1.45,.5,1.05))
		_box("metal_roof",Vector3(x+2,5.18,z),Vector3(1.60,.07,1.16))

func _build_bay(x: float,side: float,z: float,bay_name: String,variation: int) -> void:
	const OPENING_WIDTH := 4.65
	const HEIGHT := 3.42
	var pier_width := (BAY_PITCH-OPENING_WIDTH)*.5
	for edge in [-1.0,1.0]:
		_box("block",Vector3(x,1.83,z+edge*(OPENING_WIDTH+pier_width)*.5),Vector3(.32,3.50,pier_width))
		_box("steel",Vector3(x+side*.14,1.79,z+edge*OPENING_WIDTH*.5),Vector3(.38,HEIGHT,.095))
	var door_bottom := .16 if variation > 1 else (1.66 if variation == 1 else 2.98)
	var shutter_height := HEIGHT+.10-door_bottom
	var shutter_x := x-side*.16
	_box("shutters",Vector3(shutter_x,door_bottom+shutter_height*.5,z),Vector3(.14,shutter_height,OPENING_WIDTH))
	_box("steel",Vector3(shutter_x+side*.09,door_bottom+.035,z),Vector3(.07,.07,OPENING_WIDTH))
	if variation > 1:
		for panel in range(1,7):
			_box("steel",Vector3(shutter_x+side*.075,.16+panel*.465,z),Vector3(.025,.027,OPENING_WIDTH-.05))
		for pane in [-1,0,1]:
			_box("glass",Vector3(shutter_x+side*.085,2.40,z+pane*.92),Vector3(.03,.24,.70))
	else:
		var cabinet_x := x-side*2.35
		_box("equipment",Vector3(cabinet_x,.68,z+1.65),Vector3(.63,1.02,1.04))
		_box("steel",Vector3(cabinet_x,.1+1.06,z+1.65),Vector3(.67,.1,1.08))
	_box("interior",Vector3(x+side*.19,3.92,z),Vector3(.06,.38,1.30))
	_label(bay_name,Vector3(x+side*.236,3.93,z),90.0*side,.006,44,Color("e9deba"),75)

# May 2001 oval configuration. The temporary seats stand in front of the
# Grand Prix garages. Leave the cross-lane and both faces of its sign clear.
func _build_pit_front() -> void:
	for suite in range(12):
		var z := ENTRANCE_STATION + (suite-3.5)*SUITE_PITCH + (-8 if suite < 4 else 8)
		_box("block",Vector3(18.4,4.2,z),Vector3(13.2,8.2,SUITE_PITCH))
		for bay in range(3):
			var door := z+(bay-1)*SUITE_PITCH/3
			_box("interior",Vector3(11.76,2.77,door),Vector3(.1,5.25,5.67))
			_box("shutters",Vector3(11.69,2.72,door),Vector3(.1,5.08,5.44))
			_box("glass",Vector3(11.62,3.54,door),Vector3(.06,.68,5.32))
			_box("steel",Vector3(25.02,2.55,door),Vector3(.12,4.78,4.96))
		_box("trim",Vector3(18,8.35,z),Vector3(15,.48,SUITE_PITCH))
		_box("interior",Vector3(19.2,11.4,z),Vector3(11.5,5.6,SUITE_PITCH))
		_box("trim",Vector3(12.1,9.97,z),Vector3(3.2,.44,SUITE_PITCH))
		_rail(Vector3(10.55,10.19,z-9.45),Vector3(10.55,10.19,z+9.45))
		for x in [13.4,25.0]:
			_box("glass",Vector3(x,12.22,z),Vector3(.16,3.44,18.64))
			for pane in range(9):
				_box("trim",Vector3(x,12.2,z+(pane-4)*2.34),Vector3(.28,3.7,.105))
		_box("roof",Vector3(17.92,14.06,z),Vector3(15.15,.22,SUITE_PITCH))
		_box("metal_roof",Vector3(17.92,SUITE_ROOF-.24,z),Vector3(15.4,.48,SUITE_PITCH))
		_box("trim",Vector3(10.21,14.18,z),Vector3(.17,.85,SUITE_PITCH-.06))
		_box("steel",Vector3(22.8,SUITE_ROOF+.55,z+4),Vector3(2.4,1.1,3.9))
		for end in [-9.36,9.36]:
			_beam("steel",Vector3(10.6,8.56,z+end),Vector3(10.6,14,z+end),.16)
			_beam("steel",Vector3(10.6,12.94,z+end),Vector3(12.95,14,z+end),.15)

func _build_media_center() -> void:
	_placement = Transform3D(Basis.IDENTITY,MEDIA_CENTRE)
	_box("block",Vector3(0,10.5,0),Vector3(27.4,20.8,MEDIA_LENGTH))
	for level in range(4):
		var y := 5.2*level
		_box("trim",Vector3(0,y+1,0),Vector3(28.3,1.7,MEDIA_LENGTH+.45))
		_box("glass",Vector3(0,y+3.45,0),Vector3(27.94,3.28,MEDIA_LENGTH+.24))
		for side: float in [-1,1]:
			for pane in range(41):
				var z := MEDIA_LENGTH*(pane/40.0-.5)
				_box("steel",Vector3(side*14,y+3.45,z),Vector3(.26,3.4,.12))
			for pane in range(13):
				_box("steel",Vector3((pane-6)*2.32,y+3.45,side*(MEDIA_LENGTH*.5+.16)),Vector3(.11,3.4,.2))
	_box("metal_roof",Vector3(0,MEDIA_ROOF-.28,0),Vector3(29,.56,MEDIA_LENGTH+1))
	_box("roof",Vector3(8.5,MEDIA_ROOF+1,0),Vector3(6,2,9))
	_beam("steel",Vector3(6.5,MEDIA_ROOF,-5),Vector3(6.5,MEDIA_ROOF+7,-5),.14)
	_placement = Transform3D.IDENTITY
	_label("MEDIA CENTER",MEDIA_CENTRE+Vector3(-14.22,16.56,0),-90,.014,82,Color("193e51"))

func _build_legends_row() -> void:
	var center := Vector3(35,0,192)
	_box("block",center+Vector3(0,3.35,0),Vector3(14,6.45,112))
	_box("metal_roof",center+Vector3(0,6.69,0),Vector3(14.55,.30,112.6))
	for side in [-1.0,1.0]:
		_box("trim",center+Vector3(side*7.05,3.38,0),Vector3(.24,.25,112.4))
		for unit in range(14):
			var z := center.z-52+unit*8.0
			_box("steel",Vector3(center.x+side*7.02,4.69,z),Vector3(.16,1.7,6.40))
			_box("glass",Vector3(center.x+side*7.12,4.69,z),Vector3(.12,1.48,6.18))
			_box("trim",Vector3(center.x+side*7.20,4.69,z),Vector3(.11,1.53,.08))
			_box("steel",Vector3(center.x+side*7.02,1.32,z+1.9),Vector3(.16,2.27,1.96))
	# Terrace and broad steps on the side facing the alley.
	_box("concrete",Vector3(center.x,3.22,134.5),Vector3(13.9,.26,3.6))
	for step in range(18):
		var height := .29+float(step)*.172
		_box("concrete",Vector3(center.x,height*.5,126.65+step*.346),Vector3(4.0,height,.346))
	for x in [center.x-1.95,center.x+1.95]:
		_beam("steel",Vector3(x,1.34,126.65),Vector3(x,4.30,132.54),.055)
		for i in range(4):
			var fraction := float(i)/3.0
			var start := Vector3(x,lerpf(.29,3.21,fraction),lerpf(126.65,132.54,fraction))
			_beam("steel",start,start+Vector3.UP*1.05,.055)
	for x in [center.x-5.9,center.x+5.9]:
		_rail(Vector3(x,3.35,133.0),Vector3(x,3.35,136.2))
	_label("LEGENDS ROW",Vector3(center.x,5.08,135.95),180,.009,92,Color("e0d9ca"))

func _build_support_garages() -> void:
	# Lower supplier building on the opposite side of the main cross-lane.
	_box("block",Vector3(103,2.15,101),Vector3(119,4.05,14))
	_box("roof",Vector3(103,4.23,101),Vector3(119.5,.18,14.4))
	for i in range(15):
		var x := 47+i*8.0
		_box("shutters",Vector3(x,1.74,108.02),Vector3(4.0,2.98,.15))
		_box("interior",Vector3(x,3.60,108.06),Vector3(1.76,.31,.06))
		_box("steel",Vector3(x+2.9,1.20,108.025),Vector3(1.02,2.24,.11))

func _park_transporters() -> void:
	var haulers := Transporters.new()
	haulers.name = "PaddockTransporters"
	haulers.parking_liveries = [["PENSKE","af2b29"],["TARGET","c92129"],["PENNZOIL","dfb21c"],["TEAM MENARD","d24833"]]
	for row in range(3):
		for slot in range(8):
			var heading := PI if row == 1 else 0.0
			var at := Vector3(172+slot*6.8,PAVEMENT_Y,133+row*43.5)
			haulers.placements.append(Transform3D(Basis(Vector3.UP,heading),at))
	add_child(haulers)

func _label(words: String,at: Vector3,heading: float,pixel: float,font_px: int,tint: Color,distance := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.position = at
	label.rotation_degrees.y = heading
	label.pixel_size = pixel
	label.font_size = font_px
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.visibility_range_end = distance
	add_child(label)
	return label
