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
	var samples: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/homestead/banking.json")).samples
	var start := float(data.pit_exit.turn_end_m)+30.0
	var end := float(data.pit_entry.start_m)-30.0
	var tree_positions: Array[Vector3] = []
	var tree_distances: Array[float] = []
	var count := 0
	var distance := start
	while distance <= end:
		var pose := wall_pose(wall,samples,distance)
		var p: Vector3 = pose.position+pose.outward*17.5
		p.y = -.2
		_tree(p,rng)
		tree_positions.append(p)
		tree_distances.append(distance)
		count += 1
		distance += 12.5
	set_meta("tree_count",count)
	set_meta("tree_positions",tree_positions)
	set_meta("tree_distances",tree_distances)
	set_meta("row_count",1)
	_finish()

static func wall_pose(wall: Array, samples: Array, distance: float) -> Dictionary:
	for i in range(1,samples.size()):
		if float(samples[i].distance_m) < distance: continue
		var t := (distance-float(samples[i-1].distance_m))/(float(samples[i].distance_m)-float(samples[i-1].distance_m))
		var a := Vector3(wall[i-1][1][0],0,wall[i-1][1][2])
		var b := Vector3(wall[i][1][0],0,wall[i][1][2])
		var outer_a := Vector3(wall[i-1][0][0],0,wall[i-1][0][2])
		var outer_b := Vector3(wall[i][0][0],0,wall[i][0][2])
		return {"position":a.lerp(b,t),"outward":(outer_a.lerp(outer_b,t)-a.lerp(b,t)).normalized()}
	return {}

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
