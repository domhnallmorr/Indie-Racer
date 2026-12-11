@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Fence-side signs, starter's stand and static people. All positions are track-local.
const MARSHAL := preload("res://content/tracks/phoenix/textures/track_marshal.png")
const STAFF := preload("res://content/tracks/homestead/textures/paddock_staff.png")
const MECHANICS := preload("res://content/tracks/mile_oval/pit_station/crew.png")
const GOODYEAR := preload("res://content/tracks/mile_oval/hoardings/goodyear_wordmark.png")
const FEDEX := preload("res://content/tracks/mile_oval/hoardings/fedex_1994.svg")
const BOSCH := preload("res://content/tracks/mile_oval/hoardings/bosch.png")
const PPG := preload("res://content/tracks/mile_oval/hoardings/ppg.svg")
const GROUND_Y := -.2
const BOARD_SIZE := Vector3(13.0, 3.4, .32)
const BOARD_HEIGHT := 6.50
const DECK_HEIGHT := 5.15
const ROOF_HEIGHT := 7.5
const CAMERA_OPERATOR := Rect2(123, 6, 305, 714)
const PHOTOGRAPHER := Rect2(692, 9, 286, 713)
const CLIPBOARD := Rect2(1214, 7, 275, 713)
const RADIO := Rect2(1766, 11, 245, 708)


func build(data: Dictionary, victory_lane: Node3D, paddock_y: float) -> void:
	var outer: Array = []
	var inner: Dictionary = {}
	for strip in data.strips:
		if strip.name == "OuterWall": outer = strip.rows
		if strip.name == "InnerWall": inner = strip
	var samples: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/banking.json")).samples
	var stations := PackedFloat64Array()
	for sample in samples: stations.append(sample.distance_m)
	for entry in [["steel", "8b9698"], ["support", "586569"], ["concrete", "a0a29b"],
			["cream", "e2dfcf"], ["teal", "419292"], ["navy", "284559"], ["black", "2d3234"],
			["goodyear_blue", "25548b"], ["miami_orange", "bf672e"]]:
		_material(entry[0], entry[1])

	var turns_12 := (float(data.pit_exit.turn_start_m) + float(data.pit_exit.turn_end_m)) * .5
	var turns_34 := (float(data.pit_entry.start_m) + float(data.pit_entry.turn_end_m)) * .5
	_board(_wall_frame(outer, stations, turns_12 - 15.0), "Goodyear", "goodyear_blue", GOODYEAR,
		Vector2(11.5, 2.28), Rect2(.008, .267, .985, .468))
	_board(_wall_frame(outer, stations, turns_12), "Homestead", "navy", null)
	_board(_wall_frame(outer, stations, turns_12 + 15.0), "FedEx", "cream", FEDEX, Vector2(9.4, 2.8))
	_board(_wall_frame(outer, stations, turns_34 - 15.0), "Bosch", "cream", BOSCH,
		Vector2(11.25, 2.5), Rect2(0, .28, 1, .49))
	_board(_wall_frame(outer, stations, turns_34), "Miami-Dade", "miami_orange", null)
	_board(_wall_frame(outer, stations, turns_34 + 15.0), "PPG", "cream", PPG, Vector2(3.8, 2.72))
	_flag_stand(_wall_frame(outer, stations, 0.0))

	var inner_distances := PackedFloat64Array(inner.sample_distances_m)
	var posts := Node3D.new()
	posts.name = "SafetyCrew"
	add_child(posts)
	for station in [365.0, 612.0, 825.0, 1165.0, 1630.0, 1900.0, 2090.0]:
		_marshal_post(posts, _wall_frame(inner.rows, inner_distances, station, 0, 3))
	_paddock_staff(victory_lane, paddock_y)
	_finish()


func _wall_frame(rows: Array, distances: PackedFloat64Array, station: float, face := 1, back := 0) -> Transform3D:
	var i := clampi(distances.bsearch(station) - 1, 0, rows.size() - 2)
	var t := inverse_lerp(distances[i], distances[i + 1], station)
	var a := _point(rows[i][face]).lerp(_point(rows[i + 1][face]), t)
	var b := _point(rows[i][back]).lerp(_point(rows[i + 1][back]), t)
	var outward := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	return Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), a)


func _board(frame: Transform3D, title: String, panel: String, artwork: Texture2D,
		logo_size := Vector2.ZERO, region := Rect2(0, 0, 1, 1)) -> void:
	_placement = frame.translated_local(Vector3(0, 0, 1.35))
	var footing := GROUND_Y - _placement.origin.y
	for x in [-4.4, 4.4]:
		_beam("support", Vector3(x, footing, .23), Vector3(x, BOARD_HEIGHT + 1.30, .23), .22)
		_beam("support", Vector3(x, footing, 1.75), Vector3(x, BOARD_HEIGHT - .80, .23), .15)
	_box("support", Vector3(0, BOARD_HEIGHT - 1.34, .22), Vector3(BOARD_SIZE.x, .12, .20))
	_box(panel, Vector3(0, BOARD_HEIGHT, 0), BOARD_SIZE)
	var front := _placement * Transform3D(Basis(Vector3.UP, PI), Vector3(0, BOARD_HEIGHT, -.18))
	if artwork == null:
		_box("cream", Vector3(0, BOARD_HEIGHT - 1.36, -.17), Vector3(BOARD_SIZE.x - .55, .12, .03))
		_label(title.to_upper(), front, .018)
		return
	var logo := MeshInstance3D.new()
	logo.name = title
	var quad := QuadMesh.new()
	quad.size = logo_size
	logo.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = artwork
	mat.uv1_scale = Vector3(region.size.x, region.size.y, 1)
	mat.uv1_offset = Vector3(region.position.x, region.position.y, 0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.roughness = .95
	logo.material_override = mat
	logo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	logo.transform = front
	add_child(logo)


func _flag_stand(frame: Transform3D) -> void:
	var stand := Node3D.new()
	stand.name = "StarterStand"
	stand.transform = frame.translated_local(Vector3(0, 0, 2.8))
	add_child(stand)
	_placement = stand.transform
	var footing := GROUND_Y - stand.position.y
	for x in [-1.16, 1.16]:
		for z in [-.77, .77]:
			_box("concrete", Vector3(x, footing + .11, z), Vector3(.52, .22, .52))
			_beam("steel", Vector3(x, footing + .18, z), Vector3(x, ROOF_HEIGHT, z), .16)
		_beam("support", Vector3(x, footing + .7, -.77), Vector3(x, DECK_HEIGHT, .77), .09)
		_beam("support", Vector3(x, footing + .7, .77), Vector3(x, DECK_HEIGHT, -.77), .09)
		_rail(Vector3(x, DECK_HEIGHT, -.84), Vector3(x, DECK_HEIGHT, .85))
	_box("support", Vector3(0, DECK_HEIGHT - .11, 0), Vector3(2.72, .22, 1.86))
	_box("teal", Vector3(0, DECK_HEIGHT + .32, -.92), Vector3(2.72, .64, .11))
	_box("cream", Vector3(0, ROOF_HEIGHT, 0), Vector3(3.22, .18, 2.26))
	_box("navy", Vector3(0, ROOF_HEIGHT - .13, -1.12), Vector3(3.22, .16, .09))
	_rail(Vector3(-1.16, DECK_HEIGHT, -.85), Vector3(1.16, DECK_HEIGHT, -.85))
	for side in [-1.0, 1.0]:
		_rail(Vector3(side * .34, DECK_HEIGHT, .85), Vector3(side * 1.16, DECK_HEIGHT, .85))
		_beam("steel", Vector3(side * .29, footing, .99), Vector3(side * .29, DECK_HEIGHT + .95, .99), .063)
	for step in range(1, ceili((DECK_HEIGHT - footing) / .29)):
		var y := footing + step * .29
		_beam("steel", Vector3(-.29, y, .99), Vector3(.29, y, .99), .041)
	for column in range(8):
		for row in range(2):
			var material := "cream" if (column + row) % 2 == 0 else "black"
			_box(material, Vector3((column - 3.5) * .19, DECK_HEIGHT + .22 + row * .19, -.981),
				Vector3(.19, .19, .019))
	add_person_sprite(stand, "Starter", MARSHAL, Vector3(.22, DECK_HEIGHT, -.34), 1.83)


func _marshal_post(parent: Node3D, frame: Transform3D) -> void:
	_placement = frame.translated_local(Vector3(0, 0, 1.85))
	var top := .12 - _placement.origin.y
	_box("concrete", Vector3(0, top - .16, 0), Vector3(3.45, .32, 1.82))
	add_person_sprite(parent, "Marshal", MARSHAL, _placement * Vector3(-.73, top, -.13), 1.82)
	add_person_sprite(parent, "Marshal", MARSHAL, _placement * Vector3(.74, top, .18), 1.74, Rect2(), true)


func _paddock_staff(victory_lane: Node3D, paddock_y: float) -> void:
	var people := Node3D.new()
	people.name = "PaddockStaff"
	add_child(people)
	var mechanic_width := float(MECHANICS.get_width()) / 3
	var mechanic_slots := [Vector2(-204.6, 76.0), Vector2(-200.9, 80.0), Vector2(-157.2, 79.7),
		Vector2(126.6, 72.6), Vector2(133.4, 71.0), Vector2(163.6, 79.7)]
	for i in range(mechanic_slots.size()):
		var slot: Vector2 = mechanic_slots[i]
		var region := Rect2((i % 3) * mechanic_width, 0, mechanic_width, MECHANICS.get_height())
		add_person_sprite(people, "Mechanic", MECHANICS, Vector3(slot.x, paddock_y, slot.y), 1.84, region, i % 2 == 1)
	for spot in [Vector3(-36.7, .016, 8.4), Vector3(-12.1, .016, 6.7)]:
		add_person_sprite(people, "CameraOperator", STAFF, victory_lane.transform * spot, 1.80, CAMERA_OPERATOR)
	for spot in [Vector3(-30.8, .016, 9.8), Vector3(22.6, .016, 7.9)]:
		add_person_sprite(people, "Photographer", STAFF, victory_lane.transform * spot, 1.75, PHOTOGRAPHER, true)
	add_person_sprite(people, "Official", STAFF, victory_lane.transform * Vector3(12.5, .016, 9.2), 1.82, CLIPBOARD)
	var official_slots := [Vector2(-137, 123.8), Vector2(-132.9, 122.1), Vector2(143.1, 122.5), Vector2(159.8, 124.7)]
	for i in range(official_slots.size()):
		var spot: Vector2 = official_slots[i]
		var radio := i % 2 == 1
		add_person_sprite(people, "Official", STAFF, Vector3(spot.x, paddock_y, spot.y), 1.76 if radio else 1.82,
			RADIO if radio else CLIPBOARD, spot.x < 0)


static func add_person_sprite(parent: Node3D, role: String, texture: Texture2D, foot: Vector3, height: float,
		region := Rect2(), mirrored := false) -> void:
	var person := Sprite3D.new()
	person.name = role
	person.texture = texture
	if region.has_area():
		person.region_enabled = true
		person.region_rect = region
	person.pixel_size = height / (region.size.y if region.has_area() else texture.get_height())
	person.position = foot + Vector3.UP * height * .5
	person.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	person.shaded = true
	person.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	person.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	person.flip_h = mirrored
	parent.add_child(person, true)


func _label(title: String, pose: Transform3D, pixel_size: float) -> void:
	var label := Label3D.new()
	label.text = title
	label.name = title
	label.font_size = 96
	label.pixel_size = pixel_size
	label.modulate = Color("eee7cd")
	label.outline_size = 0
	label.shaded = true
	label.transform = pose
	add_child(label)


func _point(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])
