@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Starter's platform and painted wall panels, centred on the timing stripe.

const DECK := 4.45
const ROOF := 6.65
const LETTER_OFFSET := .04
var _wall: Array
var _lap: float

func build(wall: Array, lap_length: float) -> void:
	_wall = wall
	_lap = lap_length
	for entry in [["steel", "c8d0d5"], ["frame", "47535f"], ["concrete", "a7aaa4"],
			["navy", "203e65"], ["red", "b83236"], ["cream", "ece7d9"]]:
		_material(entry[0], entry[1])
	_build_flag_stand()
	_build_wall_lettering()
	_finish()

func _build_flag_stand() -> void:
	var top := _vertex(_wall[0][3])
	var outward := _outward(0.0)
	_placement = Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), top)
	# Footings and ladder sit on the concourse; the deck clears the 4 m fence.
	var ground := -.2 - top.y
	for side in [-1.0, 1.0]:
		var x: float = side * 1.65
		for z in [.74, 2.45]:
			_box("concrete", Vector3(x, ground + .17, z), Vector3(.69, .50, .69))
			_beam("frame", Vector3(x, ground + .32, z), Vector3(x, DECK, z), .17)
		_beam("frame", Vector3(x, ground + .45, 2.45), Vector3(x, DECK - .25, .74), .09)
		_beam("frame", Vector3(x, 3.80, .74), Vector3(x, DECK - .16, -1.58), .14)
		_rail(Vector3(x, DECK, -1.58), Vector3(x, DECK, 2.45))
		_rail(Vector3(x, DECK, 2.45), Vector3(side * .38, DECK, 2.45))
		for z in [-1.58, 2.45]:
			_beam("steel", Vector3(x, DECK, z), Vector3(x, ROOF, z), .085)
		_beam("steel", Vector3(side * .34, ground + .28, 2.63), Vector3(side * .34, DECK + 1.0, 2.63), .055)
	for rung in range(25):
		var height := ground + .42 + rung * .30
		_beam("steel", Vector3(-.34, height, 2.63), Vector3(.34, height, 2.63), .038)
	_rail(Vector3(-1.65, DECK, -1.58), Vector3(1.65, DECK, -1.58))
	_box("frame", Vector3(0, DECK - .12, .43), Vector3(3.55, .24, 4.28))
	_box("cream", Vector3(0, ROOF, .43), Vector3(3.90, .15, 4.52))
	_box("navy", Vector3(0, ROOF - .09, -1.82), Vector3(3.90, .20, .09))
	_box("navy", Vector3(0, DECK + .36, -1.67), Vector3(3.55, .73, .10))
	_box("red", Vector3(0, DECK + .08, -1.73), Vector3(3.55, .14, .025))
	for column in range(10):
		for row in range(2):
			var key := "cream" if (column + row) % 2 == 0 else "frame"
			_box(key, Vector3((column - 4.5) * .27, DECK + .31 + row * .25, -1.73), Vector3(.27, .25, .025))
	_placement = Transform3D.IDENTITY

func _build_wall_lettering() -> void:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = .9
	font.variation_transform = Transform2D(Vector2(1, 0), Vector2(-.18, 1), Vector2.ZERO)
	_wall_text("TEXAS MOTOR SPEEDWAY", 0.0, .014, font)
	_wall_text("TEXAS", -18.3, .011, font)
	_wall_text("FORT WORTH", 18.3, .011, font)

func _wall_text(text: String, station: float, pixel_size: float, font: Font) -> void:
	const FONT_SIZE := 64
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * pixel_size
	var cursor := station + width * .5
	for character in text:
		var advance := font.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * pixel_size
		if character != " ":
			var s := cursor - advance * .5
			var outward := _outward(s)
			var label := Label3D.new()
			label.text = character
			label.font = font
			label.font_size = FONT_SIZE
			label.pixel_size = pixel_size
			label.outline_size = 0
			label.modulate = Color("ece7d9")
			label.shaded = true
			label.position = _sample(s, 1) + Vector3.UP * .71 - outward * LETTER_OFFSET
			label.rotation.y = atan2(-outward.x, -outward.z)
			add_child(label)
		cursor -= advance

func _outward(s: float) -> Vector3:
	return ((_sample(s, 3) - _sample(s, 2)) * Vector3(1, 0, 1)).normalized()

func _sample(s: float, column: int) -> Vector3:
	var row := fposmod(s, _lap) / _lap * (_wall.size() - 1)
	var index := mini(int(row), _wall.size() - 2)
	return _vertex(_wall[index][column]).lerp(_vertex(_wall[index + 1][column]), row - index)

func _vertex(point: Array) -> Vector3:
	return Vector3(point[0], point[1], point[2])
