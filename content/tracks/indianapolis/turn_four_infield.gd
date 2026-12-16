@tool
extends "res://content/tracks/indianapolis/parking_mesh_builder.gd"
## Oval race-day equipment in the gap between the USGP apron and Tower Terrace.
## Coordinates use the imported track frame. +X follows the straight, +Z faces the stands.
const REPLAY = preload("res://content/tracks/indianapolis/turn_four_replay.webp")
const VIDEO = preload("res://content/tracks/indianapolis/turn_four_video.gdshader")
const BOARD := Vector3(-404,-.2,302)
const ROOF_HEIGHT := 20.43
const PAD_LEVEL := -.154

func _ready() -> void:
	for spec in [["steel","8d989a"],["frame","414d52"],["white","f7f5eb"],
			["tyres","24272a"],["glass","204255"],["red","ef3731"],
			["gold","ffb52e"],["skin","c98d66"]]:
		_material(spec[0],spec[1])
	_materials["asphalt"] = get_node("../TerraceInfield/asphalt").material_override
	var display := ShaderMaterial.new()
	display.shader = VIDEO
	display.set_shader_parameter("replay",REPLAY)
	_materials["Replay"] = display
	_video_board(BOARD,-.74,7.8,true)
	# Centres of upper bays 1 and 3, directly over the glazed rooms.
	for x in [-200.1,-71.1]:
		_video_board(Vector3(x,ROOF_HEIGHT,288.2),0,1.35)
	# Share the replay and its draw call with the other three pit-front screens.
	var pits := get_node("../GasolineAlley") as Node3D
	var layout := pits.transform
	# The media roof sits farther infield. Lift the face clear of the suite eaves.
	_video_board(layout*pits.MEDIA_SCREEN,0,6.25)
	for station in [57.0,221.0]:
		_video_board(layout*Vector3(15,pits.SUITE_ROOF,station),0,1.35)
	_tyre_wall()
	_camera_tower()
	_service_lane()
	_recovery_post()
	_finish()

func _video_board(at: Vector3,yaw: float,clearance: float,ground_mount := false) -> void:
	_placement = Transform3D(Basis(Vector3.UP,yaw),at)
	# Twin braced towers, concrete pads, rear catwalk and safety rails.
	for side: float in [-1,1]:
		var x := side*3.1
		_box("steel",Vector3(x,.13,0),Vector3(1.75,.3,2.4))
		for z in [-.76,.76]:
			_box("frame",Vector3(x,clearance*.5,z),Vector3(.32,clearance,.32))
			_beam("steel",Vector3(x,.22,z),Vector3(x,clearance,-z),.14)
		_beam("frame",Vector3(x,.24,0),Vector3(-x,clearance,0),.18)
		_box("steel",Vector3(x,clearance+3.75,-.7),Vector3(.25,7.5,.28))
	_box("frame",Vector3(0,clearance+.03,-.5),Vector3(10.3,.28,2.65))
	_rail(Vector3(-5,clearance+.15,-1.76),Vector3(5,clearance+.15,-1.76))
	_box("frame",Vector3(0,clearance+3.76,0),Vector3(9.68,7.33,1.18))
	_box("tyres",Vector3(0,clearance+3.76,.61),Vector3(9.25,7.02,.16))
	var face := QuadMesh.new()
	face.size = Vector2(8.84,6.70)
	_surface("Replay").append_from(face,0,_placement.translated_local(Vector3(0,clearance+3.76,.71)))
	_box("white",Vector3(0,clearance+8.04,0),Vector3(9.7,1.27,1.22))
	_box("red",Vector3(0,clearance+7.47,.63),Vector3(9.7,.14,.08))
	_box("glass",Vector3(0,clearance+8.76,0),Vector3(10,.2,1.45))
	_sign("INDIANAPOLIS",Vector3(0,clearance+8.1,.64),.016,Color("153747"))
	for side: float in [-1,1]:
		for row in range(4):
			for col in range(2):
				var x := side*(4.56-(col*2+row%2)*.24)
				_box("tyres",Vector3(x,clearance+7.76+row*.24,.634),Vector3(.24,.24,.04))
	if ground_mount:
		for x in [-.28,.28]:
			_box("steel",Vector3(x,4,-1.83),Vector3(.06,8,.06))
		for i in range(25):
			_box("steel",Vector3(0,.32+i*.31,-1.83),Vector3(.59,.045,.045))
		for x in [6.4,7.6]:
			_box("steel",Vector3(x,.79,0),Vector3(1.1,1.58,.85))
			for y in [.27,.39,.51]:
				_box("frame",Vector3(x,y,.435),Vector3(.75,.05,.03))
	_placement = Transform3D.IDENTITY

func _sign(value: String,at: Vector3,scale_m: float,tint: Color,orientation := Basis.IDENTITY) -> void:
	var label := Label3D.new()
	label.text = value
	label.font_size = 64
	label.outline_size = 0
	label.modulate = tint
	label.pixel_size = scale_m
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.transform = _placement*Transform3D(orientation,at)
	add_child(label)

func _tyre_wall() -> void:
	# Follow the curve behind the access fence, leaving the USGP turn-off clear.
	for i in range(80):
		var x := -550+i*.76
		var z := 317.4-pow(minf(x+503,0),2)/455.0
		var paint := "white" if (i>>3)%2 else "red"
		for layer in range(4):
			_cylinder(paint,Vector3(x,-.04+layer*.325,z),.38,.315)
		_cylinder("tyres",Vector3(x,1.1,z),.21,.025)

func _camera_tower() -> void:
	_placement = Transform3D(Basis(Vector3.UP,-.56),Vector3(-438,-.2,281))
	for x in [-1.6,1.6]:
		for z in [-1.4,1.4]:
			_box("frame",Vector3(x,.12,z),Vector3(.65,.24,.65))
			_box("steel",Vector3(x,4.7,z),Vector3(.12,9.4,.12))
			for i in range(3):
				var corner := Vector3(x,i*2.7,z)
				_beam("steel",corner,Vector3(-x,(i+1)*2.7,z),.075)
				_beam("steel",corner,Vector3(x,(i+1)*2.7,-z),.075)
				_beam("frame",corner,Vector3(-x,i*2.7,z),.09)
		_rail(Vector3(x,8.2,-1.4),Vector3(x,8.2,1.4))
	for z in [-1.4,1.4]:
		_rail(Vector3(-1.6,8.2,z),Vector3(1.6,8.2,z))
	_box("frame",Vector3(0,8.1,0),Vector3(3.55,.25,3.15))
	_box("white",Vector3(0,10.64,0),Vector3(3.9,.18,3.45))
	for x in [-1.6,1.6]:
		for z in [-1.4,1.4]:
			_beam("steel",Vector3(x,9.3,z),Vector3(x,10.6,z),.08)
	for x in [-.52,.52]:
		for z in [-.22,.84]:
			_beam("tyres",Vector3(x,8.2,z),Vector3(0,9.46,.31),.075)
	_box("frame",Vector3(0,9.66,.35),Vector3(.55,.53,1.25))
	_box("tyres",Vector3(0,9.66,1.11),Vector3(.66,.62,.38))
	_cylinder("glass",Vector3(0,9.66,1.31),.25,.04,Basis(Vector3.RIGHT,PI*.5))
	_person(Vector3(0,8.22,-.62),"glass")
	_placement = Transform3D.IDENTITY

func _service_lane() -> void:
	# Continue the existing 8 m lane at the north end of TerraceInfield.
	var outline := PackedVector2Array([Vector2(-223.55,271.29),Vector2(-253,271.29),
		Vector2(-266,284.3),Vector2(-304,284.3),Vector2(-304,304),
		Vector2(-270,304),Vector2(-270,292.3),Vector2(-262.7,292.3),
		Vector2(-249.7,279.29),Vector2(-223.55,279.29)])
	var triangles := Geometry2D.triangulate_polygon(outline)
	var surface := _surface("asphalt")
	# Counter-clockwise 2D triangles become clockwise when Y maps to world Z.
	for index in triangles:
		var p := outline[index]
		surface.set_normal(Vector3.UP)
		surface.add_vertex(Vector3(p.x,PAD_LEVEL,p.y))
	for x in [-301,-295,-289,-283]:
		_box("white",Vector3(x,PAD_LEVEL+.01,296),Vector3(.13,.01,9))
	# Farm gates, public address horns and painted infield lettering.
	for side: float in [-1,1]:
		var post := Vector3(-246,0,275.29+side*4.3)
		_box("steel",post+Vector3.UP*.8,Vector3(.18,2,.18))
		for y in [.24,1.52]:
			_beam("white",post+Vector3.UP*y,post+Vector3(-4.2,y,0),.09)
		_beam("white",post+Vector3(0,.24,0),post+Vector3(-4.2,1.52,0),.07)
		_beam("white",post+Vector3(-4.2,.24,0),post+Vector3(-4.2,1.52,0),.09)
	for x in [-421,-318,-256]:
		_cylinder("steel",Vector3(x,4.4,313),.105,9.2)
		for y in [7.6,8.65]:
			_box("frame",Vector3(x,y,313.38),Vector3(.88,.65,.76))
			_box("tyres",Vector3(x,y,313.81),Vector3(1,.74,.18))
	_sign("INDY 500",Vector3(-358,-.15,299),.182,Color("f7f5de"),Basis(Vector3.RIGHT,-PI*.5))
	for side: float in [-1,1]:
		for i in range(3):
			_box("white",Vector3(-358+side*(35-i*1.6),-.16,295+i*3),Vector3(12-i*3.2,.018,1.7))

func _recovery_post() -> void:
	for i in range(3):
		var at := Vector3(-298+i*6,PAD_LEVEL,296)
		_placement = Transform3D(Basis(Vector3.UP,-.22),at)
		_truck(["ambulance","tow","pickup"][i])
	_placement = Transform3D(Basis.IDENTITY,Vector3(-276,PAD_LEVEL,299))
	for x in [-2.4,2.4]:
		for z in [-2,2]:
			_box("white",Vector3(x,1.27,z),Vector3(.085,2.6,.085))
	_box("red",Vector3(0,2.5,0),Vector3(5.15,.42,4.4))
	for side: float in [-1,1]:
		_box("white",Vector3(0,3.04,side*1.06),Vector3(5.12,.12,2.35),Basis(Vector3.RIGHT,side*.36))
	_box("frame",Vector3(0,.86,-.76),Vector3(3,.13,1))
	for x in [-1.25,1.25]:
		_box("steel",Vector3(x,.4,-.76),Vector3(.18,.8,.82))
	_box("glass",Vector3(.65,1.17,-.76),Vector3(.67,.52,.45))
	_box("white",Vector3(1.7,.32,-1),Vector3(.72,.64,.65))
	_box("red",Vector3(1.7,.63,-1),Vector3(.74,.12,.67))
	for at in [Vector3(-1,0,.2),Vector3(1.3,0,2),Vector3(-5,0,3),Vector3(-14.7,0,3.8)]:
		_person(at,"gold")
	_placement = Transform3D.IDENTITY

func _truck(kind: String) -> void:
	var paint := "white" if kind == "ambulance" else "red"
	_box("tyres",Vector3(0,.53,0),Vector3(1.8,.26,5.9))
	_box(paint,Vector3(0,.94,1.62),Vector3(2.12,.79,2.97))
	_box("glass",Vector3(0,1.72,1.02),Vector3(2,.84,1.68))
	_box(paint,Vector3(0,2.18,1.02),Vector3(2.14,.14,1.83))
	_box("frame",Vector3(0,1,3.12),Vector3(1.3,.44,.08))
	for row in range(4):
		_box("steel",Vector3(0,.84+.1*row,3.17),Vector3(1.25,.04,.025))
	_box("steel",Vector3(0,.61,3.15),Vector3(2.19,.25,.16))
	_box("steel",Vector3(0,.61,-3.12),Vector3(2.19,.23,.16))
	_box("tyres",Vector3(0,1.82,1.87),Vector3(.04,.64,.03))
	for side: float in [-1,1]:
		for z in [1.71,.32]:
			_box(paint,Vector3(side*.992,1.71,z),Vector3(.11,.87,.13))
		_box("white",Vector3(side*.86,1.1,3.12),Vector3(.37,.2,.08))
		_box("gold",Vector3(side*.86,.92,3.12),Vector3(.37,.1,.08))
		_box("frame",Vector3(side*1.07,1.26,.65),Vector3(.05,.06,.24))
		_box("gold",Vector3(side*.56,2.36,1),Vector3(.77,.21,.33))
		_box("frame",Vector3(side*1.16,1.5,1.62),Vector3(.29,.27,.12))
		for axle in [-1.95,2.18]:
			_cylinder("tyres",Vector3(side*1.01,.44,axle),.44,.32,Basis(Vector3.FORWARD,PI*.5))
			_cylinder("steel",Vector3(side*1.18,.44,axle),.24,.04,Basis(Vector3.FORWARD,PI*.5))
	if kind == "ambulance":
		_box("white",Vector3(0,1.73,-1.59),Vector3(2.46,2.36,3.58))
		_box("red",Vector3(0,1.36,-1.59),Vector3(2.49,.34,3.61))
		for side: float in [-1,1]:
			_box("red",Vector3(side*.91,2.71,.23),Vector3(.46,.19,.09))
			_box("glass",Vector3(side*.58,2,-3.39),Vector3(.82,.62,.06))
			for size in [Vector3(.04,.27,1),Vector3(.04,1,.27)]:
				_box("glass",Vector3(side*1.23,2.22,-1.59),size)
		_sign("AMBULANCE",Vector3(0,2.69,.24),.0032,Color("b82022"))
	else:
		_box(paint,Vector3(0,.72,-1.45),Vector3(2.15,.37,3.16))
		for side: float in [-1,1]:
			_box(paint,Vector3(side*1.02,1.1,-1.45),Vector3(.14,.55,3.16))
			_box("white",Vector3(side*1.09,1,-.04),Vector3(.035,.18,5.91))
		_box(paint,Vector3(0,1.09,-2.97),Vector3(2.12,.52,.16))
		if kind == "tow":
			_beam("gold",Vector3(0,.97,-.25),Vector3(0,3.48,-3.47),.39)
			_beam("steel",Vector3(0,.98,-2),Vector3(0,2.87,-2.74),.17)
			_beam("tyres",Vector3(0,3.5,-3.47),Vector3(0,1.74,-3.47),.055)
			_box("frame",Vector3(0,1.71,-3.47),Vector3(.38,.31,.25))
