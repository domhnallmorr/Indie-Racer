@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Photo-inspired frontstretch bleachers and the cream/teal Speedway Terrace.
## Local +Z is away from the track. Dimensions are scenery approximations.
const BAY_WIDTH := 14.0
const BAY_COUNT := 50
const ROW_COUNT := 50
const CROSS_AISLE_ROW := 24
const CROSS_AISLE_DEPTH := 3.2
const ROW_DEPTH := .79
const ROW_RISE := .43
const AISLE_WIDTH := 1.6
const CROWD_FILL := .60
const SEATS_PER_BAY := 20
const CROWD_BAYS_PER_BATCH := 5
const SEATING_SHADER = preload("res://content/tracks/homestead/grandstand_seating.gdshader")
const SPECTATOR_SHADER = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
const SHIRT_COLORS := ["7890a2", "c5bc9f", "a7a8a2", "476c86", "987c62", "8c554b", "576b55", "d3c6af"]

func build() -> void:
	for entry in [["deck","a8ada9"],
		["steel","939e9e"],["structure","59676a"],["stucco","d9c59a"],
		["glass","244e55"],["teal","407f80"],["roof","b7bab1"],["lamps","ece7d2"]]:
		_material(entry[0],entry[1])
	_materials.glass.roughness = .25
	_placement = Transform3D(Basis(Vector3.UP,.0129),Vector3(-15,.25,241))
	var length := BAY_COUNT * BAY_WIDTH
	_seating(length)
	var cross_aisle_front := _row_origin(CROSS_AISLE_ROW - 1).y + ROW_DEPTH * .5
	_box("deck",Vector3(0,13.2,cross_aisle_front + CROSS_AISLE_DEPTH * .5),Vector3(length,.23,CROSS_AISLE_DEPTH))
	_box("deck",Vector3(0,24.55,43.855),Vector3(length,.25,3.89))
	_box("deck",Vector3(0,3.08,-2.2),Vector3(length,.25,3.7))
	for bay in range(BAY_COUNT + 1):
		var x := -length * .5 + bay * BAY_WIDTH
		_beam("structure",Vector3(x,2.8,0),Vector3(x,24.3,42),.24)
		for z in [0.0,18.0,31.0,44.5]:
			var top: float = 3.2+z*.48
			_beam("structure",Vector3(x,-.3,z),Vector3(x,top,z),.26)
		if bay < BAY_COUNT:
			_beam("structure",Vector3(x,0,44),Vector3(x+14,24.3,44),.13)
			_beam("structure",Vector3(x+14,0,44),Vector3(x,24.3,44),.13)
		if bay > 0 and bay < BAY_COUNT:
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
	for key in ["blue_seats", "cream_seats"]:
		get_node(key).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not Engine.is_editor_hint() and str(get_tree().root.get_meta("roster_selection", {}).get("session_mode", "practice")) == "race":
		_crowd(length)


func _seating(length: float) -> void:
	for entry in [["blue_seats", "659bc3"], ["cream_seats", "e0d5ad"]]:
		var material := ShaderMaterial.new()
		material.shader = SEATING_SHADER
		material.set_shader_parameter("seat_color", Color(entry[1]).darkened(.22))
		_materials[entry[0]] = material
	# Continuous bench treads and risers avoid the high-contrast gaps of detached seat backs.
	var half_width := (BAY_WIDTH - AISLE_WIDTH) * .5
	for row in range(ROW_COUNT):
		var origin := _row_origin(row)
		var front := origin.y - ROW_DEPTH * .5
		var rear := origin.y + ROW_DEPTH * .5
		var step := origin.y - .04
		var walk_y := origin.x + .075
		var seat_y := walk_y + .32
		var next_y := walk_y + ROW_RISE
		if row == CROSS_AISLE_ROW - 1: next_y = 13.315
		if row == ROW_COUNT - 1: next_y = 24.675
		for bay in range(BAY_COUNT):
			var center := (bay + .5) * BAY_WIDTH - length * .5
			var key := "cream_seats" if bay >= 17 and bay < 33 else "blue_seats"
			_seat_face(key, center, half_width, Vector2(walk_y, front), Vector2(walk_y, step), origin)
			_seat_face(key, center, half_width, Vector2(walk_y, step), Vector2(seat_y, step), origin)
			_seat_face(key, center, half_width, Vector2(seat_y, step), Vector2(seat_y, rear), origin)
			_seat_face(key, center, half_width, Vector2(seat_y, rear), Vector2(next_y, rear), origin)
		for bay in range(BAY_COUNT + 1):
			var left := maxf(-length * .5, bay * BAY_WIDTH - length * .5 - AISLE_WIDTH * .5)
			var right := minf(length * .5, bay * BAY_WIDTH - length * .5 + AISLE_WIDTH * .5)
			var x := (left + right) * .5
			_box("deck", Vector3(x, walk_y - .14, origin.y), Vector3(right - left, .28, ROW_DEPTH))
			_box("deck", Vector3(x, walk_y - .24, front), Vector3(right - left, .17, .30))


func _row_origin(row: int) -> Vector2:
	return Vector2(3.2 + row * ROW_RISE, row * ROW_DEPTH + (CROSS_AISLE_DEPTH if row >= CROSS_AISLE_ROW else 0.0))


func _seat_face(key: String, x: float, half_width: float, front: Vector2, rear: Vector2, row_origin: Vector2) -> void:
	var surface := _surface(key)
	var slope := Vector2(ROW_RISE, ROW_DEPTH)
	var normal := _placement.basis * Vector3(0, ROW_DEPTH, -ROW_RISE).normalized()
	var a := Vector3(x - half_width, front.x, front.y)
	var b := Vector3(x + half_width, front.x, front.y)
	var c := Vector3(x - half_width, rear.x, rear.y)
	var d := Vector3(x + half_width, rear.x, rear.y)
	for p in [a, b, c, b, d, c]:
		var phase := (Vector2(p.y, p.z) - row_origin).dot(slope) / slope.length_squared()
		surface.set_normal(normal)
		surface.set_uv(Vector2(0, phase))
		surface.add_vertex(_placement * p)


func _crowd(length: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20010408
	var quad := QuadMesh.new()
	quad.size = Vector2(.66, 1.32)
	var material := ShaderMaterial.new()
	material.shader = SPECTATOR_SHADER
	quad.material = material
	var seat_spacing := (BAY_WIDTH - AISLE_WIDTH) / SEATS_PER_BAY
	# Short batches let camera frustum culling skip bays outside the view.
	for first_bay in range(0, BAY_COUNT, CROWD_BAYS_PER_BATCH):
		var seats := PackedVector3Array()
		for bay in range(first_bay, mini(first_bay + CROWD_BAYS_PER_BATCH, BAY_COUNT)):
			var left := bay * BAY_WIDTH - length * .5 + AISLE_WIDTH * .5
			for row in range(ROW_COUNT):
				var origin := _row_origin(row)
				var stagger := .08 if row % 2 == 0 else -.08
				for seat in range(SEATS_PER_BAY):
					seats.append(Vector3(left + (seat + .5) * seat_spacing + stagger, origin.x + .77, origin.y - .13))
		# Shuffle fixed seat positions so occupancy is exact and repeatable, with open aisles.
		for i in range(seats.size() - 1, 0, -1):
			var other := rng.randi_range(0, i)
			var seat := seats[i]
			seats[i] = seats[other]
			seats[other] = seat
		var sprites := MultiMesh.new()
		sprites.transform_format = MultiMesh.TRANSFORM_3D
		sprites.use_colors = true
		sprites.use_custom_data = true
		sprites.mesh = quad
		sprites.instance_count = roundi(seats.size() * CROWD_FILL)
		for i in range(sprites.instance_count):
			var position := seats[i] + Vector3(rng.randf_range(-.10, .10), rng.randf_range(-.025, .025), rng.randf_range(-.065, .065))
			var size := Vector3(rng.randf_range(.92, 1.06), rng.randf_range(.92, 1.06), 1.0)
			sprites.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(size), position))
			sprites.set_instance_color(i, Color(SHIRT_COLORS[rng.randi_range(0, SHIRT_COLORS.size() - 1)]))
			sprites.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		var crowd := MultiMeshInstance3D.new()
		crowd.name = "RaceCrowd%d" % (first_bay / CROWD_BAYS_PER_BATCH + 1)
		crowd.transform = _placement
		crowd.multimesh = sprites
		crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crowd.set_meta("seat_capacity", seats.size())
		add_child(crowd)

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
