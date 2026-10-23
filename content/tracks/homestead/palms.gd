@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Geometry fronds remain legible from both the oval and aerial cameras.
func build(data: Dictionary) -> void:
	_material("trunks","8d8065")
	_material("trunk_rings","6c6453")
	_material("fronds","45653a",true)
	_material("sunlit_fronds","6e813f",true)
	var wall: Array = []
	for strip in data.strips:
		if strip.name == "OuterWall": wall = strip.rows
	var rng := RandomNumberGenerator.new()
	rng.seed = 31895
	var last := Vector3(10000,0,10000)
	var count := 0
	for row in wall:
		var p := Vector3(row[0][0],0,row[0][2])
		if p.z > -170 or absf(p.x) > 380: continue
		if p.distance_to(last) < 12.5: continue
		var outer := (Vector3(row[0][0],0,row[0][2])-Vector3(row[1][0],0,row[1][2])).normalized()
		_tree(p+outer*rng.randf_range(15,20),rng)
		if count % 3 == 0: _tree(p+outer*34+Vector3(5,0,0),rng)
		last = p
		count += 1
	set_meta("tree_count",count+ceili(count/3.0))
	_finish()

func _tree(origin: Vector3, rng: RandomNumberGenerator) -> void:
	var height := rng.randf_range(10.5,16.0)
	var lean := Vector3(rng.randf_range(-1.8,1.8),0,rng.randf_range(-1,1))
	var crown := origin+Vector3.UP*height+lean
	# Tapered, slightly bowed trunks with restrained growth rings.
	for segment in range(12):
		var t0 := segment/12.0
		var t1 := (segment+1)/12.0
		var a := origin+Vector3.UP*height*t0+lean*t0*t0
		var b := origin+Vector3.UP*height*t1+lean*t1*t1
		_beam("trunks",a,b,lerpf(.48,.22,t0))
		_beam("trunk_rings",a,a+(b-a)*.055,lerpf(.5,.24,t0))
	for frond in range(13):
		var angle := frond*TAU/13+rng.randf_range(-.15,.15)
		var radial := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-sin(angle),0,cos(angle))
		var length := rng.randf_range(4.3,6.1)
		var key := "sunlit_fronds" if frond%3 == 0 else "fronds"
		var builder := _surface(key)
		for segment in range(8):
			var t0 := segment/8.0
			var t1 := (segment+1)/8.0
			var a := crown+radial*length*t0+Vector3.UP*(sin(t0*PI)*1.6-t0*t0*1.8)
			var b := crown+radial*length*t1+Vector3.UP*(sin(t1*PI)*1.6-t1*t1*1.8)
			var wa := sin(t0*PI)*.68
			var wb := sin(t1*PI)*.68
			# Serrated edges and a raised midrib give each frond a folded profile.
			for sign in [-1.0,1.0]:
				var edge_a: Vector3 = a+side*wa*sign-Vector3.UP*.14
				var edge_b: Vector3 = b+side*wb*sign-Vector3.UP*.14
				for p in [a,b,edge_a,edge_a,b,edge_b]:
					builder.set_normal((Vector3.UP+side*sign*.3).normalized())
					builder.add_vertex(p)
				var tip: Vector3 = a.lerp(b,.5)+side*(wa+wb)*.63*sign-Vector3.UP*.25
				for p in [edge_a,edge_b,tip]:
					builder.set_normal(Vector3.UP)
					builder.add_vertex(p)
