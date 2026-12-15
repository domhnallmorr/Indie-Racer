@tool
extends "res://content/tracks/kansas/pit_stations.gd"
## Nashville's stalls run along Z, so match their equipment by the assigned box ID.

func _wall_transform(box: Vector3, walls: Array) -> Transform3D:
	var frame := super(box, walls)
	# The pit-zone polygon flares past the wall at the two end stalls.
	frame.origin -= frame.basis.z * 0.35
	return frame

func match_assigned_cars(cars: Array, _pit_boxes: Array) -> void:
	var stations_by_box := {}
	for station in stations:
		stations_by_box[station.get_meta("pit_box_id")] = station
	for car in cars:
		var station: Node3D = stations_by_box.get(car.player_state.assigned_pit_box_id)
		if station != null:
			var entry: Dictionary = car.get_meta("roster_entry", {})
			station.set_team_colour(Color.html(entry.get("colour", "#ab2431")))
