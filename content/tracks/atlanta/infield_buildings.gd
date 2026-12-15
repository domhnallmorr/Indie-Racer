@tool
extends "res://content/tracks/texas/paddock.gd"
## Representative Atlanta garage blocks, media compound and race-week vehicles.
func _ready() -> void:
	_surface = _builder()
	for x in [-135.0,0.0,135.0]: _garage(Vector3(x,-.12,90))
	# Low media building at the front of the garage compound.
	_box(Vector3(-194,4,113),Vector3(38,8,44),"d5cbb8")
	_box(Vector3(-194,8.2,113),Vector3(40,.4,46),"a9aaa3")
	for z in [96.0,105.0,114.0,123.0,132.0]:
		_box(Vector3(-174.9,4.6,z),Vector3(.14,2.8,6.8),"344c55")
	# Victory Lane courtyard, low podium and checkerboard presentation wall.
	_box(Vector3(-194,.12,150),Vector3(32,.3,24),"626969")
	_box(Vector3(-194,.55,154),Vector3(16,.8,7),"d0ccbd")
	for row in range(3):
		for col in range(16):
			_box(Vector3(-209+col*2,1+row*1.1,161),Vector3(2,1.1,.3),"e5e4d9" if (row+col)%2==0 else "333a3b")
	for x in [-252.0,252.0]:
		_box(Vector3(x,2.1,-65),Vector3(15,4.4,23),"c2baa6")
		_box(Vector3(x,4.4,-65),Vector3(16,.3,24),"8c9493")
	var buildings := MeshInstance3D.new()
	buildings.name = "GarageAndMediaBuildings"
	buildings.mesh = _surface.commit()
	add_child(buildings)
	var factory = TRUCK.new()
	var truck_mesh: ArrayMesh = factory._make_truck()
	factory.free()
	var trucks: Array[Transform3D] = []
	for x in [-100.0,-35.0,35.0,100.0,170.0]:
		for z in [53.0,89.0,125.0]:
			trucks.append(Transform3D(Basis.IDENTITY,Vector3(x,-.12,z)))
	_batch("TeamTransporters",truck_mesh,trucks,true)
	var parking := camper_placements()
	for variant in range(3):
		_surface = _builder()
		_motorhome(variant)
		var poses: Array[Transform3D] = []
		for side in [-1.0,1.0]:
			for row in range(2):
				for slot in range(10):
					if slot%3 != variant: continue
					poses.append(Transform3D(Basis(Vector3.UP,PI*.5),Vector3(side*(310+row*22),-.18,-104+slot*22)))
		poses.append_array(parking[variant])
		_batch("TurnEndMotorhomes%d" % variant,_surface.commit(),poses,false)
	_surface = null

func camper_placements() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1981
	var parking := [[],[],[]]
	# Centre each motorhome in one five-metre bay, with its awning over the next.
	for block in [-145.0,145.0]:
		for row in range(3):
			for pair in range(11):
				if rng.randf() < .24: continue
				var facing := PI if rng.randf() < .5 else 0.0
				var x: float = block-52.0+pair*10.0-2.5*cos(facing)
				var z := -126.5+row*37.0+rng.randf_range(-.7,.7)
				parking[rng.randi_range(0,2)].append(Transform3D(Basis(Vector3.UP,facing),Vector3(x,-.13,z)))
	return parking

# The inherited vertex-colour builder is double-sided. Match Godot's clockwise
# front faces so roof lighting remains correct on the visible upper side.
func _triangle(a: Vector3,b: Vector3,c: Vector3,color: String) -> void:
	for p in [a,b,c]:
		_surface.set_color(Color(color).srgb_to_linear())
		_surface.set_normal((c-a).cross(b-a).normalized())
		_surface.add_vertex(p)
