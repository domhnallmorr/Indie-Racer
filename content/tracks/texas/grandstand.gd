@tool
extends Node3D
## Photo-inspired frontstretch stand; distances follow the Texas outer wall.
const LAP := 2414.016
const START := 2050.0
const END := LAP + 350.0
const BAYS := 30
const ROWS := 48
const AISLE_WIDTH := 2.0
const CROSS_AISLE_FIRST_ROW := 22
const CROSS_AISLE_ROWS := 2
const CROSS_AISLE_HEIGHT := 5.0 + CROSS_AISLE_FIRST_ROW * .62
const VICTORY_CLUB_BAYS := 4
const REAR_TOWERS := 17
const SUITE_ROOF_HEIGHT := 49.0
const SEATS_PER_ROW := 34
const CROWD_FIRST := START + (END - START) * .15
const CROWD_LAST := END - (END - START) * .15
const CROWD_FILL := .60
const CROWD_BAYS_PER_BATCH := 4
const SPECTATOR_SHADER = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
const SHIRT_COLORS := ["5393b1", "c4c0ae", "873e45", "b79569", "6e794e", "586982", "b77a4e", "aaa9a1"]
var _road: Array = []
var _builders: Dictionary = {}
var _frames: Dictionary = {}

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/texas/geometry.json"))
	for strip in data.strips:
		if strip.name == "RacingSurface":
			_road = strip.rows
	if _road.is_empty():
		return
	var concrete := _material("#b5b6af")
	var trim := _material("#e0e3df")
	var steel := _material("#6d787c")
	var dark := _material("#3e484e")
	var glass := _suite_glass("#36566a")
	var light_glass := _suite_glass("#52758c")
	var bench := _material("#969fa0")
	var blue := _material("#278cae")
	for pair in [["Concrete",concrete],["WhiteFascias",trim],["Steel",steel],
			["RearStructure",dark],["SuiteWindows",glass],["LightWindows",light_glass],
			["BenchSeats",bench],["RoofAccents",blue],["Railings",_material("#909da2")],
			["ClubTrim",_material("#8d3935")],
			["Berm",_material("#66774a")]]:
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(pair[1])
		_builders[pair[0]] = builder
	var bay_length := (END-START)/BAYS
	var club_sign_station := START + bay_length*2.0
	for bay in range(BAYS):
		var a := START+bay*bay_length
		var b := a+bay_length
		var left := a + AISLE_WIDTH * .5
		var right := b - AISLE_WIDTH * .5
		_build_front_wall(a, b, bay)
		# Real stepped seating, separated by broad concrete stair aisles.
		for row in range(ROWS):
			if _is_cross_aisle(row):
				continue
			var d := 8.0+row*1.0
			var h := 5.0+row*.62
			_ribbon("Concrete",a,b,d,h,d+1,h)
			_ribbon("Concrete",a,b,d,h-.62,d,h)
			_ribbon("BenchSeats",left,right,d+.58,h,d+.58,h+.30)
			_ribbon("BenchSeats",left,right,d+.58,h+.30,d+.94,h+.30)
			if bay > 0:
				_aisle_steps(a, d, h)
		# Cross aisle divides the seating bowl into upper and lower sections.
		_ribbon("Concrete",a,b,30,CROSS_AISLE_HEIGHT,32,CROSS_AISLE_HEIGHT)
		_ribbon("Concrete",a,b,30,CROSS_AISLE_HEIGHT-.62,30,CROSS_AISLE_HEIGHT)
		_ribbon("Concrete",a,b,32,CROSS_AISLE_HEIGHT,32,5.0+23.0*.62)
		_ribbon("Concrete",a,b,56,34.8,61,34.8)
		_build_aisle_rails(a, b, bay)
		_build_suite_bay(a, b, bay)
		_build_rear_bay(a, b, bay)
		if bay % 5 == 2:
			_box("WhiteFascias",a+6,b-6,64,72,49,51)
			_box("RoofAccents",a+7,b-7,64.5,71.5,51,52)
	_build_rear_towers()
	_box("ClubTrim", club_sign_station-15.0, club_sign_station+15.0, 52.7, 54.8, 40.98, 43.20)
	# Finish the bowl ends while leaving the columned rear concourse open.
	for s in [START,END]:
		for row in range(ROWS):
			var d := 8.0+row
			var h := CROSS_AISLE_HEIGHT if _is_cross_aisle(row) else 5.0+row*.62
			_quad("Concrete",_point(s,d,0),_point(s,d+1,0),_point(s,d+1,h),_point(s,d,h))
		_triangle("Concrete",_point(s,56,0),_point(s,68,0),_point(s,56,34.65))
	for key in _builders:
		var builder: SurfaceTool = _builders[key]
		builder.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = builder.commit()
		if key in ["BenchSeats", "Railings"]:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
	_builders.clear()
	if not Engine.is_editor_hint() and str(get_tree().root.get_meta("roster_selection", {}).get("session_mode", "practice")) == "race":
		_build_crowd(bay_length)
	_add_sign("SpeedwaySign", "TEXAS MOTOR SPEEDWAY", LAP, 55.9, 48.5, .033, "#182f41")
	_add_sign("VictoryLaneClubSign", "VICTORY LANE CLUB", club_sign_station, 52.35, 42.07, .024, "#f3eddf")

func _build_front_wall(a: float, b: float, bay: int) -> void:
	const WALL_TOP := 4.38
	if bay % 5 != 1:
		_ribbon("Concrete", a, b, 8, 0, 8, WALL_TOP)
		return
	var left := a + 3.6
	var right := left + 4.5
	_ribbon("Concrete", a, left, 8, 0, 8, WALL_TOP)
	_ribbon("Concrete", right, b, 8, 0, 8, WALL_TOP)
	_ribbon("Concrete", left, right, 8, 3.35, 8, WALL_TOP)
	_box("RearStructure", left, right, 11.8, 12.05, 0, 3.35)
	for s in [left, right]:
		_quad("Concrete", _point(s,8,0), _point(s,12,0), _point(s,12,3.35), _point(s,8,3.35))
		_box("WhiteFascias", s-.13, s+.13, 7.79, 8.12, 0, 3.52)
	_box("WhiteFascias", left-.13, right+.13, 7.79, 8.12, 3.35, 3.52)
	for step in range(4):
		var depth := 8.9 + .46 * step
		var tread := .18 * (step+1)
		_ribbon("Steel", left, right, depth, tread-.18, depth, tread)
		_ribbon("Steel", left, right, depth, tread, depth+.46, tread)

func _aisle_steps(station: float, depth: float, height: float) -> void:
	var left := station - .88
	var right := station + .88
	for step in range(1, 3):
		var offset := depth + step / 3.0
		var tread := height + step * (.62 / 3)
		_ribbon("Concrete", left, right, offset, tread-.62/3, offset, tread)
		_ribbon("Concrete", left, right, offset, tread, offset+1.0/3, tread)

func _build_aisle_rails(a: float, b: float, bay: int) -> void:
	# Stop the guardrails at each stair opening so the cross-aisle stays connected.
	var height := CROSS_AISLE_HEIGHT
	var rail_depth := 30.24
	_box("Railings", a+1.3, b-1.3, rail_depth-.04, rail_depth+.04, height+.97, height+1.05)
	for post in range(6):
		var s := lerpf(a+1.3, b-1.3, float(post)/5)
		_box("Railings", s-.04, s+.04, rail_depth-.04, rail_depth+.04, height, height+1.02)
	if bay == 0:
		return
	for step in range(1, 6):
		var d := 30.56 + step * .24
		var tread := height + step * (.62 / 3)
		_ribbon("Concrete", a-.88, a+.88, d, tread-.62/3, d, tread)
		_ribbon("Concrete", a-.88, a+.88, d, tread, d+.24, tread)
	for flight: Vector2 in [Vector2(9.0, 29.0), Vector2(32.0, 54.0)]:
		var y0 := 5.0 + (flight.x-8.0)*.62
		var y1 := 5.0 + (flight.y-8.0)*.62
		_ribbon("Railings", a-.045, a+.045, flight.x, y0+.98, flight.y, y1+.98)
		_ribbon("Railings", a-.045, a+.045, flight.x+.06, y0+.91, flight.y+.06, y1+.91)
		_quad("Railings", _point(a,flight.x,y0+.98), _point(a,flight.y,y1+.98),
			_point(a,flight.y+.06,y1+.91), _point(a,flight.x+.06,y0+.91))
		for post in range(6):
			var t := float(post)/5
			var d := lerpf(flight.x, flight.y, t)
			var y := 5.0 + floorf(d-8.0)*.62
			_box("Railings", a-.04, a+.04, d-.04, d+.04, y, lerpf(y0,y1,t)+.95)

func _build_suite_bay(a: float, b: float, bay: int) -> void:
	var is_club := bay < VICTORY_CLUB_BAYS
	var front := 54.0 if is_club else 56.4
	var trim := "ClubTrim" if is_club else "WhiteFascias"
	_box("RearStructure", a, b, front+1.3, 76, 35.6, 48.1)
	_box("RearStructure", a, b, front-.28, 62, 34.85, 35.6)
	for floor_heights in [Vector2(36.8,41.4), Vector2(42.7,47.55)]:
		var low: float = floor_heights.x
		var high: float = floor_heights.y
		_box("WhiteFascias", a,b,front-.45,front+1.38,low-1.08,low)
		if is_club:
			_box(trim, a,b,front-.51,front-.45,low-.46,low-.14)
		for pane in range(8):
			var s0 := lerpf(a, b, float(pane)/8)
			var s1 := lerpf(a, b, float(pane+1)/8)
			var tint := "LightWindows" if (pane + bay*3 + int(low)) % 7 < 2 else "SuiteWindows"
			_ribbon(tint, s0,s1,front+.98,low,front+.98,high)
			_box("WhiteFascias", s0,s0+(.19 if pane%2==0 else .085),front+.82,front+1.05,low,high)
		_ribbon("LightWindows", a,b,76.03,low,76.03,high)
		_box("WhiteFascias", a,b,75.8,76.55,low-.76,low)
		for pane in range(5):
			var s := lerpf(a,b,float(pane)/5)
			_box("Steel", s,s+.19,75.94,76.14,low,high)
	_box("WhiteFascias", a,b,front-.37,77,48.02,SUITE_ROOF_HEIGHT)
	_box(trim, a,b,front-.42,front-.35,47.8,48.92)

func _build_rear_bay(a: float, b: float, bay: int) -> void:
	# Open column lines carry the elevated concourse behind the berm-backed bowl.
	_ribbon("Berm", a,b,56,34.65,68,0)
	_box("Concrete", a,b,63,82,33.65,35.65)
	_box("WhiteFascias", a,b,81.7,82.2,34.85,36.42)
	for depth in [62.5, 72.0, 79.0]:
		_box("Concrete", a+1.0,a+2.25,depth-.65,depth+.65,0,35)
		_box("Concrete", a+1.0,a+2.25,depth-1.43,depth+1.43,31.9,35)
	if bay % 3 != 0:
		_box("RearStructure", a+4.0,b-4.0,68.25,71.8,0,4.35)
		_box("Concrete", a+3.6,b-3.6,68.05,72.0,4.05,4.65)
		for t in [.34,.65]:
			var s := lerpf(a,b,t)
			_box("WhiteFascias", s-1.65,s+1.65,71.76,71.97,1.3,3.35)
			_box("Steel", s-1.43,s+1.43,71.97,72.02,1.57,3.11)
func _build_rear_towers() -> void:
	for index in range(REAR_TOWERS):
		var s := lerpf(START,END,(index+.5)/REAR_TOWERS)
		_box("Concrete", s-4.9,s+4.9,79.8,90.0,0,36.55)
		_box("RearStructure", s-2.95,s+2.95,89.94,90.07,0,35.45)
		for level in range(7):
			var height := 4.0+level*4.5
			var tint := "LightWindows" if level%3==1 else "SuiteWindows"
			_ribbon(tint, s-2.72,s+2.72,90.11,height,90.11,height+3.2)
			_box("Steel", s-2.95,s+2.95,90.03,90.24,height-.13,height+.06)
		_box("Steel", s-.09,s+.09,90.09,90.24,4.0,34.23)
		_box("Steel", s-2.25,s+2.25,90.08,90.29,0,3.42)
		_box("WhiteFascias", s-5.22,s+5.22,79.55,90.5,36.55,37.4)

func _suite_glass(colour: String) -> StandardMaterial3D:
	var material := _material(colour)
	material.metallic = .21
	material.roughness = .28
	return material

func _add_sign(node_name: String, lettering: String, station: float, depth: float,
		height: float, pixel_size: float, colour: String) -> void:
	var sign := Label3D.new()
	sign.name = node_name
	sign.text = lettering
	sign.font_size = 96
	sign.pixel_size = pixel_size
	sign.modulate = Color(colour)
	sign.outline_size = 0
	sign.position = _point(station,depth,height)
	add_child(sign)
	var outward := (_point(station,1,0)-_point(station,0,0)).normalized()
	sign.look_at(sign.global_position-outward,Vector3.UP,true)

func _is_cross_aisle(row: int) -> bool:
	return row >= CROSS_AISLE_FIRST_ROW and row < CROSS_AISLE_FIRST_ROW + CROSS_AISLE_ROWS

func _build_crowd(bay_length: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20010609
	var material := ShaderMaterial.new()
	material.shader = SPECTATOR_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2(.66, 1.24)
	quad.material = material
	var spacing := (bay_length - AISLE_WIDTH) / SEATS_PER_ROW
	for first_bay in range(0, BAYS, CROWD_BAYS_PER_BATCH):
		var stations := PackedFloat32Array()
		for bay in range(first_bay, mini(first_bay + CROWD_BAYS_PER_BATCH, BAYS)):
			var left := START + bay * bay_length + AISLE_WIDTH * .5
			for seat in range(SEATS_PER_ROW):
				var station := left + (seat + .5) * spacing
				if station >= CROWD_FIRST and station <= CROWD_LAST:
					stations.append(station)
		if not stations.is_empty():
			_add_crowd_batch(quad, stations, first_bay, rng)

func _add_crowd_batch(quad: QuadMesh, stations: PackedFloat32Array, first_bay: int,
		rng: RandomNumberGenerator) -> void:
	var capacity := stations.size() * (ROWS - CROSS_AISLE_ROWS)
	var sprites := MultiMesh.new()
	sprites.transform_format = MultiMesh.TRANSFORM_3D
	sprites.use_colors = true
	sprites.use_custom_data = true
	sprites.mesh = quad
	sprites.instance_count = roundi(capacity * CROWD_FILL)
	var seats_left := capacity
	var spectator := 0
	# Sample without replacement to keep each batch at the target occupancy.
	for row in range(ROWS):
		if _is_cross_aisle(row):
			continue
		for station in stations:
			var occupied := rng.randi_range(1, seats_left) <= sprites.instance_count - spectator
			seats_left -= 1
			if not occupied:
				continue
			var depth := 8.50 + row + rng.randf_range(-.035, .035)
			var height := 5.62 + row * .62 + rng.randf_range(-.025, .025)
			var position := _point(station, depth, height)
			var outward := (_point(station, depth + 1.0, height) - position).normalized()
			var basis := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
			basis = basis.scaled(Vector3.ONE * rng.randf_range(.92, 1.05))
			sprites.set_instance_transform(spectator, Transform3D(basis, position))
			sprites.set_instance_color(spectator, Color(SHIRT_COLORS[rng.randi_range(0, SHIRT_COLORS.size() - 1)]))
			sprites.set_instance_custom_data(spectator, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
			spectator += 1
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "RaceCrowd%d" % first_bay
	crowd.multimesh = sprites
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crowd.set_meta("seat_capacity", capacity)
	add_child(crowd)

func _material(hex: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = .9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

func _point(s: float, distance: float, height: float) -> Vector3:
	if not _frames.has(s):
		# Smooth source-section joins so the deep seating bowl cannot fold over
		# itself at the frontstretch dogleg.
		var outer := Vector3.ZERO
		var inner := Vector3.ZERO
		var total := 0.0
		for sample in range(-8,9):
			var weight := float(9-absi(sample))
			var at := fposmod(s+sample*8.0,LAP)/LAP*(_road.size()-1)
			var i := int(at)
			var f := at-i
			outer += _v(_road[i][0]).lerp(_v(_road[i+1][0]),f)*weight
			inner += _v(_road[i][-1]).lerp(_v(_road[i+1][-1]),f)*weight
			total += weight
		outer /= total
		inner /= total
		var outward := outer-inner
		outward.y = 0
		_frames[s] = [outer,outward.normalized()]
	var frame: Array = _frames[s]
	var p: Vector3 = frame[0]+frame[1]*distance
	# Seating and suites follow the outer road's elevation through the banking
	# transitions. Sink foundation feet just below the ground plane at -0.2 m
	# so there is no daylight slit underneath the front or side cladding.
	p.y = -.25 if is_zero_approx(height) else p.y+height
	return p

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func _ribbon(key: String,a: float,b: float,d0: float,h0: float,d1: float,h1: float) -> void:
	# Intermediate sections preserve the frontstretch dogleg instead of bridging it.
	var steps := maxi(1,int(ceil((b-a)/4)))
	for i in range(steps):
		var s0 := lerpf(a,b,float(i)/steps)
		var s1 := lerpf(a,b,float(i+1)/steps)
		_quad(key,_point(s0,d0,h0),_point(s0,d1,h1),_point(s1,d1,h1),_point(s1,d0,h0))

func _quad(key: String,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	_triangle(key, a, b, c)
	_triangle(key, a, c, d)

func _triangle(key: String, a: Vector3, b: Vector3, c: Vector3) -> void:
	var builder: SurfaceTool = _builders[key]
	for vertex in [a,b,c]:
		builder.add_vertex(vertex)

func _box(key: String,a: float,b: float,d0: float,d1: float,h0: float,h1: float) -> void:
	_ribbon(key,a,b,d0,h0,d0,h1)
	_ribbon(key,a,b,d1,h1,d1,h0)
	_ribbon(key,a,b,d0,h1,d1,h1)
	_ribbon(key,a,b,d1,h0,d0,h0)
	for s in [a,b]:
		_quad(key,_point(s,d0,h0),_point(s,d1,h0),_point(s,d1,h1),_point(s,d0,h1))

