@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Parked on the garage hardstanding, with access clear at the garage doors and aisles.
const Transporters = preload("res://content/tracks/mile_oval/transporters/transporters.gd")


func build() -> void:
	var transporters := Transporters.new()
	transporters.name = "ParkedTransporters"
	# Centers of painted bays on the lake side of the first garage row.
	for slot in [Vector2(-224, 68), Vector2(-212, 67.7), Vector2(-200, 68.5),
			Vector2(112, 68.3), Vector2(124, 67.5), Vector2(136, 68.1)]:
		transporters.placements.append(Transform3D(Basis.IDENTITY, Vector3(slot.x, 0, slot.y)))
	transporters.parking_liveries = [["PENNZOIL", "dfb21c"], ["TEAM MENARD", "dc233b"],
		["DELPHI", "29507a"], ["HARRAH'S", "582b62"], ["HOLLYWOOD", "3e6883"], ["WALKER RACING", "44654c"]]
	add_child(transporters)

	# Cart-length pockets between garage pads and the ends of the painted bays.
	var teal: Array[Transform3D] = []
	var gold: Array[Transform3D] = []
	for slot in [Vector3(-166, 90, 78.4), Vector3(-160, 90, 78.8), Vector3(167, -90, 78.7),
			Vector3(-130, -90, 123.6), Vector3(147, 90, 123.2), Vector3(154, 90, 124.0)]:
		var poses := teal if slot.y > 0 else gold
		poses.append(Transform3D(Basis(Vector3.UP, deg_to_rad(slot.y)), Vector3(slot.x, 0, slot.z)))
	build_utility_carts(teal, gold)


func build_utility_carts(teal: Array[Transform3D], gold: Array[Transform3D]) -> void:
	for entry in [["cart_teal", "4d8487"], ["cart_gold", "b49648"], ["cart_roof", "e0ded0"],
			["cart_frame", "455158"], ["cart_tyres", "292d2e"], ["cart_hubs", "b0b4ae"],
			["cart_seats", "444a48"], ["cart_cargo", "737e7e"], ["cart_lamps", "d5c9a4"]]:
		_material(entry[0], entry[1])
	for pose in teal:
		_placement = pose
		_cart("cart_teal")
	for pose in gold:
		_placement = pose
		_cart("cart_gold")
	_finish()


func _cart(paint: String) -> void:
	# Short-wheelbase two-seater with an open frame and a low rear cargo tray.
	_box("cart_frame", Vector3(0, .34, 0), Vector3(1.21, .24, 2.85))
	_box(paint, Vector3(0, .58, -.93), Vector3(1.25, .42, .92))
	_box(paint, Vector3(0, .53, .20), Vector3(1.20, .33, .82))
	_box("cart_seats", Vector3(0, .77, .08), Vector3(1.04, .15, .50))
	_box("cart_seats", Vector3(0, 1.02, .35), Vector3(1.04, .40, .11))
	_box("cart_frame", Vector3(0, .61, .98), Vector3(1.26, .14, .98))
	_box(paint, Vector3(0, .77, 1.44), Vector3(1.25, .30, .09))
	_box("cart_cargo", Vector3(-.23, .83, 1), Vector3(.58, .33, .50))
	_box("cart_frame", Vector3(-.32, 1.11, -.59), Vector3(.30, .055, .21), Basis(Vector3.RIGHT, .33))
	_box("cart_roof", Vector3(0, 1.85, -.18), Vector3(1.29, .095, 1.95))
	for side in [-1.0, 1.0]:
		var x := float(side)
		_box(paint, Vector3(x * .61, .77, 1.0), Vector3(.08, .30, .96))
		_box("cart_lamps", Vector3(x * .43, .63, -1.40), Vector3(.23, .13, .05))
		_beam("cart_frame", Vector3(x * .53, .77, -.92), Vector3(x * .53, 1.82, -.97), .05)
		_beam("cart_frame", Vector3(x * .53, .71, .62), Vector3(x * .53, 1.82, .71), .05)
		for axle in [-.94, .98]:
			_wheel("cart_tyres", Vector3(x * .57, .24, axle), .24, .24)
			_wheel("cart_hubs", Vector3(x * .695, .24, axle), .113, .027)


func _wheel(key: String, center: Vector3, radius: float, width: float) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = width
	cylinder.radial_segments = 12
	var axle := Transform3D(Basis(Vector3.FORWARD, PI * .5), center)
	_surface(key).append_from(cylinder, 0, _placement * axle)
