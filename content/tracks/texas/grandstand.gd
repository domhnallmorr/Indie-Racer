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
	var glass := _material("#203b49")
	glass.metallic = .35
	glass.roughness = .25
	var bench := _material("#969fa0")
	var blue := _material("#278cae")
	for pair in [["Concrete",concrete],["WhiteFascias",trim],["Steel",steel],["RearStructure",dark],["SuiteWindows",glass],["BenchSeats",bench],["RoofAccents",blue]]:
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(pair[1])
		_builders[pair[0]] = builder
	var bay_length := (END-START)/BAYS
	for bay in range(BAYS):
		var a := START+bay*bay_length
		var b := a+bay_length
		var left := a + AISLE_WIDTH * .5
		var right := b - AISLE_WIDTH * .5
		# Close the underside up to the first riser, following its exact curve.
		_ribbon("Concrete",a,b,8,0,8,5.0-.62)
		# Real stepped seating, separated by broad concrete stair aisles.
		for row in range(ROWS):
			var d := 8.0+row*1.0
			var h := 5.0+row*.62
			_ribbon("Concrete",a,b,d,h,d+1,h)
			_ribbon("Concrete",a,b,d,h-.62,d,h)
			if not _is_cross_aisle(row):
				_ribbon("BenchSeats",left,right,d+.58,h,d+.58,h+.30)
				_ribbon("BenchSeats",left,right,d+.58,h+.30,d+.94,h+.30)
		# Cross aisle divides the seating bowl into upper and lower sections.
		_ribbon("Concrete",a,b,30,18.7,32,19.94)
		_ribbon("Concrete",a,b,56,34.8,61,34.8)
		# A continuous three-storey suite/press building crowns the full stand.
		_box("RearStructure",a,b,60,76,35,48)
		for floor_index in range(3):
			var h := 36.0+floor_index*4
			_ribbon("SuiteWindows",a,b,59.8,h,59.8,h+3.2)
			_box("WhiteFascias",a,b,59.3,60.3,h-.35,h)
			for pane in range(6):
				var s := a+(b-a)*pane/6.0
				_box("Steel",s,s+.11,59.55,60.0,h,h+3.2)
		_box("WhiteFascias",a,b,58.5,77,48,49)
		_box("WhiteFascias",a,b,58.3,59.0,47.3,49.5)
		# Concrete rear piers, front suite columns, and a closed rear facade.
		_box("Steel",a,a+.45,58.8,59.3,30,36)
		_box("Concrete",a,a+.8,73,74,0,35)
		_ribbon("RearStructure",a,b,75,0,75,35)
		if bay % 5 == 2:
			_box("WhiteFascias",a+6,b-6,64,72,49,51)
			_box("RoofAccents",a+7,b-7,64.5,71.5,51,52)
	# Close both ends to the actual stepped profile, including the rear concourse.
	for s in [START,END]:
		for row in range(ROWS):
			var d := 8.0+row
			var h := 5.0+row*.62
			_quad("Concrete",_point(s,d,0),_point(s,d+1,0),_point(s,d+1,h),_point(s,d,h))
		_quad("Concrete",_point(s,56,0),_point(s,61,0),_point(s,61,34.8),_point(s,56,34.8))
		_quad("RearStructure",_point(s,61,0),_point(s,76,0),_point(s,76,35),_point(s,61,35))
	for key in _builders:
		var builder: SurfaceTool = _builders[key]
		builder.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = builder.commit()
		if key == "BenchSeats":
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
	_builders.clear()
	if not Engine.is_editor_hint() and str(get_tree().root.get_meta("roster_selection", {}).get("session_mode", "practice")) == "race":
		_build_crowd(bay_length)
	var sign := Label3D.new()
	sign.name = "SpeedwaySign"
	sign.text = "TEXAS MOTOR SPEEDWAY"
	sign.font_size = 96
	sign.pixel_size = .035
	sign.modulate = Color("#182f41")
	sign.outline_size = 0
	sign.position = _point(LAP,58.0,48.2)
	add_child(sign)
	var outward := (_point(LAP,1,0)-_point(LAP,0,0)).normalized()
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
	var builder: SurfaceTool = _builders[key]
	for vertex in [a,b,c,a,c,d]:
		builder.add_vertex(vertex)

func _box(key: String,a: float,b: float,d0: float,d1: float,h0: float,h1: float) -> void:
	_ribbon(key,a,b,d0,h0,d0,h1)
	_ribbon(key,a,b,d1,h1,d1,h0)
	_ribbon(key,a,b,d0,h1,d1,h1)
	_ribbon(key,a,b,d1,h0,d0,h0)
	for s in [a,b]:
		_quad(key,_point(s,d0,h0),_point(s,d1,h0),_point(s,d1,h1),_point(s,d0,h1))

