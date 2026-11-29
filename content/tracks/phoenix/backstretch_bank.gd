@tool
extends "res://content/tracks/phoenix/front_grandstands.gd"
## User-marked dogleg-to-Turn-3 bank with five small temporary wooden bleachers.
## Historical type is documented; placement and dimensions are approximations.
const BANK_START := 760.0
const BANK_END := 1170.0
const CREST_HEIGHT := 8.0
const STAND_STATIONS := [938.0, 984.0, 1030.0, 1076.0, 1122.0]
const STAND_LENGTH := 36.0
const SEAT_ROWS := 12

func build(_data: Dictionary) -> void:
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/banking.json"))
	var samples: Array = banking.samples
	for entry in [["deck", "a99c80"], ["bench", "c9b99a"], ["steel", "646965"], ["footing", "999488"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(entry[1])
		material.roughness = .95
		_materials[entry[0]] = material
	_build_earth(samples)
	for index in range(STAND_STATIONS.size()):
		var sample := _cross_section(samples, STAND_STATIONS[index])
		var outward: Vector3 = sample.outward
		var origin: Vector3 = sample.outer + outward * 21.0
		origin.y = CREST_HEIGHT
		_placement = Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), origin)
		_small_stand()
		var stand := Node3D.new()
		stand.name = "OpenGrandstand%d" % (index+1)
		stand.set_meta("station_m", STAND_STATIONS[index])
		stand.set_meta("rows", SEAT_ROWS)
		stand.set_meta("length_m", STAND_LENGTH)
		add_child(stand)
		for key in _groups:
			var instance := MeshInstance3D.new()
			instance.name = str(key).capitalize()
			instance.mesh = _groups[key].commit()
			instance.material_override = _materials[key]
			stand.add_child(instance)
		_groups.clear()

func _small_stand() -> void:
	var length := STAND_LENGTH
	var bay_width := length / 4.0
	for row in range(SEAT_ROWS):
		var z := row * 1.05
		var y := .65 + row * .46
		# Solid treads and risers prevent see-through seating from the circuit.
		_box("deck", Vector3(0,y,z),Vector3(length,.14,1.05))
		_box("deck", Vector3(0,y-.23,z-.5),Vector3(length,.46,.10))
		for bay in range(4):
			var x := -length/2+(bay+.5)*bay_width
			_box("bench",Vector3(x,y+.42,z+.12),Vector3(bay_width-1.3,.12,.42))
			_box("deck",Vector3(x-bay_width/2+.55,y-.23,z-.3),Vector3(1.05,.13,.5))
	for bay in range(5):
		var x := -length/2+bay*bay_width
		_bar(Vector3(x,.2,-.5),Vector3(x,5.7,11.8),.16)
		for z in [0.0,5.5,11.8]:
			var y: float = .65+z*.438
			_box("footing",Vector3(x,.04,z),Vector3(.6,.16,.6))
			_bar(Vector3(x,.08,z),Vector3(x,y,z),.14)
		if bay<4:
			_bar(Vector3(x,.15,11.8),Vector3(x+bay_width,5.8,11.8),.10)
			_bar(Vector3(x,5.8,11.8),Vector3(x+bay_width,.15,11.8),.10)
		if bay>0 and bay<4:
			_rail(Vector3(x+.5,.65,0),Vector3(x+.5,5.71,11.55))
	_box("deck",Vector3(0,5.71,12.3),Vector3(length,.16,1.5))
	_rail(Vector3(-length/2,5.8,13),Vector3(length/2,5.8,13))
	_rail(Vector3(-length/2,.7,-.5),Vector3(length/2,.7,-.5))
	for side in [-1.0,1.0]:
		var x: float = side*(length/2+1.0)
		# Separate end stairs connect the flat bank crest to the rear walkway.
		for step in range(27):
			_box("deck",Vector3(x,.21+step*.2115,step*.48),Vector3(1.8,.12,.48))
		_rail(Vector3(x+side*.8,.21,0),Vector3(x+side*.8,5.71,12.48))
		_rail(Vector3(side*length/2,.7,0),Vector3(side*length/2,5.8,12.5))

func _build_earth(samples: Array) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for station in range(int(BANK_START),int(BANK_END)+1,2):
		var sample := _cross_section(samples,float(station))
		var taper := _ease((station-BANK_START)/45.0)*_ease((BANK_END-station)/25.0)
		var row: Array[Vector3] = []
		for distance in range(3,64):
			var p: Vector3 = sample.outer + sample.outward*float(distance)
			# Broad level crest supports the stands; both toes fade into the desert.
			var profile := _ease((distance-3.0)/15.0)*(1.0-_ease((distance-38.0)/25.0))
			var roughness := .28*sin(station*.13+distance*.41)*sin(PI*profile)
			p.y = -.25+taper*((CREST_HEIGHT+.25)*profile+roughness)
			row.append(p)
		rows.append(row)
	for i in range(rows.size()-1):
		for j in range(rows[i].size()-1):
			for triangle in [[rows[i][j],rows[i+1][j],rows[i+1][j+1]],[rows[i][j],rows[i+1][j+1],rows[i][j+1]]]:
				if (triangle[1]-triangle[0]).cross(triangle[2]-triangle[0]).y>0: triangle.reverse()
				for p in triangle:
					surface.set_uv(Vector2(p.x,p.z))
					surface.add_vertex(p)
	surface.generate_normals()
	surface.generate_tangents()
	var earth := MeshInstance3D.new()
	earth.name = "TaperedEarthBank"
	earth.mesh = surface.commit()
	earth.material_override = preload("res://content/tracks/phoenix/earth_bank.tres")
	add_child(earth)
	preload("res://content/tracks/phoenix/bank_scenery.gd").populate(earth, rows, rows.size() - 9, 1.0, 1030)

func _cross_section(samples: Array, station: float) -> Dictionary:
	for i in range(samples.size()-1):
		if float(samples[i+1].distance_m)>=station:
			var t := inverse_lerp(float(samples[i].distance_m),float(samples[i+1].distance_m),station)
			var outer := _v(samples[i].outer).lerp(_v(samples[i+1].outer),t)
			var inner := _v(samples[i].inner).lerp(_v(samples[i+1].inner),t)
			var outward := outer-inner
			outward.y=0
			return {"outer":outer,"outward":outward.normalized()}
	return {}

func _ease(t: float) -> float:
	t=clampf(t,0,1)
	return t*t*t*(10+t*(-15+6*t))
