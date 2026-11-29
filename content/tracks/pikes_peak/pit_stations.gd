@tool
extends "res://content/tracks/mile_oval/pit_station/pit_stations.gd"
## One shared team canopy and equipment station for each painted service box.
func _ready() -> void:
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/pikes_peak/session.json"))
	for index in range(session.pit_boxes.size()):
		var box: Dictionary = session.pit_boxes[index]
		var station := Station.new()
		station.name = "PitStation%02d" % (index+1)
		station.station_index = index
		station.team_colour = Color(PALETTE[index%PALETTE.size()])
		# Roof extends 1.8 m towards the road; leave .55 m behind the wall.
		station.position = Vector3(box.position[0],.20,float(box.position[2])-6.2)
		station.set_meta("pit_box_id",box.id)
		station.set_meta("painted_box_number",index+1)
		add_child(station)
		stations.append(station)
