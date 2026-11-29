@tool
extends Node3D
## Large flags behind the single palm row, centered on the backstraight.
const Palms = preload("res://content/tracks/homestead/palms.gd")

func build(data: Dictionary) -> void:
	var wall: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall": wall = strip.rows
	var samples: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/banking.json")).samples
	var midpoint := (float(data.pit_exit.turn_end_m)+float(data.pit_entry.start_m))*.5
	for entry in [["American",midpoint-12,28.0,11.4,"united_states.svg"],["Florida",midpoint+12,26.0,9.0,"florida.svg"]]:
		var pose := Palms.wall_pose(wall,samples,float(entry[1]))
		var origin: Vector3 = pose.position+pose.outward*27.0
		origin.y = -.2
		var pole := Node3D.new()
		pole.name = str(entry[0])+"Flagpole"
		pole.position = origin
		pole.set_meta("lap_distance_m",float(entry[1]))
		add_child(pole)
		var height := float(entry[2])
		var metal := StandardMaterial3D.new()
		metal.albedo_color = Color("c4c9c8")
		metal.metallic = .7
		metal.roughness = .32
		var shaft := CylinderMesh.new()
		shaft.bottom_radius = .19
		shaft.top_radius = .095
		shaft.height = height
		shaft.radial_segments = 16
		var mast := MeshInstance3D.new()
		mast.name = "Mast"
		mast.mesh = shaft
		mast.material_override = metal
		mast.position.y = height*.5
		pole.add_child(mast)
		var finial := MeshInstance3D.new()
		finial.name = "Finial"
		var sphere := SphereMesh.new()
		sphere.radius = .22
		sphere.height = .44
		finial.mesh = sphere
		finial.position.y = height+.15
		var gold := StandardMaterial3D.new()
		gold.albedo_color = Color("d2ad57")
		gold.metallic = .7
		finial.material_override = gold
		pole.add_child(finial)
		var cloth := MeshInstance3D.new()
		cloth.name = "Flag"
		cloth.position = Vector3(.12,height-.6,0)
		cloth.mesh = _cloth_mesh(float(entry[3]),6.0)
		cloth.custom_aabb = AABB(Vector3(-.2,-6.5,-1.2),Vector3(float(entry[3])+.4,6.8,2.4))
		var material := ShaderMaterial.new()
		material.shader = preload("res://content/tracks/homestead/flags/cloth.gdshader")
		material.set_shader_parameter("flag_texture",load("res://content/tracks/homestead/flags/"+str(entry[4])))
		material.set_shader_parameter("phase",float(entry[1])*.1)
		cloth.material_override = material
		pole.add_child(cloth)
	set_meta("midpoint_m",midpoint)

func _cloth_mesh(width: float, height: float) -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(48):
		for y in range(24):
			var a := Vector2(x/48.0,y/24.0)
			var b := Vector2((x+1)/48.0,y/24.0)
			var c := Vector2((x+1)/48.0,(y+1)/24.0)
			var d := Vector2(x/48.0,(y+1)/24.0)
			for uv in [a,c,b,a,d,c]:
				builder.set_uv(uv)
				builder.set_normal(Vector3.BACK)
				builder.add_vertex(Vector3(uv.x*width,-uv.y*height,0))
	return builder.commit()
