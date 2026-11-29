@tool
extends "res://content/tracks/mile_oval/pit_station/pit_stations.gd"
## Shared team canopies and equipment behind Atlanta's straight pit wall.
func _ready() -> void:
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/session.json"))
	for index in range(session.pit_boxes.size()):
		var box: Dictionary = session.pit_boxes[index]
		var station := Station.new()
		station.name = "PitStation%02d" % (index+1)
		station.station_index = index
		station.team_colour = Color(PALETTE[index%PALETTE.size()])
		# Stall is 4.8 m infield of the guide; wall is at 7–7.5 m.
		# Canopy's road-facing edge stays .7 m behind the wall.
		station.position = Vector3(box.position[0],-.19,float(box.position[2])-5.2)
		station.set_meta("pit_box_id",box.id)
		station.set_meta("painted_box_number",index+1)
		add_child(station)
		stations.append(station)
