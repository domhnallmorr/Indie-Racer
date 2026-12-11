@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Starter's platform aligned with the timing stripe and the local wall.

const DECK := 4.12
const ROOF := 6.43

func build(wall_top: Vector3, outward: Vector3, ground_y: float) -> void:
	transform = Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), wall_top)
	for entry in [["steel", "c4cbd0"], ["frame", "47535f"], ["footing", "b6b3a5"],
		["navy", "254777"], ["ivory", "eee9d9"], ["gold", "d6af57"]]:
		_material(entry[0], entry[1])

	var ground := ground_y - wall_top.y
	for x in [-1.47, 1.47]:
		for z in [0.85, 2.45]:
			_box("footing", Vector3(x, ground + 0.13, z), Vector3(0.55, 0.32, 0.55))
			_beam("frame", Vector3(x, ground + 0.24, z), Vector3(x, DECK, z), 0.15)
		_beam("frame", Vector3(x, ground + 0.34, 2.45), Vector3(x, DECK - 0.24, 0.85), 0.10)
		_beam("frame", Vector3(x, DECK - 0.86, 0.85), Vector3(x, DECK - 0.13, -0.95), 0.13)
		_rail(Vector3(x, DECK, -1.03), Vector3(x, DECK, 2.45))
		_rail(Vector3(x, DECK, 2.45), Vector3(signf(x) * 0.37, DECK, 2.45))
		for z in [-1.03, 2.45]:
			_beam("steel", Vector3(x, DECK, z), Vector3(x, ROOF, z), 0.08)
	_rail(Vector3(-1.47, DECK, -1.03), Vector3(1.47, DECK, -1.03))
	for x in [-0.32, 0.32]:
		_beam("steel", Vector3(x, ground + 0.12, 2.59), Vector3(x, DECK + 1.05, 2.59), 0.05)
	for rung in range(floori((DECK - ground) / 0.28)):
		var y := ground + 0.23 + rung * 0.28
		_beam("steel", Vector3(-0.32, y, 2.59), Vector3(0.32, y, 2.59), 0.037)

	_box("frame", Vector3(0, DECK - 0.105, 0.71), Vector3(3.13, 0.21, 3.62))
	_box("ivory", Vector3(0, ROOF, 0.71), Vector3(3.48, 0.14, 3.97))
	_box("navy", Vector3(0, ROOF - 0.09, -1.28), Vector3(3.48, 0.16, 0.08))
	_box("navy", Vector3(0, DECK + 0.32, -1.12), Vector3(3.10, 0.64, 0.10))
	_box("gold", Vector3(0, DECK + 0.075, -1.18), Vector3(3.10, 0.09, 0.025))
	for column in range(10):
		for row in range(2):
			var key := "ivory" if (column + row) % 2 == 0 else "navy"
			_box(key, Vector3((column - 4.5) * 0.19, DECK + 0.29 + row * 0.19, -1.18),
				Vector3(0.19, 0.19, 0.025))
	_finish()
