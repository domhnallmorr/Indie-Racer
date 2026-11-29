@tool
extends Node3D
## Three open bleacher stands and the finish-line structures, based on the
## supplied photographs. Dimensions and construction details are approximate.
var _groups: Dictionary = {}
var _materials: Dictionary = {}
var _placement := Transform3D.IDENTITY
const CROWD_FILL := 0.66
const CROWD_SEAT_SPACING := 0.62
const CROWD_SHIRTS := ["b63e36", "355e91", "e0d9c5", "c5a344", "3d735b", "484451", "b2b5aa", "cf7a37"]

func build(data: Dictionary) -> void:
	var rows: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall": rows = strip.rows
	for entry in [["deck", "a9aaa5"], ["bench", "c5c7c2"], ["yellow", "b7a04d"],
		["steel", "515958"], ["cladding", "d2cdb8"], ["glass", "233541"], ["trim", "747c7c"],
		["flag_stand_blue", "315d85"]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(entry[1])
		mat.roughness = 0.85
		if entry[0] == "glass": mat.roughness = 0.25
		_materials[entry[0]] = mat
	var flags := ShaderMaterial.new()
	flags.shader = preload("res://content/tracks/phoenix/flags.gdshader")
	_materials["flags"] = flags
	# Finish is s=0. The first stand begins on the last part of Turn 4.
	var specs := [Vector2(-160, 132), Vector2(0, 164), Vector2(148, 108)]
	for i in range(specs.size()):
		_placement = _wall_pose(rows, specs[i].x)
		_stand(specs[i].y, i)
		if not Engine.is_editor_hint() and str(get_tree().root.get_meta("roster_selection", {}).get("session_mode", "practice")) == "race":
			_crowd(specs[i].y, i)
		if i == 1: _booth()
	# The painted start/finish stripe spans stations -0.8 to 0.0.
	_placement = _wall_pose(rows, -0.4, 1.5)
	_flag_stand()
	for key in _groups:
		var instance := MeshInstance3D.new()
		instance.name = "Grandstands_" + str(key)
		instance.mesh = _groups[key].commit()
		instance.material_override = _materials[key]
		if key == "flags": instance.extra_cull_margin = 0.6
		add_child(instance)
	_groups.clear()

func _crowd(length: float, number: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 200103 + number * 719
	var bays := maxi(4, roundi(length / 12.0))
	var bay_width := length / bays
	var seats_per_bay := floori((bay_width - 1.4) / CROWD_SEAT_SPACING)
	var seats: Array[Vector3] = []
	for row in range(24):
		for bay in range(bays):
			var center := -length / 2 + (bay + 0.5) * bay_width
			for seat in range(seats_per_bay):
				# Sit over each bench, leaving the 1.4 m stair aisles open.
				var x := center + (seat - (seats_per_bay - 1) / 2.0) * CROWD_SEAT_SPACING
				seats.append(Vector3(x, 0.9 + row * 0.54, row * 1.15 + 0.15))
	# Exact fill per stand with repeatable random empty seats, independent of AI RNG.
	for i in range(seats.size() - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var swap := seats[i]
		seats[i] = seats[other]
		seats[other] = swap
	var sprites := MultiMesh.new()
	sprites.transform_format = MultiMesh.TRANSFORM_3D
	sprites.use_colors = true
	sprites.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.66, 1.5)
	var material := ShaderMaterial.new()
	material.shader = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
	quad.material = material
	sprites.mesh = quad
	sprites.instance_count = roundi(seats.size() * CROWD_FILL)
	for i in range(sprites.instance_count):
		var seat := seats[i]
		seat += Vector3(rng.randf_range(-0.035, 0.035), 0.80, -0.08)
		var scale_y := rng.randf_range(0.93, 1.06)
		var basis := Basis.IDENTITY.scaled(Vector3(rng.randf_range(0.92, 1.06), scale_y, 1.0))
		sprites.set_instance_transform(i, _placement * Transform3D(basis, seat))
		sprites.set_instance_color(i, Color(CROWD_SHIRTS[rng.randi_range(0, CROWD_SHIRTS.size() - 1)]))
		sprites.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "RaceCrowd%d" % (number + 1)
	crowd.multimesh = sprites
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crowd.set_meta("seat_capacity", seats.size())
	crowd.set_meta("occupancy", float(sprites.instance_count) / seats.size())
	add_child(crowd)

func _wall_pose(rows: Array, station: float, setback := 7.0) -> Transform3D:
	var total := 0.0
	for i in range(rows.size() - 1): total += _v(rows[i][0]).distance_to(_v(rows[i + 1][0]))
	var target := fposmod(station, total)
	var walked := 0.0
	for i in range(rows.size() - 1):
		var a := _v(rows[i][0])
		var b := _v(rows[i + 1][0])
		var length := a.distance_to(b)
		if walked + length >= target:
			var outward := a - _v(rows[i][1])
			outward.y = 0.0
			outward = outward.normalized()
			var origin := a.lerp(b, (target - walked) / length) + outward * setback
			return Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), origin)
		walked += length
	return Transform3D.IDENTITY

func _stand(length: float, number: int) -> void:
	var bays := maxi(4, roundi(length / 12.0))
	var bay_width := length / bays
	for row in range(24):
		var z := row * 1.15
		var y := 0.9 + row * 0.54
		_box("deck", Vector3(0, y, z), Vector3(length, 0.16, 1.15))
		for bay in range(bays):
			var x := -length / 2 + (bay + 0.5) * bay_width
			var colour := "yellow" if number == 1 else "bench"
			_box(colour, Vector3(x, y + 0.43, z + 0.15), Vector3(bay_width - 1.4, 0.13, 0.45))
			# Two short steps per row keep the aisle slope plausible.
			_box("deck", Vector3(x - bay_width / 2 + 0.5, y - 0.23, z - 0.35), Vector3(1, 0.14, 0.55))
	for bay in range(bays + 1):
		var x := -length / 2 + bay * bay_width
		_bar(Vector3(x, 0.3, -0.6), Vector3(x, 13.2, 27.2), 0.24)
		for z in [7.0, 16.0, 26.8]:
			var y: float = 1.2 + z * 0.47
			_bar(Vector3(x, -4, z), Vector3(x, y, z), 0.23)
		if bay < bays:
			_bar(Vector3(x, 0, 26.8), Vector3(x + bay_width, 13.0, 26.8), 0.12)
			_bar(Vector3(x + bay_width, 0, 26.8), Vector3(x, 13.0, 26.8), 0.12)
		if bay > 0 and bay < bays:
			_rail(Vector3(x + 0.5, 1, 0), Vector3(x + 0.5, 13.3, 26.5))
	_box("deck", Vector3(0, 13.3, 28.3), Vector3(length, 0.22, 3.0))
	_rail(Vector3(-length / 2, 13.4, 29.6), Vector3(length / 2, 13.4, 29.6))
	_rail(Vector3(-length / 2, 0.9, -0.5), Vector3(length / 2, 0.9, -0.5))
	for side in [-1.0, 1.0]:
		_rail(Vector3(side * length / 2, 1, 0), Vector3(side * length / 2, 13.4, 27))
		# End access stair, rising away from the track to the rear concourse.
		var x: float = side * (length / 2 + 1.5)
		for step in range(54):
			_box("deck", Vector3(x, -3.8 + step * 0.323, step * 0.54), Vector3(2.4, 0.13, 0.54))
		_rail(Vector3(x + side, -3.8, 0), Vector3(x + side, 13.4, 29))
	for i in range(7):
		var x := -length / 2 + 5.0 + i * (length - 10.0) / 6.0
		_bar(Vector3(x, 13.4, 29), Vector3(x, 17.5, 29), 0.07)
		_flag(Vector3(x, 17.2, 29), Color.from_hsv(float(number * 7 + i) / 21.0, 0.8, 0.95))

func _flag_stand() -> void:
	const DECK_HEIGHT := 3.65
	const ROOF_HEIGHT := 5.95
	# The ground plane sits below the banked straight. Carry the legs down to it.
	var footing := -0.2 - _placement.origin.y
	for x in [-1.13, 1.13]:
		for z in [-0.74, 0.74]:
			_box("deck", Vector3(x, footing + 0.10, z), Vector3(0.48, 0.20, 0.48))
			_bar(Vector3(x, footing + 0.20, z), Vector3(x, ROOF_HEIGHT, z), 0.14)
		_bar(Vector3(x, footing + 1.0, -0.74), Vector3(x, DECK_HEIGHT, 0.74), 0.075)
		_bar(Vector3(x, footing + 1.0, 0.74), Vector3(x, DECK_HEIGHT, -0.74), 0.075)
	_bar(Vector3(-1.13, footing + 1.0, -0.74), Vector3(1.13, DECK_HEIGHT, -0.74), 0.075)
	_bar(Vector3(1.13, footing + 1.0, -0.74), Vector3(-1.13, DECK_HEIGHT, -0.74), 0.075)

	_box("deck", Vector3(0, DECK_HEIGHT - 0.09, 0), Vector3(2.70, 0.18, 1.86))
	_box("flag_stand_blue", Vector3(0, DECK_HEIGHT + 0.31, -0.91), Vector3(2.70, 0.62, 0.10))
	_box("cladding", Vector3(0, ROOF_HEIGHT, 0), Vector3(3.04, 0.12, 2.18))
	_box("flag_stand_blue", Vector3(0, ROOF_HEIGHT - 0.10, -1.06), Vector3(3.04, 0.16, 0.11))
	_rail(Vector3(-1.29, DECK_HEIGHT, -0.88), Vector3(1.29, DECK_HEIGHT, -0.88))
	for x in [-1.29, 1.29]:
		_rail(Vector3(x, DECK_HEIGHT, -0.88), Vector3(x, DECK_HEIGHT, 0.88))
	# Leave an opening in the rear railing where the ladder meets the deck.
	for side in [-1.0, 1.0]:
		_rail(Vector3(side * 0.32, DECK_HEIGHT, 0.88), Vector3(side * 1.29, DECK_HEIGHT, 0.88))
		_bar(Vector3(side * 0.28, footing + 0.12, 0.98), Vector3(side * 0.28, DECK_HEIGHT + 1.05, 0.98), 0.055)
	for step_y in range(1, ceili((DECK_HEIGHT - footing) / 0.30)):
		var y := footing + step_y * 0.30
		_bar(Vector3(-0.28, y, 0.98), Vector3(0.28, y, 0.98), 0.038)

	# A small checkered panel distinguishes the starter's stand from the press box.
	for column in range(8):
		for row in range(2):
			var key := "cladding" if (column + row) % 2 == 0 else "glass"
			_box(key, Vector3((column - 3.5) * 0.17, DECK_HEIGHT + 0.22 + row * 0.17, -0.966), Vector3(0.17, 0.17, 0.012))

	var starter := Sprite3D.new()
	starter.name = "Starter"
	starter.texture = preload("res://content/tracks/phoenix/textures/track_marshal.png")
	starter.pixel_size = 1.80 / starter.texture.get_height()
	starter.position = _placement * Vector3(0.19, DECK_HEIGHT + 0.9, -0.32)
	starter.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	starter.shaded = true
	starter.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	starter.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(starter)

func _booth() -> void:
	# Elevated two-storey cream press box, projecting central bay and small
	# upper control room reproduce the distinctive silhouette in the photo.
	for x in [-14.0, -5.0, 5.0, 14.0]:
		for z in [15.0, 24.0]:
			_bar(Vector3(x, -3.8, z), Vector3(x, 18.6, z), 0.38)
	_box("steel", Vector3(0, 18.4, 20), Vector3(33, 0.5, 12))
	_box("cladding", Vector3(0, 22.7, 20), Vector3(32, 8.2, 11))
	_box("cladding", Vector3(0, 24.0, 13.9), Vector3(9.0, 5.6, 2.0))
	for floor_index in range(2):
		var y := 21.0 + floor_index * 3.6
		for bay in range(6):
			var x := -13.2 + bay * 5.28
			_box("glass", Vector3(x, y, 14.46), Vector3(4.75, 2.0, 0.1))
			_box("trim", Vector3(x, y - 1.07, 14.35), Vector3(4.9, 0.12, 0.22))
		_box("glass", Vector3(0, y + 0.1, 12.86), Vector3(8.5, 1.9, 0.1))
		for side in [-1.0, 1.0]:
			_box("glass", Vector3(side * 16.04, y, 20), Vector3(0.1, 2.0, 9.2))
	# Fine vertical battens suggest the reference's corrugated metal siding.
	for rib in range(107):
		var x := -15.9 + rib * 0.3
		for band in [Vector2(19.2, 1.0), Vector2(22.8, 1.0), Vector2(26.3, 0.7)]:
			_box("trim", Vector3(x, band.x, 14.43), Vector3(0.035, band.y, 0.10))
	_box("cladding", Vector3(0, 27.0, 20), Vector3(33, 0.35, 12))
	_box("cladding", Vector3(0, 28.9, 18.6), Vector3(10, 3.6, 8.0))
	_box("glass", Vector3(0, 29.0, 14.55), Vector3(9.4, 2.25, 0.12))
	_box("cladding", Vector3(0, 30.85, 18.6), Vector3(10.7, 0.3, 8.7))
	for x in [-3.0, 0.0, 3.0]:
		_box("trim", Vector3(x, 29.0, 14.44), Vector3(0.08, 2.3, 0.12))
	_rail(Vector3(-16, 27.2, 14.3), Vector3(-5.5, 27.2, 14.3))
	_rail(Vector3(5.5, 27.2, 14.3), Vector3(16, 27.2, 14.3))
	var sign := Label3D.new()
	sign.name = "RacewayBoothSign"
	sign.text = "Phoenix  International  Raceway"
	sign.font_size = 96
	sign.pixel_size = 0.012
	sign.modulate = Color("25373e")
	sign.outline_size = 0
	sign.no_depth_test = false
	sign.transform = _placement * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 19.15, 14.25))
	add_child(sign)

func _flag(origin: Vector3, colour: Color) -> void:
	var surface := _surface("flags")
	for segment in range(12):
		var x0 := float(segment) / 12.0
		var x1 := float(segment + 1) / 12.0
		for uv in [Vector2(x0, 0), Vector2(x1, 1), Vector2(x1, 0), Vector2(x0, 0), Vector2(x0, 1), Vector2(x1, 1)]:
			surface.set_color(colour)
			surface.set_normal(_placement.basis * Vector3.FORWARD)
			surface.set_uv(uv)
			surface.add_vertex(_placement * (origin + Vector3(uv.x * 1.7, -uv.y * 0.85, 0)))

func _rail(a: Vector3, b: Vector3) -> void:
	for height in [0.5, 1.05]: _bar(a + Vector3.UP * height, b + Vector3.UP * height, 0.045)
	var count := maxi(1, ceili(a.distance_to(b) / 2.5))
	for i in range(count + 1):
		var base := a.lerp(b, float(i) / count)
		_bar(base, base + Vector3.UP * 1.05, 0.06)

func _bar(a: Vector3, b: Vector3, width: float) -> void:
	var along := (b - a).normalized()
	var across := along.cross(Vector3.UP)
	if across.length_squared() < 0.01: across = along.cross(Vector3.RIGHT)
	across = across.normalized()
	_box("steel", (a + b) / 2, Vector3(width, a.distance_to(b), width), Basis(across, along, across.cross(along)))

func _surface(key: String) -> SurfaceTool:
	if not _groups.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_groups[key] = surface
	return _groups[key]

func _box(key: String, center: Vector3, size: Vector3, rotation := Basis.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	_surface(key).append_from(mesh, 0, _placement * Transform3D(rotation, center))

func _v(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])
