@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Compact starter's platform with ladder access from the paved concourse.

const DECK_HEIGHT := 4.55 # Above the wall cap and its 4 m catchfence.
const ROOF_HEIGHT := 6.85

func build(wall_top: Vector3, outward: Vector3) -> void:
	transform = Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), wall_top)
	for entry in [["steel", "c0c6c5"], ["supports", "626b69"], ["concrete", "a4a69e"],
		["red", "a23836"], ["cream", "e5dfcd"], ["black", "252b2e"]]:
		_material(entry[0], entry[1])

	# Footings and ladder stay outside the wall. The deck projects over the fence.
	for x in [-1.22, 1.22]:
		_box("concrete", Vector3(x, -2.0, 1.25), Vector3(.65, 1.5, 1.5))
		for z in [.78, 1.74]:
			_beam("supports", Vector3(x, -2.0, z), Vector3(x, DECK_HEIGHT, z), .15)
		_beam("supports", Vector3(x, -.8, .78), Vector3(x, DECK_HEIGHT, 1.74), .09)
		_beam("supports", Vector3(x, 2.0, .78), Vector3(x, DECK_HEIGHT-.16, -1.38), .12)
		_rail(Vector3(x, DECK_HEIGHT, -1.38), Vector3(x, DECK_HEIGHT, 1.74))
		for z in [-1.38, 1.74]:
			_beam("steel", Vector3(x, DECK_HEIGHT, z), Vector3(x, ROOF_HEIGHT, z), .08)

	_box("supports", Vector3(0, DECK_HEIGHT-.1, .18), Vector3(2.85, .2, 3.32))
	_box("cream", Vector3(0, ROOF_HEIGHT, .18), Vector3(3.2, .15, 3.65))
	_box("red", Vector3(0, DECK_HEIGHT+.22, -1.48), Vector3(2.85, .64, .1))
	_rail(Vector3(-1.22, DECK_HEIGHT, -1.40), Vector3(1.22, DECK_HEIGHT, -1.40))
	for side in [-1.0, 1.0]:
		_rail(Vector3(side*.34, DECK_HEIGHT, 1.74), Vector3(side*1.22, DECK_HEIGHT, 1.74))
		_beam("steel", Vector3(side*.30, -1.65, 1.93), Vector3(side*.30, DECK_HEIGHT+1.05, 1.93), .05)
	for rung in range(20):
		var height := -1.4+rung*.30
		_beam("steel", Vector3(-.30, height, 1.93), Vector3(.30, height, 1.93), .036)

	for column in range(10):
		for row in range(2):
			var key := "cream" if (column+row)%2 == 0 else "black"
			_box(key, Vector3((column-4.5)*.21, DECK_HEIGHT+.18+row*.21, -1.54), Vector3(.21, .21, .02))
	_finish()
