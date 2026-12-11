@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Fit team shelters and tool carts to the imported concrete behind the stalls.

const SERVICE_SETBACK_M := 2.85
var _boxes: Array
var _service_edges: Array[PackedVector3Array] = []

func configure(boxes: Array, strips: Array) -> void:
	_boxes = boxes
	for strip in strips:
		if not str(strip.name).begins_with("PitSurface_") or strip.colour != "#a3a398":
			continue
		var edge := PackedVector3Array()
		for row in strip.rows:
			var point: Array = row[0]
			edge.append(Vector3(point[0], point[1], point[2]))
		_service_edges.append(edge)

func match_assigned_cars(cars: Array, _pit_boxes: Array) -> void:
	var occupied := {}
	for car in cars:
		occupied[car.player_state.assigned_pit_box_id] = car.get_meta("roster_entry", {})
	for entry in [["steel", "a5afae"], ["frame", "40484a"], ["screen", "172b2e"], ["ivory", "ddd8c9"]]:
		_material(entry[0], entry[1])
	for index in range(_boxes.size()):
		var box: Dictionary = _boxes[index]
		if not occupied.has(box.id):
			continue
		var position := Vector3(box.position[0], box.position[1], box.position[2])
		var toward_lane := Basis(Vector3.UP, deg_to_rad(box.heading_deg)).x
		var boundary := _service_edge(position, toward_lane)
		_placement = Transform3D(Basis(Vector3.UP.cross(toward_lane), Vector3.UP, toward_lane),
			boundary - toward_lane * SERVICE_SETBACK_M)
		var colour := str(occupied[box.id].get("colour", "#355980")).trim_prefix("#")
		var canopy := "Team_" + colour
		if not _materials.has(canopy):
			_material(canopy, colour)
		_build_station(index + 1, canopy)
	_finish()

func _service_edge(stall: Vector3, toward_lane: Vector3) -> Vector3:
	var closest := stall - toward_lane * 3.2
	var nearest := INF
	for edge in _service_edges:
		for i in range(edge.size() - 1):
			var point := Geometry3D.get_closest_point_to_segment(stall, edge[i], edge[i + 1])
			if (stall - point).dot(toward_lane) <= 0.0:
				continue
			var distance := stall.distance_squared_to(point)
			if distance < nearest:
				closest = point
				nearest = distance
	return closest

func _build_station(number: int, canopy: String) -> void:
	for x in [-2.30, 2.30]:
		for z in [-1.12, 1.12]:
			_box("frame", Vector3(x, 0.025, z), Vector3(0.20, 0.05, 0.20))
			_beam("steel", Vector3(x, 0.05, z), Vector3(x, 2.30, z), 0.055)
		_box(canopy, Vector3(x, 2.29, 0), Vector3(0.07, 0.23, 2.42))
		_beam(canopy, Vector3(x, 2.40, -1.20), Vector3(x, 2.76, 0), 0.08)
		_beam(canopy, Vector3(x, 2.76, 0), Vector3(x, 2.40, 1.20), 0.08)
	# Two sloped fabric panels and matching valances.
	for side in [-1.0, 1.0]:
		_box("ivory", Vector3(0, 2.58, side * 0.60), Vector3(4.82, 0.055, 1.29),
			Basis(Vector3.RIGHT, side * atan2(0.36, 1.20)))
		_box(canopy, Vector3(0, 2.29, side * 1.23), Vector3(4.79, 0.22, 0.07))
	_box("frame", Vector3(0, 1.02, 0.34), Vector3(2.16, 0.10, 0.64))
	for x in [-0.88, 0.88]:
		_box("steel", Vector3(x, 0.51, 0.34), Vector3(0.07, 1.02, 0.47))
		_box("frame", Vector3(x * 0.65, 1.30, 0.46), Vector3(0.54, 0.41, 0.37))
		_box("screen", Vector3(x * 0.65, 1.30, 0.651), Vector3(0.46, 0.31, 0.02))
	_box(canopy, Vector3(1.70, 0.48, -0.37), Vector3(0.76, 0.75, 0.57))
	_box("frame", Vector3(1.70, 0.88, -0.37), Vector3(0.83, 0.07, 0.62))
	for y in [0.35, 0.53, 0.71]:
		_box("steel", Vector3(1.70, y, -0.073), Vector3(0.57, 0.025, 0.025))
	for x in [1.43, 1.97]:
		_box("frame", Vector3(x, 0.08, -0.37), Vector3(0.15, 0.16, 0.48))
	var board := Label3D.new()
	board.name = "PitBoard%02d" % number
	board.text = str(number)
	board.font_size = 56
	board.pixel_size = 0.0035
	board.outline_size = 3
	board.transform = _placement * Transform3D(Basis.IDENTITY, Vector3(0, 2.30, 1.271))
	add_child(board)
