@tool
extends "res://content/tracks/mile_oval/pit_station/pit_stations.gd"
## Fit the shared timing stands to Kansas's imported pit wall.

# The shared roof reaches 1.8 m toward pit road.
const WALL_SETBACK_M := 2.4

func _ready() -> void:
	pass

func build(boxes: Array, strips: Array) -> void:
	var walls: Array = []
	for strip in strips:
		if str(strip.name).begins_with("PitWall_"):
			walls.append(strip.rows)
	if walls.is_empty():
		return
	for index in range(boxes.size()):
		var box: Dictionary = boxes[index]
		var station := Station.new()
		station.name = "PitStation%02d" % (index + 1)
		station.station_index = index
		station.team_colour = Color(PALETTE[index % PALETTE.size()])
		station.transform = _wall_transform(Vector3(box.position[0], box.position[1], box.position[2]), walls)
		station.set_meta("pit_box_id", box.id)
		station.set_meta("painted_box_number", index + 1)
		add_child(station)
		stations.append(station)

func _wall_transform(box: Vector3, walls: Array) -> Transform3D:
	var target := Vector3(box.x, 0.0, box.z)
	var nearest := INF
	var frame := Transform3D.IDENTITY
	for rows in walls:
		for i in range(rows.size() - 1):
			# Column 3 is the foot of the wall on the infield side.
			var a := Vector3(rows[i][3][0], 0.0, rows[i][3][2])
			var b := Vector3(rows[i + 1][3][0], 0.0, rows[i + 1][3][2])
			var edge := b - a
			if edge.is_zero_approx():
				continue
			var t := clampf((target - a).dot(edge) / edge.length_squared(), 0.0, 1.0)
			var foot := a + edge * t
			var distance := foot.distance_squared_to(target)
			if distance >= nearest:
				continue
			nearest = distance
			var toward_lane := edge.normalized().cross(Vector3.UP)
			if toward_lane.dot(target - foot) < 0.0:
				toward_lane = -toward_lane
			foot.y = lerpf(rows[i][3][1], rows[i + 1][3][1], t)
			frame = Transform3D(Basis(Vector3.UP.cross(toward_lane), Vector3.UP, toward_lane),
				foot - toward_lane * WALL_SETBACK_M)
	return frame
