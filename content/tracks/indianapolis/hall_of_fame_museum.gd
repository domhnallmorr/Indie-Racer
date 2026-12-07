@tool
extends "res://content/tracks/indianapolis/parking_mesh_builder.gd"
## The pre-renovation museum and the Gate 2 approach. Local +Z faces the short
## chute (south), and +X is east. Footprints are fitted to the 2001 aerial.
const ASPHALT = preload("res://content/tracks/indianapolis/asphalt.gdshader")
const PAVEMENT_Y := .15
const TUNNEL_X := -6.0
const TUNNEL_WIDTH := 12.8
const RAMP_START := 120.0
const PORTAL_Z := 154.0
const PORTAL_FLOOR := -2.85

func _ready() -> void:
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var pagoda: Dictionary = geometry.pagoda
	# Approximate map offsets from the Pagoda to the museum's south façade.
	position = Vector3(pagoda.position[0]+348.0,-.2,pagoda.position[2]-395.0)
	rotation_degrees.y = float(pagoda.heading_deg)+180.0
	for entry in [["quartz","d2d3cb"],["recess","a7aaa6"],["roof","a3a39b"],
			["glass","334851"],["glass_light","4b636b"],["steel","b7bcb8"],
			["walkway","b9b6a4"],["curb","c5c1ae"],["portal","161c22"],
			["white_paint","e2dcc7"],["yellow_paint","e0b94f"],["hedges","5f7836"],
			["water","52767d"],["spray","cddee3"],["emblem","c5a052"],
			["red","b53637"],["blue","293f75"],["green","287855"],["black","252628"],
			["tyres","282929"],["silver","b6b9b6"],["maroon","793c41"],
			["navy","3e526a"],["sand","aaa28f"],["white","deddd5"]]:
		_material(entry[0],entry[1],true)
	_materials.glass.roughness = .42
	var quartz: StandardMaterial3D = _materials.quartz
	quartz.emission_enabled = true
	quartz.emission = Color("c2beb0")
	quartz.emission_energy_multiplier = .14
	for entry: Array in [["access_roads","5d6062"],["car_park","55585b"]]:
		var material := ShaderMaterial.new()
		material.shader = ASPHALT
		material.set_shader_parameter("asphalt_tone",Color(entry[1]))
		_materials[entry[0]] = material
	_build_museum()
	_build_forecourt()
	_build_roads()
	_build_parking()
	_build_tunnel()
	_plant_trees()
	_finish()

func tunnel_ground_opening() -> Rect2:
	var a := transform*Vector3(TUNNEL_X-TUNNEL_WIDTH*.5,0,RAMP_START)
	var b := transform*Vector3(TUNNEL_X+TUNNEL_WIDTH*.5,0,PORTAL_Z)
	return Rect2(Vector2(a.x,a.z),Vector2(b.x-a.x,b.z-a.z)).abs()

func _build_museum() -> void:
	_box("quartz",Vector3(0,5.25,-28.25),Vector3(68,10.5,55))
	_box("roof",Vector3(0,10.49,-28.25),Vector3(66.9,.13,54))
	_box("quartz",Vector3(0,10.58,-.87),Vector3(68,.24,.46))
	_box("quartz",Vector3(0,9.95,-.61),Vector3(68,1.42,.25))
	for side: float in [-1,1]:
		_box("quartz",Vector3(side*41.7,3.54,-28),Vector3(15.4,7.08,47))
		_box("roof",Vector3(side*41.7,7.10,-28),Vector3(14.75,.16,46))
		for fin in range(7):
			var x := side*(34.9+fin*2.15)
			_box("quartz",Vector3(x,3.43,-4.18),Vector3(.32,6.85,.88))
			_box("recess",Vector3(x+side*1.03,3.48,-4.47),Vector3(1.18,5.88,.085))
		for fin in range(22):
			_box("quartz",Vector3(side*49.45,3.43,-5.7-fin*2.12),Vector3(.74,6.85,.32))
	# A lower rear volume and roof vents break up the roof in replay views.
	_box("quartz",Vector3(0,3.4,-61.75),Vector3(49,6.8,12.0))
	_box("roof",Vector3(0,6.83,-61.75),Vector3(49.25,.17,12.3))
	for x in [-24.0,-8.0,12.0,26.0]:
		_box("recess",Vector3(x,10.80,-35),Vector3(3.0,.62,2.50))
		_box("roof",Vector3(x,11.16,-35),Vector3(3.22,.11,2.69))
	for bay in range(-16,17):
		var x := bay*2.02
		_window(x,7.89,2.56,bay%7 == 0)
		if abs(bay) > 2:
			_window(x,2.56,2.75,bay%6 == 0)
		var fin_bottom := 5.18 if abs(bay) <= 2 else .16
		_box("quartz",Vector3(x+1.01,(9.28+fin_bottom)*.5,-.4),Vector3(.23,9.28-fin_bottom,.77))
	_box("recess",Vector3(0,2.63,-.69),Vector3(10.03,3.14,.28))
	for pane in range(6):
		var x := (pane-2.5)*1.6
		_box("glass",Vector3(x,2.60,-.507),Vector3(1.48,2.83,.12))
		_box("steel",Vector3(x,3.12,-.429),Vector3(1.55,.09,.07))
	for divider in range(7):
		_box("steel",Vector3((divider-3)*1.6,2.63,-.42),Vector3(.095,3.12,.09))
	_label("INDIANAPOLIS MOTOR SPEEDWAY",Vector3(-17.7,10.02,-.46),.013,105,Color("26394f"))
	_label("RACING CAPITAL OF THE WORLD",Vector3(17.7,10.02,-.46),.013,105,Color("26394f"))
	_label("HALL OF FAME",Vector3(0,4.52,-.65),.012,96,Color("242824"))
	_emblem()

func _window(x: float,y: float,height: float,lit: bool) -> void:
	_box("recess",Vector3(x,y,-.695),Vector3(1.43,height+.20,.23))
	_box("glass_light" if lit else "glass",Vector3(x,y,-.558),Vector3(1.24,height,.10))
	_box("steel",Vector3(x-.58,y,-.491),Vector3(.055,height,.035))

func _emblem() -> void:
	# Raised wing-and-wheel silhouette at the centre of the original fascia.
	_cylinder("black",Vector3(0,10.27,-.28),.64,.15,Basis(Vector3.RIGHT,PI*.5))
	_cylinder("emblem",Vector3(0,10.27,-.186),.44,.09,Basis(Vector3.RIGHT,PI*.5))
	for side: float in [-1,1]:
		for feather in range(5):
			var start := Vector3(side*.35,10.05-feather*.088,-.13)
			var tip := Vector3(side*(2.45-feather*.29),10.32-feather*.101,-.13)
			_beam("emblem",start,tip,.11)
	_box("green",Vector3(-.25,10.96,-.185),Vector3(.29,.50,.05),Basis(Vector3.BACK,.36))
	_box("red",Vector3(.25,10.96,-.185),Vector3(.29,.50,.05),Basis(Vector3.BACK,-.36))

func _build_forecourt() -> void:
	_box("walkway",Vector3(0,.63,2.32),Vector3(17.5,1.08,5.9))
	for side: float in [-1,1]:
		_quad("walkway",Vector3(side*8.75,1.17,0),Vector3(side*31,.20,0),
			Vector3(side*31,.20,4.55),Vector3(side*8.75,1.17,4.55))
		_rail(Vector3(side*8.75,1.17,4.55),Vector3(side*31,.20,4.55))
	_rail(Vector3(-8.75,1.17,4.55),Vector3(8.75,1.17,4.55))
	_box("walkway",Vector3(0,.09,32),Vector3(3.0,.18,63))
	_box("walkway",Vector3(0,.09,33),Vector3(58,.18,2.8))
	_box("walkway",Vector3(0,.105,8.65),Vector3(69,.21,2.5))
	var shrub := SphereMesh.new()
	shrub.radial_segments = 10
	shrub.rings = 5
	for i in range(-14,15):
		if abs(i) < 2:
			continue
		_surface("hedges").append_from(shrub,0,
			Transform3D(Basis.from_scale(Vector3(1.60,1.02,1.04)),Vector3(i*2.16,.43,6.28)))
	_cylinder("curb",Vector3(0,.34,33),5.65,.68)
	_cylinder("water",Vector3(0,.69,33),5.30,.04)
	for jet in range(16):
		var heading := jet*TAU/16.0
		var direction := Vector3(cos(heading),0,sin(heading))
		var origin := Vector3(0,.70,33)+direction*4.25
		var crest := origin-direction*.44+Vector3.UP*.66
		_beam("spray",origin,crest,.035)
		_beam("spray",crest,origin-direction*1.04,.032)
	for jet in range(5):
		var heading := jet*TAU/5.0
		var direction := Vector3(cos(heading),0,sin(heading))
		var center := Vector3(0,.7,33)
		var peak := center+direction*.30+Vector3.UP*(3.25-jet*.13)
		_beam("spray",center+direction*.09,peak,.085)
		_beam("spray",peak,center+direction*.94,.048)
	_build_flags()

func _build_flags() -> void:
	# Small racing flags and the taller U.S. flag in period façade photographs.
	var colours := ["green","white","blue","black","red","black","yellow_paint"]
	for index in range(colours.size()):
		var at := Vector3(-28+index*9.3,0,11.2)
		_beam("steel",at,at+Vector3.UP*10.0,.09)
		for panel in range(6):
			var a := panel/6.0
			var b := (panel+1)/6.0
			for row in range(4):
				var key: String = colours[index]
				if index == 3 and (panel+row)%2 == 0:
					key = "white"
				if index == 2 and panel/2+row == 3:
					key = "yellow_paint"
				_flag_panel(key,at+Vector3.UP*9.9,a,b,row/4.0,(row+1)/4.0,2.1,1.05)
	var tall := Vector3(0,0,43.0)
	_beam("steel",tall,tall+Vector3.UP*16.1,.14)
	var flag := tall+Vector3.UP*15.95
	for stripe in range(13):
		for col in range(10):
			var key := "red" if stripe%2 == 0 else "white"
			if stripe < 7 and col < 4:
				key = "blue"
			_flag_panel(key,flag,col/10.0,(col+1)/10.0,stripe/13.0,(stripe+1)/13.0,3.85,2.03)
	# Light dots read as the canton stars at the scale of the track scenery.
	for row in range(5):
		for col in range(6):
			var u := .04+col*.063
			var v := .055+row*.106
			for side: float in [-1,1]:
				_flag_panel("white",flag+Vector3.FORWARD*.012*side,u-.006,u+.006,v-.012,v+.012,3.85,2.03)

func _flag_panel(key: String,origin: Vector3,u0: float,u1: float,v0: float,v1: float,width: float,height: float) -> void:
	var a := origin+Vector3(u0*width,-u0*.13,sin(u0*8.0)*u0*.23)
	var b := origin+Vector3(u1*width,-u1*.13,sin(u1*8.0)*u1*.23)
	_quad(key,a-Vector3.UP*v0*height,b-Vector3.UP*v0*height,
		b-Vector3.UP*v1*height,a-Vector3.UP*v1*height,Vector3.BACK)

func _build_roads() -> void:
	# The tunnel exit rejoins the drop-off loop and Hulman Boulevard.
	_road([Vector2(TUNNEL_X,RAMP_START+.25),Vector2(TUNNEL_X,99),Vector2(-13,89)],TUNNEL_WIDTH)
	_road([Vector2(TUNNEL_X,106),Vector2(-53,106),Vector2(-79,98),Vector2(-92,84),
		Vector2(-96,65),Vector2(-96,-48),Vector2(-106,-87),Vector2(-126,-102),Vector2(-169,-108)],9.2)
	_road([Vector2(7,101),Vector2(46,102),Vector2(88,93),Vector2(106,76),
		Vector2(111,55),Vector2(117,31),Vector2(117,-39),Vector2(112,-72)],8.7)
	for z in range(102,118,5):
		_box("yellow_paint",Vector3(TUNNEL_X,PAVEMENT_Y+.029,z),Vector3(.105,.008,2.3))
	_box("quartz",Vector3(4,1.64,110),Vector3(2.9,3.1,3.8))
	_box("glass",Vector3(4,2.12,112),Vector3(2.1,.77,.24))
	_box("roof",Vector3(4,3.23,110),Vector3(3.45,.23,4.33))

func _build_parking() -> void:
	var outer := _rounded_rect(Rect2(-83,-10,178,108),15)
	var lawn := _rounded_rect(Rect2(-29,13,58,50),6)
	for i in range(outer.size()):
		var next := (i+1)%outer.size()
		_quad("car_park",_flat(outer[i]),_flat(outer[next]),_flat(lawn[next]),_flat(lawn[i]))
		var curb_run := lawn[i].distance_to(lawn[next])
		var center := (lawn[i]+lawn[next])*.5
		var angle := -lawn[i].angle_to_point(lawn[next])
		_box("curb",_flat(center)+Vector3.UP*.065,Vector3(curb_run,.16,.19),Basis(Vector3.UP,angle))
	var east_apron := _rounded_rect(Rect2(67,-83,59,76),7)
	for i in range(1,east_apron.size()-1):
		_triangle("car_park",_flat(east_apron[0],-.018),_flat(east_apron[i],-.018),
			_flat(east_apron[i+1],-.018),Vector3.UP)
	# Rows leave a clear lane around the fountain and along the main approach.
	_parking_row(Vector2(-70,24),Vector2(0,1),Vector2(1,0),20,1)
	_parking_row(Vector2(82,14),Vector2(0,1),Vector2(-1,0),25,2)
	_parking_row(Vector2(33,71),Vector2(1,0),Vector2(0,1),15,3)
	_parking_row(Vector2(-61,71),Vector2(1,0),Vector2(0,1),16,4)
	_parking_row(Vector2(77,-63),Vector2(0,1),Vector2(1,0),18,5)
	for x in [-65.0,66.0,96.0]:
		for z in [19.0,58.0]:
			_beam("steel",Vector3(x,0,z),Vector3(x,7.1,z),.14)
			_box("quartz",Vector3(x+.32,7.13,z),Vector3(.85,.21,.38))

func _parking_row(start: Vector2,axis: Vector2,depth: Vector2,count: int,seed: int) -> void:
	const BAY_WIDTH := 2.64
	const BAY_LENGTH := 5.15
	var angle := atan2(depth.x,depth.y)
	var orientation := Basis(Vector3.UP,angle)
	for i in range(count+1):
		var slot := start+axis*i*BAY_WIDTH
		_box("white_paint",_flat(slot+depth*BAY_LENGTH*.5,.014),Vector3(.08,.008,BAY_LENGTH),orientation)
		if i == count or (i*7+seed*3)%11 >= 3:
			continue
		var at := slot+axis*BAY_WIDTH*.5+depth*BAY_LENGTH*.52
		_parked_car(_flat(at),angle+PI if i%2 == 0 else angle,(i+seed)%5)

func _build_tunnel() -> void:
	var half_width := TUNNEL_WIDTH*.5
	var near := _flat(Vector2(TUNNEL_X,RAMP_START))
	var deep := Vector3(TUNNEL_X,PORTAL_FLOOR,PORTAL_Z+1.5)
	_quad("access_roads",near-Vector3.RIGHT*half_width,near+Vector3.RIGHT*half_width,
		deep+Vector3.RIGHT*half_width,deep-Vector3.RIGHT*half_width)
	for side: float in [-1,1]:
		var x := TUNNEL_X+side*(half_width+.18)
		_box("walkway",Vector3(x,-1.23,(RAMP_START+PORTAL_Z)*.5),Vector3(.40,3.36,PORTAL_Z-RAMP_START))
		_rail(Vector3(x,.45,RAMP_START+5),Vector3(x,.45,PORTAL_Z-1))
	_box("walkway",Vector3(TUNNEL_X,.45,PORTAL_Z),Vector3(TUNNEL_WIDTH+1.9,.90,3.0))
	_box("portal",Vector3(TUNNEL_X,-1.55,PORTAL_Z-.09),Vector3(TUNNEL_WIDTH,2.72,.13))
	_label("GATE 2",Vector3(TUNNEL_X,.48,PORTAL_Z-1.511),.009,70,Color("1c252b")).rotation_degrees.y = 180

func _road(points: PackedVector2Array,width: float) -> void:
	var edges := PackedVector2Array()
	for i in range(points.size()):
		var before := points[i]-points[maxi(i-1,0)]
		var after := points[mini(i+1,points.size()-1)]-points[i]
		var middle := (before.normalized()+after.normalized()).normalized()
		edges.append(Vector2(-middle.y,middle.x)*width*.5)
	for i in range(points.size()-1):
		_quad("access_roads",_flat(points[i]+edges[i],.02),_flat(points[i]-edges[i],.02),
			_flat(points[i+1]-edges[i+1],.02),_flat(points[i+1]+edges[i+1],.02))

func _rounded_rect(rect: Rect2,radius: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var centers := [rect.position+Vector2.ONE*radius,Vector2(rect.end.x-radius,rect.position.y+radius),
		rect.end-Vector2.ONE*radius,Vector2(rect.position.x+radius,rect.end.y-radius)]
	for corner in range(4):
		for step in range(5):
			var angle := PI+(corner+step/4.0)*PI*.5
			result.append(centers[corner]+Vector2(cos(angle),sin(angle))*radius)
	return result

func _plant_trees() -> void:
	var outside := get_parent().get_node("BackstretchTrees")
	var source: MultiMeshInstance3D = outside.get_child(0)
	var spots := [Vector2(-53,3),Vector2(53,3),Vector2(-57,-35),Vector2(58,-24),
		Vector2(-73,-24),Vector2(-64,-60),Vector2(-29,-73),Vector2(31,-75),
		Vector2(134,-65),Vector2(138,-38),Vector2(132,17),Vector2(130,53),
		Vector2(-71,112),Vector2(-50,115),Vector2(28,114),Vector2(60,114),Vector2(85,106)]
	var trees := MultiMesh.new()
	trees.mesh = source.multimesh.mesh
	trees.transform_format = MultiMesh.TRANSFORM_3D
	trees.instance_count = spots.size()
	for i in range(spots.size()):
		var size := .48+(i%5)*.064
		var orientation := Basis(Vector3.UP,i*1.5).scaled(Vector3.ONE*size)
		trees.set_instance_transform(i,Transform3D(orientation,_flat(spots[i],-PAVEMENT_Y)))
	var planting := MultiMeshInstance3D.new()
	planting.name = "MuseumTrees"
	planting.multimesh = trees
	add_child(planting)

func _flat(point: Vector2,offset := 0.0) -> Vector3:
	return Vector3(point.x,PAVEMENT_Y+offset,point.y)

func _quad(key: String,a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal := Vector3.UP) -> void:
	_triangle(key,a,b,c,normal)
	_triangle(key,a,c,d,normal)

func _triangle(key: String,a: Vector3,b: Vector3,c: Vector3,normal: Vector3) -> void:
	# Keep these vertices separate from the indexed primitive-mesh batches.
	var ribbon_key := key+"_ribbon"
	_materials[ribbon_key] = _materials[key]
	var surface := _surface(ribbon_key)
	var winding := [a,b,c] if (b-a).cross(c-a).dot(normal) <= 0 else [a,c,b]
	for point in winding:
		surface.set_normal(normal)
		surface.add_vertex(point)

func _label(words: String,at: Vector3,pixel: float,font_px: int,tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.position = at
	label.pixel_size = pixel
	label.font_size = font_px
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	add_child(label)
	return label
