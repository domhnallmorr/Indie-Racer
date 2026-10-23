@tool
extends Node3D
## Photo/map approximation on the southward extension of the backstraight.
## No lettering. Dimensions are visual estimates, not surveyed measurements.
const PERIMETER_DISTANCE := 390.0
const HEIGHT := 52.0
var batches: Dictionary = {}
var perimeter_anchor := Vector3.ZERO

func _ready() -> void:
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/reference_paths.json"))
	var road: Array = []
	for strip in geometry.strips:
		if strip.name == "RacingSurface": road = strip.rows
	# The map's measurement begins near Turn 2 entry on the south perimeter.
	var index := int(round(float(reference.bank_turn_sections[1][0])/4023.36*(road.size()-1)))
	var outer := _v(road[index][0])
	var outward := outer-_v(road[index][-1])
	outward.y = 0
	perimeter_anchor = outer+outward.normalized()*.5
	var back_index := int(round((float(reference.bank_turn_sections[1][1])+float(reference.bank_turn_sections[2][0]))*.5/4023.36*(road.size()-1)))
	var south := _v(road[back_index][0])-_v(road[back_index+1][0])
	south.y = 0
	south = south.normalized()
	# Shift the anchor sideways onto the backstraight's outer-wall extension,
	# preserving the previous north/south setback beyond the south perimeter.
	var back_outward := _v(road[back_index][0])-_v(road[back_index][-1])
	back_outward.y = 0
	back_outward = back_outward.normalized()
	var back_wall := _v(road[back_index][0])+back_outward*.5
	perimeter_anchor += back_outward*(back_wall-perimeter_anchor).dot(back_outward)
	position = perimeter_anchor+south*PERIMETER_DISTANCE
	position.y = -.18
	for spec in [["Tank","c4c8b9"],["Steel","cdd1c7"],["Bracing","9ca99e"],["Footings","a2a497"],["Ladder","77857c"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(spec[1])
		material.roughness = .82
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(material)
		batches[spec[0]] = builder
	var tank := SphereMesh.new()
	tank.radius = 11.5
	tank.height = 15.0
	tank.radial_segments = 48
	tank.rings = 24
	_append("Tank",tank,Transform3D(Basis.IDENTITY,Vector3(0,44.5,0)))
	var bowl := CylinderMesh.new()
	bowl.top_radius = 9.0
	bowl.bottom_radius = 1.35
	bowl.height = 7.0
	bowl.radial_segments = 48
	_append("Tank",bowl,Transform3D(Basis.IDENTITY,Vector3(0,36.5,0)))
	_bar("Steel",Vector3(0,.2,0),Vector3(0,34,0),1.35,24)
	var ring_points: Array[Vector3] = []
	for i in range(8):
		var angle := TAU*i/8.0+PI/8
		var radial := Vector3(cos(angle),0,sin(angle))
		var foot := radial*11.6
		ring_points.append(foot)
		_bar("Footings",foot,foot+Vector3.UP*.55,.8,12)
		_bar("Steel",foot+Vector3.UP*.55,radial*10.9+Vector3.UP*45.4,.29,12)
	# Four braced stages, plus a support ring immediately below the tank.
	for level in range(4):
		var bottom := .65+level*9.0
		var top := bottom+9.0
		for i in range(8):
			var a := ring_points[i]
			var b := ring_points[(i+1)%8]
			var low_a := a*(1.0-.7/11.6*bottom/45.4)+Vector3.UP*bottom
			var low_b := b*(1.0-.7/11.6*bottom/45.4)+Vector3.UP*bottom
			var high_a := a*(1.0-.7/11.6*top/45.4)+Vector3.UP*top
			var high_b := b*(1.0-.7/11.6*top/45.4)+Vector3.UP*top
			_bar("Bracing",high_a,high_b,.105)
			_bar("Bracing",low_a,high_b,.055)
			_bar("Bracing",low_b,high_a,.055)
	# Small access ladder against the standpipe; visible only at closer range.
	for z in [-.28,.28]: _bar("Ladder",Vector3(1.5,.6,z),Vector3(1.5,34,z),.035)
	for rung in range(1,85):
		_bar("Ladder",Vector3(1.5,rung*.4,-.28),Vector3(1.5,rung*.4,.28),.025)
	for key in batches:
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = batches[key].commit()
		add_child(instance)
	batches.clear()

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func _append(material: String, mesh: Mesh, transform: Transform3D) -> void:
	var builder: SurfaceTool = batches[material]
	builder.append_from(mesh,0,transform)

func _bar(material: String, a: Vector3, b: Vector3, radius: float, segments := 8) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = segments
	_append(material,mesh,Transform3D(Basis(Quaternion(Vector3.UP,(b-a).normalized())),(a+b)*.5))
