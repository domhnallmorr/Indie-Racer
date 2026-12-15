@tool
extends Node3D
const Surfaces = preload("res://shared/materials/track/surfaces.gd")
## Surfaces and collisions share exactly the same imported sample geometry.
## Build visuals in the 3D editor too; physics is only needed during play.
var camera_positions: Array = []
var tv_cameras: RefCounted
var bank_focus := Vector3.ZERO
var pit_focus := Vector3.ZERO
var overview_distance := 1750.0
var _pit_paving := Surfaces.paving(Vector3(.145,.147,.142),false)

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/michigan/geometry.json"))
	camera_positions = data.cameras
	if not Engine.is_editor_hint():
		tv_cameras = preload("res://game/camera/configured_track_tv_cameras.gd").new("res://content/tracks/michigan/tv_cameras.json", data)
	bank_focus = _v(data.bank_focus)
	pit_focus = _v(data.pit_focus)
	for strip in data.strips:
		_build_strip(strip)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(10000,10000)
	ground.mesh = plane
	ground.position.y = -.2
	ground.material_override = Surfaces.turf(Color("47642e"), Color("7d854d"))
	add_child(ground)
	if not Engine.is_editor_hint():
		ground.create_trimesh_collision()

func _material(colour: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour)
	mat.roughness = .95
	return mat

func _build_strip(data: Dictionary) -> void:
	var rows: Array = data.rows
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	if data.name in ["RacingSurface","OuterWall","Apron","PitRoad","PitEntryApproach","PitEntryAccess","PitExitAccess","PitExitMerge"]:
		var material := _pit_paving
		match data.name:
			"RacingSurface": material = Surfaces.paving(Vector3(.130,.138,.146),true)
			"Apron": material = Surfaces.paving(Vector3(.176,.180,.170),false)
			"OuterWall": material = Surfaces.painted_wall(Color(data.colour))
		Surfaces.build_strip(builder,data,"michigan",material)
	else:
		var mat := _material(data.colour)
		if data.get("double_sided",false):
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		builder.set_material(mat)
		for i in range(rows.size()-1):
			for j in range(rows[i].size()-1):
				var a := _v(rows[i][j])
				var b := _v(rows[i+1][j])
				var c := _v(rows[i+1][j+1])
				var d := _v(rows[i][j+1])
				for p in [a,c,b,a,d,c]:
					builder.set_uv(Vector2(p.x,p.z))
					builder.add_vertex(p)
	builder.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = data.name
	instance.mesh = builder.commit()
	add_child(instance)
	if data.collision and not Engine.is_editor_hint():
		instance.create_trimesh_collision()
		if data.name == "RacingSurface":
			# This mesh contains only the road skin; barriers are separate bodies.
			# Vehicle contact handling can verify spurious lateral triangle-edge
			# normals against the walkable face before applying a wall impulse.
			instance.get_child(0).set_meta("drivable_surface",true)
		if data.get("double_sided",false):
			var shape: ConcavePolygonShape3D = instance.get_child(0).get_child(0).shape
			shape.backface_collision = true

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

