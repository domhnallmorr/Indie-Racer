@tool
extends "res://content/tracks/mile_oval/pit_station/pit_stations.gd"
## Team workstations and spare slicks behind the infield edge of pit road.
const INFIELD_OFFSET := 8.5
const STACKS_PER_BOX := 2
const TYRES_PER_STACK := 3
const APRON_WALL_EDGE := 3.9625
const APRON_STAND_EDGE := -6.5125
const TERRACE_END_MARGIN := 2.0
const WALKWAY_OVERLAP := .75
const APRON_Y := -.18

func _ready() -> void:
	var session: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/session.json"))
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
		station.position = Vector3(box.position[0],-.19,box.position[2])+inward*INFIELD_OFFSET
		station.basis = Basis(forward,Vector3.UP,forward.cross(Vector3.UP))
		station.set_meta("pit_box_id",box.id)
		station.set_meta("painted_box_number",index+1)
		add_child(station)
		stations.append(station)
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

func build_workstation_apron(pit_entry: Vector3,terrace: Node3D,walkway_edge: Vector3) -> void:
	var first := stations.front() as Node3D
	var last := stations.back() as Node3D
	var frame := Transform3D(first.basis,Vector3(first.position.x,APRON_Y,first.position.z))
	var inverse := frame.affine_inverse()
	var run := (inverse*last.position).x
	var south_end := run+run/(stations.size()-1)*.5
	var entry_end := (inverse*pit_entry).x
	var terrace_center := (inverse*terrace.position).x
	var terrace_half_length := (float(terrace.get_meta("end_distance_m"))-float(terrace.get_meta("start_distance_m")))*.5
	var north_terrace := terrace_center-terrace_half_length-TERRACE_END_MARGIN
	var south_terrace := terrace_center+terrace_half_length+TERRACE_END_MARGIN
	var rear := (inverse*walkway_edge).z-WALKWAY_OVERLAP
	# One surface keeps the concrete joints continuous through both extensions.
	var outline := PackedVector2Array([
		Vector2(entry_end,APRON_WALL_EDGE),Vector2(south_end,APRON_WALL_EDGE),
		Vector2(south_end,APRON_STAND_EDGE),Vector2(south_terrace,APRON_STAND_EDGE),
		Vector2(south_terrace,rear),Vector2(north_terrace,rear),
		Vector2(north_terrace,APRON_STAND_EDGE),Vector2(entry_end,APRON_STAND_EDGE),
	])
	var concrete := ShaderMaterial.new()
	concrete.shader = preload("res://content/tracks/indianapolis/asphalt.gdshader")
	concrete.set_shader_parameter("asphalt_tone",Color("959188"))
	concrete.set_shader_parameter("concrete_panel_m",5.2)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(concrete)
	for index in Geometry2D.triangulate_polygon(outline):
		var point := outline[index]
		surface.set_normal(Vector3.UP)
		surface.add_vertex(Vector3(point.x,0,point.y))
	var apron := MeshInstance3D.new()
	apron.name = "WorkstationApron"
	apron.mesh = surface.commit()
	apron.transform = frame
	apron.set_meta("footprint",outline)
	add_child(apron)
