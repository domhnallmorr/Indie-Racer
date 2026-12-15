@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## An Indianapolis-style mast and stacked scoring panels, readable on all four sides.

const DISPLAY_ROWS := 8
const DISPLAY_COLOR := Color("ffc870")

var _faces: Array[Dictionary] = []
var _session: Node
var _timing: Node
var _refresh_in := 0.0
var _caption := ""
var _numbers := ""

func build(venue := "NASHVILLE", facility := "SUPERSPEEDWAY") -> void:
	set_process(false)
	for pair in [["foundation", "aba99d"], ["steel", "849297"], ["mast", "596468"],
			["screen", "151c23"], ["rails", "354551"], ["header", "233a56"], ["trim", "b89349"]]:
		_material(pair[0], pair[1])
	_box("foundation", Vector3(0, 0.35, 0), Vector3(4.5, 0.7, 4.5))
	_box("mast", Vector3(0, 19.7, 0), Vector3(2.0, 38.0, 2.0))
	for x in [-1.22, 1.22]:
		for z in [-1.22, 1.22]:
			_beam("steel", Vector3(x, 0.68, z), Vector3(x, 37.7, z), 0.18)
	for y in range(2, 15, 3):
		for side in range(4):
			var face := Basis(Vector3.UP, side * PI * 0.5)
			_beam("steel", face * Vector3(-1.22, y, 1.22),
				face * Vector3(1.22, y + 3.0, 1.22), 0.13)
	_box("rails", Vector3(0, 24.7, 0), Vector3(3.9, 20.7, 3.9))
	_box("screen", Vector3(0, 24.7, 0), Vector3(3.55, 20.15, 4.0))
	_box("screen", Vector3(0, 24.7, 0), Vector3(4.0, 20.15, 3.55))
	_box("header", Vector3(0, 37.3, 0), Vector3(5.5, 4.4, 5.5))
	for y in [35.11, 39.5]:
		_box("trim", Vector3(0, y, 0), Vector3(5.7, 0.17, 5.7))
	_box("steel", Vector3(0, 40.1, 0), Vector3(0.08, 1.15, 0.08))

	for side in range(4):
		var face := Node3D.new()
		face.rotation.y = side * PI * 0.5
		add_child(face)
		var basis := face.basis
		for row in range(DISPLAY_ROWS):
			var y := 30.0 - 1.85 * row
			_box("rails", basis * Vector3(0, y - 0.9, 2.01), Vector3(3.7, 0.055, 0.06), basis)
			_label(face, "%02d" % (row + 1), Vector3(-0.88, y, 2.07), 0.017, Color("aab9bd"))
		_label(face, venue, Vector3(0, 37.95, 2.76), minf(.015, .135 / maxi(1,venue.length())), Color("f6ead1"))
		_label(face, facility, Vector3(0, 36.66, 2.76), 0.009, Color("f6ead1"))
		var caption := _label(face, "", Vector3(0, 33.45, 2.055), 0.011, DISPLAY_COLOR)
		var numbers: Array[Label3D] = []
		for row in range(DISPLAY_ROWS):
			numbers.append(_label(face, "", Vector3(0.8, 30.0 - 1.85 * row, 2.07), 0.019, DISPLAY_COLOR))
		_faces.append({"caption": caption, "numbers": numbers})
	_finish()
	_show("LAP  ---", [])

func configure_race(session: Node, timing: Node) -> void:
	_session = session
	_timing = timing
	_refresh()
	set_process(true)

func _process(delta: float) -> void:
	_refresh_in -= delta
	if _refresh_in <= 0.0:
		_refresh()

func _refresh() -> void:
	_refresh_in = 0.5
	var standings: Array[Dictionary] = _timing.standings()
	var formation: bool = _session.status in [_session.Status.NOT_STARTED, _session.Status.FORMATION]
	var caption := "GRID"
	if formation:
		standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	elif not standings.is_empty():
		var lap := mini(_session.race_laps, int(standings[0].laps) + 1)
		caption = "LAP  %03d" % lap
	var numbers: Array[String] = []
	for i in range(mini(standings.size(), DISPLAY_ROWS)):
		var car: Node3D = standings[i].car
		var roster: Dictionary = car.get_meta("roster_entry", {})
		numbers.append(str(roster.get("number", "YOU" if car.human_controlled else "--")))
	_show(caption, numbers)

func _show(caption: String, numbers: Array[String]) -> void:
	var joined := ",".join(numbers)
	if _caption == caption and _numbers == joined:
		return
	_caption = caption
	_numbers = joined
	for face in _faces:
		face.caption.text = caption
		for row in range(DISPLAY_ROWS):
			face.numbers[row].text = numbers[row] if row < numbers.size() else "--"

func _label(face: Node3D, value: String, at: Vector3, size: float, colour: Color) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.position = at
	label.font_size = 64
	label.pixel_size = size
	label.modulate = colour
	label.outline_size = 0
	face.add_child(label)
	return label
