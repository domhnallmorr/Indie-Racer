@tool
extends "res://content/tracks/mile_oval/pit_station/pit_stations.gd"
## Team workstations and spare slicks behind the infield edge of pit road.
const INFIELD_OFFSET := 7.6
const STACKS_PER_BOX := 2
const TYRES_PER_STACK := 3

func _ready() -> void:
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/session.json"))
	var boxes: Array = session.pit_boxes
	var tyre := TorusMesh.new()
	tyre.inner_radius = .18
	tyre.outer_radius = .36
	tyre.rings = 20
	tyre.ring_segments = 10
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("191b1d")
	rubber.roughness = .96
	tyre.material = rubber
	var tyres := MultiMesh.new()
	tyres.transform_format = MultiMesh.TRANSFORM_3D
	tyres.mesh = tyre
	tyres.instance_count = boxes.size()*STACKS_PER_BOX*TYRES_PER_STACK
	var tyre_index := 0
	for index in range(boxes.size()):
		var box: Dictionary = boxes[index]
		var box_basis := Basis(Vector3.UP,deg_to_rad(float(box.heading_deg)))
		var forward := -box_basis.z
		var inward := -box_basis.x
		var station := Station.new()
		station.name = "PitStation%02d"%(index+1)
		station.station_index = index
		station.team_colour = Color(PALETTE[index%PALETTE.size()])
		station.position = Vector3(box.position[0],box.position[1]-.025,box.position[2])+inward*INFIELD_OFFSET
		station.basis = Basis(forward,Vector3.UP,forward.cross(Vector3.UP))
		station.set_meta("pit_box_id",box.id)
		station.set_meta("painted_box_number",index+1)
		add_child(station)
		stations.append(station)
		# A level equipment pad meets the sloping infield underneath each canopy.
		var pad := MeshInstance3D.new()
		pad.name = "EquipmentPad%02d"%(index+1)
		var pad_mesh := BoxMesh.new()
		pad_mesh.size = Vector3(8.7,.6,4.4)
		pad.mesh = pad_mesh
		pad.transform = station.transform
		pad.position.y -= .3
		var concrete := ShaderMaterial.new()
		concrete.shader = preload("res://content/tracks/phoenix/white_concrete.gdshader")
		pad.material_override = concrete
		add_child(pad)
		if not Engine.is_editor_hint(): pad.create_trimesh_collision()
		for stack in range(STACKS_PER_BOX):
			for level in range(TYRES_PER_STACK):
				var at := station.position+forward*3.8+inward*(-.5+stack)
				at.y += .14+level*.28
				tyres.set_instance_transform(tyre_index,Transform3D(Basis.from_scale(Vector3(1,1.55,1)),at))
				tyre_index += 1
	var stacks := MultiMeshInstance3D.new()
	stacks.name = "TyreStacks"
	stacks.multimesh = tyres
	stacks.set_meta("stack_count",boxes.size()*STACKS_PER_BOX)
	add_child(stacks)
