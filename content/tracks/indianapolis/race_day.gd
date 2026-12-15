extends "res://content/tracks/indianapolis/parking_mesh_builder.gd"
## Oval weekends only. Coordinates are in the imported track frame.
const GRADE := -.19
const PAINT := ["e9e5d7","afb2ad","2b444e","2a3036","9f3b35","ceb899","385c4d","3a5481","7a3733","878783"]
const FILL := {"race":.89,"qualifying":.54,"practice":.19}
var flags := PackedVector3Array()
var parked := 0
var rng := RandomNumberGenerator.new()

func build(bank: Dictionary,mode: String) -> void:
	rng.seed = 20010527
	for pair in [["steel","99a3a6"],["frame","414d52"],["white","f1ede0"],["red","c3372e"],
			["blue","235086"],["glass","253e4a"],["tyres","24272a"],["roof","898e8f"],
			["skin","c88d68"],["gold","ebb639"],["green","27695b"],["paint","ffffff"],
			["lane","87805a"]]:
		_material(pair[0],pair[1])
	var fill: float = FILL[mode]
	var bank_fans := preload("res://content/tracks/indianapolis/spectator_groups.gd").new()
	bank_fans.name = "ViewingHill"
	add_child(bank_fans)
	bank_fans.build_crowd(bank,fill)
	_parking(fill)
	_perimeter_lots(fill)
	_facilities(fill)
	_pit_lane(mode)
	_garage_front()
	if mode == "race": _blimp()
	_finish()
	get_node("../Grandstands").add_event_flags(self,flags)
	get_node("../Grandstands").add_event_flags(get_node("../ScoringPylon"),PackedVector3Array([Vector3(0,32.62,0)]))

func _parking(fill: float) -> void:
	# Two ranks per lane, with a clear cross aisle and a tapered outside
	# boundary following the rear toe of Turn 3's spectator mound.
	var poses := [[],[],[]]
	var paints := [[],[],[]]
	for row in range(18):
		var z := -233.0+floori(row/2.0)*25.0+(row%2)*6.7
		for slot in range(72):
			var x := -662.0+slot*4.06
			if absf(x+506)<10 or absf(x+599)<7: continue
			if x < -502 and z < -98 and Vector2(x+502,z+98).length() > 166: continue
			if rng.randf() > fill: continue
			var kind := rng.randi_range(0,2)
			var pos := Vector3(x+rng.randf_range(-.34,.34),GRADE,z+rng.randf_range(-.37,.37))
			var heading := PI*(row%2)+rng.randf_range(-.125,.125)
			poses[kind].append(Transform3D(Basis(Vector3.UP,heading),pos))
			paints[kind].append(Color(PAINT[rng.randi_range(0,PAINT.size()-1)]).srgb_to_linear())
			parked += 1
	# Build each silhouette once. The painted panels receive per-car colour.
	for kind in range(3):
		_vehicle(kind)
		_vehicle_batches(["Sedan","Pickup","SUV"][kind],poses[kind],paints[kind])

func _perimeter_lots(fill: float) -> void:
	# Two small distant lots. Simpler silhouettes keep their cost down.
	for side: int in [-1,1]:
		var positions: Array[Transform3D] = []
		for row in range(4):
			for i in range(49):
				if rng.randf() > fill or i%16 == 0: continue
				var x := side*(826+row*9)
				positions.append(Transform3D(Basis(Vector3.UP,PI*.5),Vector3(x,GRADE,-109+i*4.52)))
		_box("paint",Vector3(0,.64,0),Vector3(1.86,.86,4.59))
		_box("glass",Vector3(0,1.22,0),Vector3(1.68,.56,2.4))
		_box("paint",Vector3(0,1.53,0),Vector3(1.72,.1,2.42))
		var colours := []
		for i in range(positions.size()):
			colours.append(Color(PAINT[rng.randi_range(0,PAINT.size()-1)]).srgb_to_linear())
		_vehicle_batches("Perimeter%d"%side,positions,colours)

func _vehicle_batches(prefix: String,poses: Array,paints: Array) -> void:
	for key in _groups:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = key == "paint"
		multi.mesh = _groups[key].commit()
		multi.instance_count = poses.size()
		for i in range(multi.instance_count):
			multi.set_instance_transform(i,poses[i])
			if multi.use_colors: multi.set_instance_color(i,paints[i])
		var batch := MultiMeshInstance3D.new()
		batch.name = prefix+str(key)
		batch.multimesh = multi
		batch.material_override = _materials[key]
		if multi.use_colors: batch.material_override.vertex_color_use_as_albedo = true
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
	_groups.clear()

func _vehicle(kind: int) -> void:
	var lift := .0 if kind == 0 else .19
	var roof_y := 1.45 if kind == 0 else 1.84
	var cab := [1.73,1.52,3.22]
	var offset := [.0,.55,-.48]
	_box("tyres",Vector3(0,.014,0),Vector3(1.83,.012,4.53))
	_box("paint",Vector3(0,.66+lift*.5,0),Vector3(1.86,.64+lift,4.76))
	_box("glass",Vector3(0,(roof_y+1+lift)*.5,offset[kind]),Vector3(1.66,roof_y-.94-lift,cab[kind]))
	_box("paint",Vector3(0,roof_y,offset[kind]),Vector3(1.7,.12,cab[kind]))
	_box("glass",Vector3(0,roof_y-.24,offset[kind]+cab[kind]*.5+.22),Vector3(1.63,.1,.79),Basis(Vector3.RIGHT,-.87))
	if kind == 0:
		_box("glass",Vector3(0,1.21,-1.1),Vector3(1.62,.1,.71),Basis(Vector3.RIGHT,.8))
	if kind == 1: _box("tyres",Vector3(0,1.17,-1.3),Vector3(1.58,.05,1.85))
	for side: float in [-1,1]:
		_box("paint",Vector3(.834*side,roof_y-.26,offset[kind]),Vector3(.045,.5,.1))
		_box("roof",Vector3(0,.47+lift,side*2.39),Vector3(1.87,.17,.1))
		_box("white",Vector3(side*.62,.84+lift,2.4),Vector3(.44,.16,.07))
		_box("red",Vector3(side*.67,.81+lift,-2.4),Vector3(.34,.2,.08))
		for axle in [-1.52,1.52]:
			_cylinder("tyres",Vector3(side*.86,.34+lift*.29,axle),.34+lift*.29,.24,Basis(Vector3.FORWARD,PI*.5))

func _facilities(fill: float) -> void:
	# Worn paired paths, ending on the turf before the USGP course.
	for x in [-506,-599]:
		for side in [-.88,.88]:
			_box("lane",Vector3(x+side,GRADE+.005,-99),Vector3(.53,.012,228))
	for point in [Vector2(-431,-245),Vector2(-553,-245),Vector2(-639,-172),Vector2(-674,-78)]:
		var at := Vector3(point.x,GRADE,point.y)
		_box("white",at+Vector3(0,1.65,0),Vector3(6,2.55,2.5))
		_box("red",at+Vector3(0,2.94,0),Vector3(6.34,.24,2.74))
		for side: float in [-1,1]:
			_box("glass",at+Vector3(0,1.79,1.26*side),Vector3(4.5,1.18,.06))
			_box("red",at+Vector3(0,1.17,1.49*side),Vector3(4.8,.12,.55))
			for axle in [-1,1]:
				_cylinder("tyres",at+Vector3(axle*.6,.36,side*1.14),.36,.27,Basis(Vector3.FORWARD,PI*.5))
		_pole(at+Vector3(-3.4,0,1.5))
		for j in range(4):
			var unit := at+Vector3(4.75+j*1.42,0,0)
			_box("green",unit+Vector3.UP*1.14,Vector3(1.2,2.28,1.22))
			_box("white",unit+Vector3.UP*2.3,Vector3(1.25,.16,1.29))
			_box("frame",unit+Vector3(.35,1.15,.62),Vector3(.11,.24,.055))
	for row in range(8):
		var z := -217.0+25*row
		for i in range(12):
			var x := -649.0+23*i
			if absf(x+506)<12 or absf(x+599)<9: continue
			if x < -502 and z < -98 and Vector2(x+502,z+98).length() > 164: continue
			if rng.randf() > fill*.65: continue
			_tent(Vector3(x,GRADE,z),["red","blue","white","gold","green"][(row+i)%5])
			if i%3 == 0: _pole(Vector3(x+2,GRADE,z))

func _pole(base: Vector3) -> void:
	_beam("steel",base,base+Vector3.UP*6,.065)
	flags.append(base+Vector3.UP*5.95)

func _tent(at: Vector3,key: String) -> void:
	for side: float in [-1,1]:
		for end in [-1,1]:
			var foot := at+Vector3(side*1.65,0,end*1.65)
			_beam("steel",foot,foot+Vector3.UP*2.22,.05)
		_box(key,at+Vector3(.9*side,2.52,0),Vector3(1.94,.09,3.62),Basis(Vector3.BACK,-.36*side))
		_box(key,at+Vector3(0,2.13,side*1.78),Vector3(3.64,.25,.07))
	_box("white",at+Vector3.UP*.82,Vector3(2.4,.11,.84))
	for x in [-.9,.9]: _box("steel",at+Vector3(x,.41,0),Vector3(.09,.82,.65))
	_box("blue",at+Vector3(.4,.21,.9),Vector3(.72,.42,.45))
	_box("white",at+Vector3(.4,.44,.9),Vector3(.73,.06,.47))
	_person(at+Vector3(-.44,0,-.96),key)
	_person(at+Vector3(1.03,0,-.81),"white")

func _pit_lane(mode: String) -> void:
	var pits := get_node("../PitStations")
	for i in range(pits.stations.size()):
		var station: Node3D = pits.stations[i]
		_placement = station.transform
		var colour := "Team"
		_person(Vector3(-2,0,-.24),colour)
		if mode != "practice" or i%2 == 0:
			_person(Vector3(.04,0,.03),colour)
		# Pit board set behind the wall, readable from the approach and front straight.
		_box("steel",Vector3(-3.1,1.43,1.4),Vector3(.075,2.86,.075))
		_box("frame",Vector3(-3.1,2.82,1.4),Vector3(1.02,.86,.09),Basis(Vector3.UP,-.66))
		var label := Label3D.new()
		label.name = "PitNumber%d"%i
		label.font_size = 64
		label.pixel_size = .009
		label.outline_size = 0
		label.modulate = Color("fff7cb")
		label.visibility_range_end = 190
		label.transform = _placement*Transform3D(Basis(Vector3.UP,-.66),Vector3(-3.16,2.82,1.48))
		add_child(label)
		# Mobile cart and coiled hose on the garage side of the tent.
		_box(colour,Vector3(-4.52,.62,-.43),Vector3(1.46,.82,.8))
		_box("steel",Vector3(-4.52,1.05,-.43),Vector3(1.52,.06,.86))
		for side: float in [-1,1]:
			for axle in [-.54,.54]:
				_cylinder("tyres",Vector3(-4.52+axle,.14,-.43+side*.35),.14,.11,Basis(Vector3.RIGHT,PI*.5))
		for j in range(14):
			var a := j*TAU/14
			var b := (j+1)*TAU/14
			_beam("tyres",Vector3(-4.52+.47*cos(a),1.11,-.43+.31*sin(a)),Vector3(-4.52+.47*cos(b),1.11,-.43+.31*sin(b)),.063)
		# The canopy material is updated in place when the roster is assigned.
		var kit := MeshInstance3D.new()
		kit.name = "TeamKit%d"%i
		kit.mesh = _groups[colour].commit()
		kit.material_override = station.red
		_groups.erase(colour)
		add_child(kit)
		if i%6 == 2:
			_person(Vector3(5.5,0,1.35),"gold")
			_box("tyres",Vector3(5.5,1.56,1.56),Vector3(.35,.21,.23))
			_cylinder("white",Vector3(5.5,1.55,1.92),.11,.58,Basis(Vector3.RIGHT,PI*.5))
			_cylinder("glass",Vector3(5.5,1.55,2.23),.12,.06,Basis(Vector3.RIGHT,PI*.5))
		if i%11 == 3:
			_person(Vector3(-5.65,0,1.8),"blue")
			for foot in [Vector3(-6.07,0,2.15),Vector3(-5.24,0,2.15),Vector3(-5.65,0,2.89)]:
				_beam("steel",foot,Vector3(-5.65,1.46,2.42),.052)
			_box("frame",Vector3(-5.65,1.62,2.42),Vector3(.52,.38,.8))
			_box("tyres",Vector3(-5.65,1.62,2.88),Vector3(.58,.42,.18))
			_cylinder("glass",Vector3(-5.65,1.62,3),.15,.09,Basis(Vector3.RIGHT,PI*.5))
	_placement = Transform3D.IDENTITY
	for x in [-197,-133,-69,-5,59,123]:
		_pole(Vector3(x,GRADE,279.7))

func _garage_front() -> void:
	var garage := get_node("../GasolineAlley") as Node3D
	for z in [85.5,158.5,253.5]:
		_placement = garage.transform*Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(10,14.18,z))
		_box("blue",Vector3.ZERO,Vector3(16,.93,.09))
		_box("gold",Vector3(0,-.45,.055),Vector3(16,.06,.025))
		for side in [-1,1]:
			for tile in range(12):
				var x: float = side*(6.47+floori(tile/2.0)*.26)
				var y := (tile%2)*.46-.31+(tile/2%2)*.23
				_box("white",Vector3(x,y,.055),Vector3(.26,.23,.04))
		var banner := Label3D.new()
		banner.text = "INDIANAPOLIS  500     •     MAY  2001"
		banner.pixel_size = .0087
		banner.font_size = 70
		banner.modulate = Color("fff7dd")
		banner.outline_size = 0
		banner.transform = _placement.translated_local(Vector3(0,0,.08))
		add_child(banner)
	for i in range(6):
		var pos := garage.transform*Vector3(169+i*4.6,.15,155)
		_parked_car(pos,0,4)
		_box("gold",pos+Vector3.UP*1.6,Vector3(.79,.15,.35))
		_box("blue",pos+Vector3.UP*.72,Vector3(1.81,.15,4.26))
	_placement = Transform3D.IDENTITY

func assign_numbers(entries: Array) -> void:
	var cars := {}
	for entry in entries:
		var info: Dictionary = entry.car.get_meta("roster_entry",{})
		cars[entry.car.player_state.assigned_pit_box_id] = str(info.get("number","P"))
	var stations: Array = get_node("../PitStations").stations
	for i in range(stations.size()):
		var label := get_node("PitNumber%d"%i) as Label3D
		label.text = cars.get(stations[i].get_meta("pit_box_id"),"")

func _blimp() -> void:
	# Distant broadcast airship beyond the south end, with fins and a gondola.
	var origin := Vector3(917,228,-251)
	_placement = Transform3D(Basis(Vector3.UP,-1.09),origin)
	var balloon := SphereMesh.new()
	balloon.radius = 1
	balloon.height = 2
	balloon.radial_segments = 32
	balloon.rings = 16
	_surface("white").append_from(balloon,0,_placement.scaled_local(Vector3(31,8.4,8.4)))
	_box("blue",Vector3(0,-8.5,0),Vector3(8,2.5,3.8))
	_box("glass",Vector3(-1,-8.68,0),Vector3(6,1,3.95))
	for side: float in [-1,1]:
		_box("blue",Vector3(24,side*6,0),Vector3(10,9,.54),Basis(Vector3.BACK,-side*.37))
		_box("blue",Vector3(24,0,side*6),Vector3(10,.54,9),Basis(Vector3.UP,side*.37))
		_box("gold",Vector3(25,side*10,0),Vector3(10.3,1,.62))
		var sign := Label3D.new()
		sign.text = "INDY  500"
		sign.font_size = 80
		sign.pixel_size = .069
		sign.modulate = Color("122d54")
		sign.outline_size = 0
		sign.double_sided = false
		sign.transform = _placement*Transform3D(Basis(Vector3.UP,PI if side < 0 else 0),Vector3(0,0,8.45*side))
		add_child(sign)
	_placement = Transform3D.IDENTITY
