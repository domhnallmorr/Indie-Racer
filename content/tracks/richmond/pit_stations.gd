@tool
extends "res://content/tracks/mile_oval/pit_station/pit_stations.gd"
## Team stations follow the local angle of the imported paddock wall.

var _task_lamp_material := StandardMaterial3D.new()

func _ready() -> void:
	pass

func build(boxes: Array) -> void:
	_task_lamp_material.albedo_color = Color("d8d1bd")
	_task_lamp_material.emission_enabled = true
	_task_lamp_material.emission = Color("fbdfa7")
	_task_lamp_material.emission_energy_multiplier = 0.0
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(1.0,0.045,0.092)
	lamp_mesh.material = _task_lamp_material
	for index in range(boxes.size()):
		var box: Dictionary = boxes[index]
		var station := Station.new()
		station.name = "PitStation%02d" % (index+1)
		station.station_index = index
		station.team_colour = Color(PALETTE[index%PALETTE.size()])
		var point: Array = box.canopy_position
		station.position = Vector3(point[0],point[1],point[2])
		station.rotation.y = deg_to_rad(box.canopy_heading_deg)
		station.set_meta("pit_box_id",box.id)
		station.set_meta("painted_box_number",index+1)
		add_child(station)
		stations.append(station)
		var light_fixture := MeshInstance3D.new()
		light_fixture.mesh = lamp_mesh
		light_fixture.position = Vector3(0,2.42,0.26)
		station.add_child(light_fixture)
		var number := Label3D.new()
		number.text = "%02d" % (index+1)
		number.position = Vector3(0,2.37,1.73)
		number.font_size = 56
		number.pixel_size = 0.0045
		number.outline_size = 3
		station.add_child(number)

func set_race_light(intensity: float) -> void:
	_task_lamp_material.emission_energy_multiplier = intensity*0.85
