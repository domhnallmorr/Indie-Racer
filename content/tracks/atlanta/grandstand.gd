@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## April 2013 Street View-inspired silver bleachers and elevated glass suites.
## Bays follow the imported frontstretch bends; dimensions are approximate.
const MAIN_BAY_COUNT := 43
const ROW_COUNT := 46
const BENCH_WIDTH := 12.6
const SEATS_PER_ROW := 20
const CROWD_FILL := .60
const CROWD_BAYS_PER_BATCH := 5
const SPECTATOR_SHADER = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
const SHIRT_COLORS := ["7890a2", "c5bc9f", "a7a8a2", "476c86",
	"987c62", "8c554b", "576b55", "d3c6af"]
var floodlight_mounts: Array[Transform3D] = []
var _window_random := RandomNumberGenerator.new()
var _crowd_material: ShaderMaterial

func build(data: Dictionary) -> void:
	for entry in [["deck","999e9c"],["seats","c5c9c6"],["steel","a8adab"],
		["supports","626b69"],["red","a23836"],["cream","cbbc9c"],
		["glass","334b4f"],["roof","a9aaa2"],["lamps","e0ddcc"]]:
		_material(entry[0],entry[1])
	_materials.glass.roughness = .3
	for key in ["suite_warm", "suite_amber"]:
		var glass: StandardMaterial3D = _materials.glass.duplicate()
		glass.emission_enabled = true
		glass.emission = Color("ffe0aa") if key == "suite_warm" else Color("ffc186")
		glass.emission_energy_multiplier = 0.0
		_materials[key] = glass
	_window_random.seed = 22571
	var wall: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall":
			for row in strip.rows:
				if float(row[1][2]) > 50: wall.append(row)
	wall.sort_custom(func(a: Array,b: Array) -> bool: return float(a[1][0]) < float(b[1][0]))
	var bay_frames: Array[Transform3D] = []
	# Finish is at x ~= 0, with racing direction toward positive x. Ending
	# at x ~= 252 on the outer wall puts the last bay about 250 m past it.
	for bay in range(MAIN_BAY_COUNT):
		var x := -343.0+bay*14.0
		_placement = _wall_frame(wall,x)
		_placement.basis.x *= 1.0/maxf(_placement.basis.z.z,.6)
		bay_frames.append(_placement)
		_bay(bay)
	# The Turn 4 landmark sits beyond the long frontstretch suite roof. Lower
	# bleachers follow the bend, while its facade stays straight and level.
	var suites = load("res://content/tracks/atlanta/turn_four_suites.gd").new()
	suites.name = "TurnFourSuites"
	add_child(suites)
	var frames: Array[Transform3D] = []
	for bay in range(-8,0):
		frames.append(_wall_frame(wall,-343.0+bay*14.0))
	suites.build(frames,_wall_frame(wall,-414.0))
	var grass_bank = preload("res://content/tracks/atlanta/frontstretch_grass_bank.gd").new()
	grass_bank.name = "FrontstretchGrassBank"
	add_child(grass_bank)
	grass_bank.build(data,-343.0+(MAIN_BAY_COUNT-1)*14.0+7.0)
	_finish()
	if not Engine.is_editor_hint() and get_tree().root.get_meta("roster_selection", {}).get("session_mode") == "race":
		_build_crowd(bay_frames)

func set_night_lighting(suite_intensity: float, night: float) -> void:
	_materials.suite_warm.emission_energy_multiplier = suite_intensity * .62
	_materials.suite_amber.emission_energy_multiplier = suite_intensity * .36
	if _crowd_material != null:
		_crowd_material.set_shader_parameter("light_level", lerpf(1.0, .28, night))

func _wall_frame(wall: Array,x: float) -> Transform3D:
	var index := 0
	while index < wall.size()-2 and float(wall[index+1][1][0]) < x:
		index += 1
	var next := index+1
	var blend := clampf(inverse_lerp(float(wall[index][1][0]),float(wall[next][1][0]),x),0,1)
	var outside := _v(wall[index][0]).lerp(_v(wall[next][0]),blend)
	var outward := outside-_v(wall[index][1]).lerp(_v(wall[next][1]),blend)
	outward.y = 0
	outward = outward.normalized()
	return Transform3D(Basis(Vector3.UP.cross(outward),Vector3.UP,outward),outside+outward*7)

func _bay(number: int) -> void:
	for row in range(ROW_COUNT):
		var origin := _row_origin(row)
		var y := origin.y
		var z := origin.z
		_box("deck",Vector3(0,y,z),Vector3(14.4+z*.025,.13,.85))
		var key := "red" if number < 7 and row > 30 else "seats"
		_box(key,Vector3(0,y+.34,z+.15),Vector3(BENCH_WIDTH,.12,.42))
		_box("seats",Vector3(0,y+.59,z+.39),Vector3(BENCH_WIDTH,.23,.08))
		_box("deck",Vector3(-6.55,y-.21,z-.22),Vector3(.9,.12,.42))
	_box("red",Vector3(0,1.15,-.4),Vector3(14,2.2,.16))
	_box("deck",Vector3(0,12.8,20.5),Vector3(14.1,.22,3.2))
	_box("deck",Vector3(0,23.3,43),Vector3(14.1,.22,3.7))
	_rail(Vector3(-6.7,2.4,0),Vector3(-6.7,12.6,18.7))
	_rail(Vector3(-6.7,13.0,22.5),Vector3(-6.7,23.2,41.3))
	_rail(Vector3(-7,2.4,-.5),Vector3(7,2.4,-.5))
	for x in [-6.8,6.8]:
		_beam("supports",Vector3(x,0,0),Vector3(x,23.2,42),.22)
		for z in [0.0,20.0,43.0]:
			_beam("supports",Vector3(x,-2,z),Vector3(x,2.5+z*.5,z),.24)
	_beam("supports",Vector3(-6.8,0,43),Vector3(6.8,23,43),.16)
	if number % 4 == 0:
		for step in range(12):
			_box("deck",Vector3(-2+step*.33,.2+step*.19,-2.0),Vector3(.34,.12,2.4))
		_rail(Vector3(-2,.2,-3.1),Vector3(1.65,2.3,-3.1))
	# The suite building projects over the rear seating on visible slender columns.
	if number >= 4 and number < MAIN_BAY_COUNT-3:
		for x in [-6.8,6.8]:
			_beam("steel",Vector3(x,20,32),Vector3(x,30,32),.30)
			_beam("supports",Vector3(x,0,46),Vector3(x,31,46),.36)
		_box("supports",Vector3(0,29.8,39),Vector3(15.5,.45,17))
		_box("supports",Vector3(0,26.2,46.8),Vector3(15.5,7.0,.2))
		_box("cream",Vector3(0,34.3,40),Vector3(15.5,8.7,14))
		for floor_index in range(2):
			var y := 32.0+floor_index*3.8
			_suite_glazing(y)
			_box("cream",Vector3(0,y-1.8,32.6),Vector3(15.6,.24,.6))
			for column in range(7):
				_box("steel",Vector3(-6+column*2,y,32.78),Vector3(.08,3.45,.18))
		_box("cream",Vector3(0,38.9,32.8),Vector3(15.6,1.5,.5))
		_box("roof",Vector3(0,39.8,40),Vector3(15.7,.25,15.5))
		if number % 2 == 0:
			var mount := _placement
			mount.origin = _placement*Vector3(0,39.925,38)
			mount.basis = mount.basis.orthonormalized()
			floodlight_mounts.append(mount)
	if number == MAIN_BAY_COUNT/2:
		var sign := Label3D.new()
		sign.name = "AtlantaRoofLettering"
		sign.text = "A T L A N T A   M O T O R   S P E E D W A Y"
		sign.font_size = 128
		sign.pixel_size = .026
		sign.outline_size = 0
		sign.modulate = Color("a72c29")
		sign.transform = _placement*Transform3D(Basis(Vector3.UP,PI),Vector3(0,38.95,32.45))
		add_child(sign)

func _row_origin(row: int) -> Vector3:
	return Vector3(0.0, 2.4 + row * .46, row * .85 + (3.0 if row >= 23 else 0.0))

func _build_crowd(bay_frames: Array[Transform3D]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20010428
	_crowd_material = ShaderMaterial.new()
	_crowd_material.shader = SPECTATOR_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2(.66, 1.32)
	quad.material = _crowd_material
	var seat_spacing := BENCH_WIDTH / SEATS_PER_ROW
	for first_bay in range(0, bay_frames.size(), CROWD_BAYS_PER_BATCH):
		var end_bay := mini(first_bay + CROWD_BAYS_PER_BATCH, bay_frames.size())
		var capacity := (end_bay - first_bay) * ROW_COUNT * SEATS_PER_ROW
		var sprites := MultiMesh.new()
		sprites.transform_format = MultiMesh.TRANSFORM_3D
		sprites.use_colors = true
		sprites.use_custom_data = true
		sprites.mesh = quad
		sprites.instance_count = roundi(capacity * CROWD_FILL)
		var seats_left := capacity
		var spectator := 0
		# Sample the bench positions without replacement for an exact fill per batch.
		for bay in range(first_bay, end_bay):
			var frame := bay_frames[bay]
			for row in range(ROW_COUNT):
				var origin := _row_origin(row)
				for seat in range(SEATS_PER_ROW):
					var occupied := rng.randi_range(1, seats_left) <= sprites.instance_count - spectator
					seats_left -= 1
					if not occupied:
						continue
					var x := (seat + .5) * seat_spacing - BENCH_WIDTH * .5
					var position := origin + Vector3(x + rng.randf_range(-.10, .10),
						.72 + rng.randf_range(-.025, .025), rng.randf_range(-.065, .065))
					var size := Vector3(rng.randf_range(.92, 1.06), rng.randf_range(.92, 1.06), 1.0)
					sprites.set_instance_transform(spectator, frame * Transform3D(Basis.from_scale(size), position))
					sprites.set_instance_color(spectator, Color(SHIRT_COLORS[rng.randi_range(0, SHIRT_COLORS.size() - 1)]))
					sprites.set_instance_custom_data(spectator, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
					spectator += 1
		var crowd := MultiMeshInstance3D.new()
		crowd.name = "RaceCrowd%d" % (first_bay / CROWD_BAYS_PER_BATCH + 1)
		crowd.multimesh = sprites
		crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crowd.set_meta("seat_capacity", capacity)
		add_child(crowd)

func _suite_glazing(y: float) -> void:
	for x in [-6.85, 6.85]:
		_box("glass", Vector3(x, y, 32.92), Vector3(1.7, 3.35, .12))
	# Each suite spans two panes, with the existing mullion across the middle.
	for x in [-4.0, 0.0, 4.0]:
		var occupancy := _window_random.randf()
		var key := "glass"
		if occupancy < .28:
			key = "suite_warm" if occupancy < .14 else "suite_amber"
		_box(key, Vector3(x, y, 32.92), Vector3(4.0, 3.35, .12))

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
