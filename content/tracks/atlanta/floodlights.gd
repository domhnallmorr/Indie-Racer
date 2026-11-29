@tool
extends "res://content/tracks/texas/floodlights.gd"
## Same daytime fixtures as Texas, mounted on Atlanta's actual scenery.
func _ready() -> void:
	pass

func build(data: Dictionary, track: Node3D) -> void:
	for pair in [["GroundPoles","697579",.6],["RoofBrackets","697579",.6],["LampHousings","8c9698",.5],["LampFaces","d5dad4",.05],["ConcreteBases","999b91",.0]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.metallic = pair[2]
		material.roughness = .55
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(material)
		_builders[pair[0]] = builder
	for path in ["MainGrandstand","MainGrandstand/TurnFourSuites","TurnThreeGrandstand"]:
		var stand = track.get_node(path)
		for frame in stand.floodlight_mounts:
			_fixture(frame.origin,frame.basis.z,2.4,"roof")
	var bank = track.get_node("MainGrandstand/FrontstretchGrassBank")
	for i in range(7,90,15):
		_fixture(bank.floodlight_points[i],bank.outward_vectors[i],POLE_HEIGHT,"bank")
	var wall: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall": wall = strip.rows
	var distance := 0.0
	var next_mount := 15.0
	for i in range(wall.size()-1):
		var a := _v(wall[i][0])
		var b := _v(wall[i+1][0])
		var segment := Vector2(b.x-a.x,b.z-a.z).length()
		while next_mount < distance+segment:
			var blend := (next_mount-distance)/segment
			var p := a.lerp(b,blend)
			var inner := _v(wall[i][1]).lerp(_v(wall[i+1][1]),blend)
			var outward := ((p-inner)*Vector3(1,0,1)).normalized()
			var covered := (p.z>50 and p.x<252) or (p.x < -258 and p.z<10)
			for bank_point in bank.wall_points:
				if Vector2(p.x-bank_point.x,p.z-bank_point.z).length()<3: covered = true
			if not covered:
				var base := p+outward*3
				base.y = -.16
				_fixture(base,outward,p.y+POLE_HEIGHT-base.y,"ground")
			next_mount += SPACING
		distance += segment
	for key in _builders:
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = _builders[key].commit()
		add_child(mesh)
	_builders.clear()

func _fixture(base: Vector3, outward: Vector3, height: float, kind: String) -> void:
	var on_roof := kind == "roof"
	var head := base+Vector3.UP*height
	var steel_key := "RoofBrackets" if on_roof else "GroundPoles"
	if on_roof:
		_box(steel_key,Transform3D.IDENTITY,base+Vector3.UP*.08,Vector3(.8,.16,.8))
		_pole(steel_key,base,head,.10,.075)
	else:
		_box("ConcreteBases",Transform3D.IDENTITY,base+Vector3.UP*.35,Vector3(.75,.7,.75))
		_pole(steel_key,base+Vector3.UP*.5,head,.19,.09)
	var pose := Transform3D(Basis(Vector3.UP.cross(outward),Vector3.UP,outward),head)
	_box(steel_key,pose,Vector3.ZERO,Vector3(6.3,.15,.15))
	for side in [-1,1]:
		_pole(steel_key,head-Vector3.UP*.8,pose*Vector3(side*1.8,0,0),.035,.035)
	for lamp in range(6):
		var local := Vector3(-2.5+lamp,.1,-.16)
		var direction := Vector3(0,-.42,-.9075).normalized()
		var lamp_pose := pose*Transform3D(Basis(Quaternion(Vector3.UP,direction)),local)
		var housing := CylinderMesh.new()
		housing.top_radius = .38
		housing.bottom_radius = .21
		housing.height = .38
		housing.radial_segments = 12
		_append("LampHousings",housing,lamp_pose)
		var lens := CylinderMesh.new()
		lens.top_radius = .34
		lens.bottom_radius = .34
		lens.height = .025
		lens.radial_segments = 12
		_append("LampFaces",lens,lamp_pose*Transform3D(Basis.IDENTITY,Vector3(0,.205,0)))
	mounts.append({"kind":kind,"roof":on_roof,"base":base,"head":head})
