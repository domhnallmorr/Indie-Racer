@tool
extends "res://content/tracks/mile_oval/pit_station/pit_stations.gd"
## Reuse the shared team stations; equipment stays behind the inner wall.
var outline_material: ShaderMaterial

func _ready() -> void:
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/session.json"))
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(session.pit_boxes.size()):
		var box: Dictionary = session.pit_boxes[index]
		var heading := deg_to_rad(float(box.heading_deg))
		var forward := -Basis(Vector3.UP,heading).z
		var inward := Vector3.UP.cross(forward).normalized()
		var center := Vector3(box.position[0],.25,box.position[2])
		var station := Station.new()
		station.name = "PitStation%02d" % (index+1)
		station.station_index = index
		station.team_colour = Color(PALETTE[index%PALETTE.size()])
		station.position = center+inward*9.75
		station.rotation.y = heading+PI*.5
		station.set_meta("pit_box_id",box.id)
		station.set_meta("painted_box_number",index+1)
		add_child(station)
		stations.append(station)
		# All 27 stall outlines share one paint mesh.
		for sign in [-1.0,1.0]:
			_quad(paint,center+inward*sign*2.4,forward*4.5,inward*.07)
			_quad(paint,center+forward*sign*4.5,inward*2.4,forward*.07)
	var markings := MeshInstance3D.new()
	markings.name = "StallOutlines"
	markings.mesh = paint.commit()
	markings.material_override = outline_material
	markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(markings)

func _quad(builder: SurfaceTool, center: Vector3, along: Vector3, across: Vector3) -> void:
	center.y += .022
	for p in [center-along-across,center+along+across,center+along-across,
			center-along-across,center-along+across,center+along+across]:
		builder.set_normal(Vector3.UP)
		builder.add_vertex(p)
