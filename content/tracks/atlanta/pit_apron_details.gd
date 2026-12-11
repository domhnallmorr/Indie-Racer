@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Static pit equipment and media staff parked behind Atlanta's pit boxes.

const UtilityCarts = preload("res://content/tracks/homestead/paddock_vehicles.gd")
const Media = preload("res://content/tracks/homestead/trackside_details.gd")

func build(stations: Array[Node3D]) -> void:
	for entry in [["frame", "666f74"], ["tray", "a94c37"], ["rubber", "202324"]]:
		_material(entry[0], entry[1])
	var tyre := TorusMesh.new()
	tyre.inner_radius = .17
	tyre.outer_radius = .35
	tyre.rings = 20
	tyre.ring_segments = 10
	var caster := CylinderMesh.new()
	caster.top_radius = .095
	caster.bottom_radius = .095
	caster.height = .055
	caster.radial_segments = 12

	# Stage the equipment near individual teams, away from the three crossings.
	for spec in [[1, -3.4, -4.4, 12.0], [6, 3.8, -4.7, 86.0], [10, -3.4, -4.2, -9.0],
			[15, -3.5, -4.3, 104.0], [21, 3.6, -4.5, 65.0], [25, -3.4, -4.4, -93.0]]:
		var origin := stations[spec[0]].position + Vector3(spec[1], 0, spec[2])
		_placement = Transform3D(Basis(Vector3.UP, deg_to_rad(spec[3])), origin)
		_tyre_cart(tyre, caster)
	_finish()

	var vehicles := UtilityCarts.new()
	vehicles.name = "UtilityCarts"
	add_child(vehicles)
	vehicles.build_utility_carts(
		[Transform3D(Basis(Vector3.UP, PI*.5), stations[2].position + Vector3(0,0,-7.2)),
			Transform3D(Basis(Vector3.UP, PI*.46), stations[26].position + Vector3(1.0,0,-6.8))],
		[Transform3D(Basis(Vector3.UP, -PI*.52), stations[17].position + Vector3(0,0,-7.0))])

	var crew := Node3D.new()
	crew.name = "MediaStaff"
	add_child(crew)
	Media.add_person_sprite(crew, "CameraOperator", Media.STAFF,
		stations[1].position + Vector3(1.6,0,-6.0), 1.80, Media.CAMERA_OPERATOR)
	Media.add_person_sprite(crew, "Photographer", Media.STAFF,
		stations[2].position + Vector3(-5.0,0,-4.7), 1.75, Media.PHOTOGRAPHER, true)
	Media.add_person_sprite(crew, "Photographer", Media.STAFF,
		stations[15].position + Vector3(4.0,0,-7.3), 1.75, Media.PHOTOGRAPHER)
	Media.add_person_sprite(crew, "RadioMarshal", Media.STAFF,
		stations[22].position + Vector3(-2.0,0,-5.7), 1.76, Media.RADIO)

func _tyre_cart(tyre: TorusMesh, caster: CylinderMesh) -> void:
	_box("tray", Vector3(0,.22,0), Vector3(.84,.09,1.56))
	for x in [-.39, .39]:
		_box("frame", Vector3(x,.3,0), Vector3(.04,.1,1.56))
		_beam("frame", Vector3(x,.2,.73), Vector3(x,.88,.84), .045)
		for z in [-.56, .56]:
			var axle := Transform3D(Basis(Vector3.FORWARD, PI*.5), Vector3(x,.095,z))
			_surface("rubber").append_from(caster, 0, _placement * axle)
	_beam("frame", Vector3(-.39,.88,.84), Vector3(.39,.88,.84), .045)
	var profile := Basis.from_scale(Vector3(1,1.5,1))
	for z in [-.38, .38]:
		for level in range(3):
			var slick := Transform3D(profile, Vector3(0,.40+level*.26,z))
			_surface("rubber").append_from(tyre, 0, _placement * slick)
