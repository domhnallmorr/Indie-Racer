@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Period-style sedans shared by the museum loop and the Tower Terrace lot.

func _parked_car(at: Vector3,heading: float,variant: int) -> void:
	var paint: String = ["silver","maroon","navy","sand","white"][variant]
	_placement = Transform3D(Basis(Vector3.UP,heading),at)
	_box(paint,Vector3(0,.64,0),Vector3(1.78,.57,4.55))
	_box("glass",Vector3(0,1.15,.09),Vector3(1.56,.48,1.48))
	_box("glass",Vector3(0,1.13,.98),Vector3(1.50,.085,.67),Basis(Vector3.RIGHT,.77))
	_box("glass",Vector3(0,1.13,-.83),Vector3(1.50,.085,.72),Basis(Vector3.RIGHT,-.58))
	_box(paint,Vector3(0,1.43,.10),Vector3(1.55,.12,1.44))
	_box("roof",Vector3(0,.50,2.27),Vector3(1.67,.24,.12))
	_box("roof",Vector3(0,.50,-2.27),Vector3(1.67,.24,.12))
	for side: float in [-1,1]:
		_box("white",Vector3(side*.58,.73,2.30),Vector3(.42,.13,.06))
		_box("red",Vector3(side*.60,.74,-2.30),Vector3(.38,.13,.06))
		for axle in [-1.40,1.40]:
			_cylinder("tyres",Vector3(side*.82,.33,axle),.33,.23,Basis(Vector3.FORWARD,PI*.5))
	_placement = Transform3D.IDENTITY

func _cylinder(key: String,at: Vector3,radius: float,height: float,orientation := Basis.IDENTITY) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24 if radius > .5 else 10
	mesh.rings = 0
	_surface(key).append_from(mesh,0,_placement*Transform3D(orientation,at))

func _person(at: Vector3,shirt: String) -> void:
	for side: float in [-1,1]:
		_box("tyres",at+Vector3(side*.16,.07,.035),Vector3(.17,.14,.29))
		_beam("frame",at+Vector3(side*.16,.07,0),at+Vector3(side*.1,.85,0),.155)
		_beam(shirt,at+Vector3(side*.22,1.32,0),at+Vector3(side*.3,.94,.18),.13)
		_box("skin",at+Vector3(side*.3,.91,.2),Vector3(.11,.15,.12))
	_box(shirt,at+Vector3(0,1.12,0),Vector3(.42,.64,.29))
	_box("white",at+Vector3(0,1.22,0),Vector3(.43,.066,.30))
	_cylinder("skin",at+Vector3(0,1.56,0),.135,.28)
	_cylinder("white",at+Vector3(0,1.7,.02),.17,.12)
	_box("white",at+Vector3(0,1.65,.18),Vector3(.26,.035,.16))
