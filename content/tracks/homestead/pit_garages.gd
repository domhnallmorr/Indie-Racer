@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Photo-based pit-front garage terraces. Dimensions are authored approximations.
func build() -> void:
	position = Vector3(-15.19039,.25,152)
	rotation_degrees.y = .73799
	for entry in [["concrete","b8b7aa"],["cream","e0ddc9"],["teal","769a91"],
			["interior","555e5c"],["steel","a5afaa"],["seats","284e46"],
			["fabric","f1f0e5"],["door","8c9c94"]]:
		_material(entry[0],entry[1],true)
	# Leave the central Victory Lane plaza and glass building unobstructed.
	for span in [Vector2(-210,-51),Vector2(43,225)]:
		_wing(span.x,span.y)
	_finish()
	set_meta("reference_features","open garage bays, three rooftop seat rows, white temporary canopies")

func _wing(first: float, last: float) -> void:
	var length := last-first
	var center := (first+last)*.5
	var bays := int(floor(length/7.5))
	var pitch := length/bays
	_box("concrete",Vector3(center,.10,0),Vector3(length,.20,11))
	_box("interior",Vector3(center,1.95,-5),Vector3(length,3.7,.25))
	_box("concrete",Vector3(center,3.95,0),Vector3(length+.5,.35,11.5))
	_box("cream",Vector3(center,3.75,5.65),Vector3(length+.5,.65,.25))
	_box("teal",Vector3(center,3.35,5.5),Vector3(length,.18,.35))
	for i in range(bays+1):
		var x := first+i*pitch
		_box("teal",Vector3(x,1.85,5.2),Vector3(.38,3.7,.48))
		_box("concrete",Vector3(x,1.85,-4.8),Vector3(.38,3.7,.48))
		if i == bays: continue
		# Shallow shutter housing over open bays; occasional closed service bay.
		_box("door",Vector3(x+pitch*.5,3.15,5.25),Vector3(pitch-.5,.35,.22))
		if i%7 == 3:
			_box("door",Vector3(x+pitch*.5,1.55,5.22),Vector3(pitch-.5,3.1,.12))
			for rib in range(1,15):
				_box("interior",Vector3(x+pitch*.5,rib*.20,5.29),Vector3(pitch-.5,.018,.025))
		else:
			_box("cream",Vector3(x+pitch*.5,1.45,-4.83),Vector3(pitch-1,2.7,.08))
	# Three shallow tiers facing pit road (+Z), with access aisles between bays.
	for row in range(3):
		var z := 3.5-row*1.1
		var deck := 4.18+row*.32
		_box("concrete",Vector3(center,4.07+row*.16,z),Vector3(length,.22+row*.32,1.1))
		for i in range(bays):
			for seat in range(10):
				var x := first+i*pitch+.7+seat*.55
				_box("seats",Vector3(x,deck+.43,z),Vector3(.46,.10,.44))
				_box("seats",Vector3(x,deck+.68,z-.23),Vector3(.46,.48,.07))
	_rail(Vector3(first,4.15,5.25),Vector3(last,4.15,5.25))
	_rail(Vector3(first,4.15,-4.9),Vector3(last,4.15,-4.9))
	for x in [first,last]:
		_rail(Vector3(x,4.15,-4.9),Vector3(x,4.15,5.25))
		for step in range(18):
			var h := (step+1)*4.15/18
			_box("concrete",Vector3(x+(-1.2 if x==first else 1.2),h*.5,7-step*.36),Vector3(2,h,.36))
		_beam("steel",Vector3(x,1,7),Vector3(x,5.2,.8),.05)
	# Repeating white tent roofs on slender temporary posts, open at all sides.
	var tents := ceili(length/15)
	var width := length/tents
	for i in range(tents):
		var left := first+i*width
		var right := left+width
		var a := Vector3(left,7.25,5.65)
		var b := Vector3(right,7.25,5.65)
		var c := Vector3(right,7.25,-4.8)
		var d := Vector3(left,7.25,-4.8)
		var peak := Vector3((left+right)*.5,8.5,.4)
		for edge in [[a,b],[b,c],[c,d],[d,a]]:
			_triangle("fabric",edge[0],edge[1],peak)
			_beam("steel",edge[0],edge[1],.06)
			_beam("steel",edge[0],peak,.045)
		for p in [a,d]: _beam("steel",Vector3(p.x,4.15,p.z),p,.07)
		_box("fabric",Vector3((left+right)*.5,7.10,5.65),Vector3(width,.30,.045))
		if i==tents-1:
			for p in [b,c]: _beam("steel",Vector3(p.x,4.15,p.z),p,.07)

func _triangle(key: String, a: Vector3, b: Vector3, c: Vector3) -> void:
	# Direct faces must not share append_from's indexed box surfaces.
	var face_key := key+"_faces"
	_materials[face_key] = _materials[key]
	var surface := _surface(face_key)
	var normal := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		surface.set_normal(normal)
		surface.add_vertex(p)
