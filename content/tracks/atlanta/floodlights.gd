@tool
extends "res://content/tracks/texas/floodlights.gd"
## Visible lamp banks plus spaced light sources for the road and pit lane.
const BEAM_ANGLE := 57.0
const CIRCUIT_RANGE := 62.0
const PIT_RANGE := 42.0

var _lamp_faces: StandardMaterial3D
var _lights: Array[SpotLight3D] = []
var _sources: Array[Dictionary] = []

func _ready() -> void:
	pass

func prepare_lighting(data: Dictionary) -> void:
	for strip in data.strips:
		if strip.name == "RacingSurface":
			_build_light_row(strip.rows, false, 48.0)
		elif strip.name == "PitRoad":
			_build_light_row(strip.rows, true, 32.0)

func build(data: Dictionary, track: Node3D) -> void:
	for pair in [["GroundPoles","697579",.6],["RoofBrackets","697579",.6],["LampHousings","8c9698",.5],["LampFaces","d5dad4",.05],["ConcreteBases","999b91",.0],["ReflectorBoxes","303b42",.45]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.metallic = pair[2]
		material.roughness = .55
		if pair[0] == "LampFaces":
			_lamp_faces = material
			_lamp_faces.emission_enabled = true
			_lamp_faces.emission = Color("fff1d2")
			_lamp_faces.emission_energy_multiplier = 0.0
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
		elif strip.name == "InnerWall": _wall_reflectors(strip.rows)
	for source in _sources:
		if source.pit_road:
			_fixture(source.base, source.outward, source.head.y - source.base.y, "pit")
		if not Engine.is_editor_hint():
			_add_light(source)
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
				# Seat the footing in the raised shoulder without moving the lamps.
				if p.x >= 300.0:
					base.y = p.y-.12
				_fixture(base,outward,p.y+POLE_HEIGHT-base.y,"ground")
			next_mount += SPACING
		distance += segment
	for key in _builders:
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = _builders[key].commit()
		add_child(mesh)
	_builders.clear()

func _wall_reflectors(rows: Array) -> void:
	const SPACING_M := 13.5
	var remaining := SPACING_M * .5
	for i in range(rows.size()-1):
		# Top corners 2 and 3 are the infield and track edges respectively.
		var a := _v(rows[i][2])
		var b := _v(rows[i+1][2])
		var length_m := a.distance_to(b)
		while remaining < length_m:
			var t := remaining / length_m
			var back := a.lerp(b,t)
			var front := _v(rows[i][3]).lerp(_v(rows[i+1][3]),t)
			var facing := (front-back).normalized()
			var pose := Transform3D(Basis(Vector3.UP.cross(facing),Vector3.UP,facing),back-facing*.24)
			_box("GroundPoles",pose,Vector3(0,-.52,0),Vector3(.12,1.66,.12))
			_box("ReflectorBoxes",pose,Vector3(0,.77,-.06),Vector3(.94,1.0,.24))
			for side in [-1,1]:
				_box("ReflectorBoxes",pose,Vector3(.42*side,.77,.13),Vector3(.10,1,.14))
				_box("ReflectorBoxes",pose,Vector3(0,.77+.44*side,.13),Vector3(.74,.12,.14))
				_box("LampHousings",pose,Vector3(0,.77+.18*side,.075),Vector3(.68,.32,.03))
			_box("LampFaces",pose,Vector3(0,.77,.10),Vector3(.49,.12,.04))
			remaining += SPACING_M
		remaining -= length_m

func set_intensity(intensity: float) -> void:
	_lamp_faces.emission_energy_multiplier = 1.6 * intensity
	for light in _lights:
		light.visible = intensity > 0.0
		light.light_energy = intensity * float(light.get_meta("full_energy"))

func surface_light(point: Vector3) -> float:
	# Precompute the beam coverage on long strips so distant sections stay
	# lit even when Compatibility runs out of active positional lights.
	var energy := 0.0
	for source in _sources:
		var offset: Vector3 = point - source.head
		var distance_squared := offset.length_squared()
		if distance_squared >= source.range_squared:
			continue
		var distance := sqrt(distance_squared)
		var beam := smoothstep(0.50, 0.91, offset.dot(source.direction) / distance)
		energy += beam * (1.0 - smoothstep(12.0, source.reach, distance))
	return minf(1.0, energy)

func _build_light_row(rows: Array, pit_road: bool, spacing: float) -> void:
	var distance := 0.0
	var next_light := spacing * 0.5
	for i in range(rows.size() - 1):
		var edge := -1 if pit_road else 0
		var opposite := 0 if pit_road else -1
		var a := _v(rows[i][edge])
		var b := _v(rows[i + 1][edge])
		var segment := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		if distance + segment >= next_light:
			var fraction := (next_light - distance) / segment
			var border := a.lerp(b, fraction)
			var other := _v(rows[i][opposite]).lerp(_v(rows[i + 1][opposite]), fraction)
			var outward := ((border - other) * Vector3(1, 0, 1)).normalized()
			var base := border + outward * (2.5 if pit_road else 5.0)
			var height := 13.0 if pit_road else 24.0
			var head := base + Vector3.UP * height
			var reach := PIT_RANGE if pit_road else CIRCUIT_RANGE
			_sources.append({
				"base": base, "head": head, "outward": outward,
				"direction": (border.lerp(other, 0.60) - head).normalized(),
				"pit_road": pit_road, "reach": reach, "range_squared": reach * reach
			})
			next_light += spacing
		distance += segment

func _add_light(source: Dictionary) -> void:
	var light := SpotLight3D.new()
	light.light_color = Color("fff0d6")
	light.light_energy = 0.0
	light.visible = false
	light.spot_range = source.reach
	light.spot_angle = BEAM_ANGLE
	light.spot_angle_attenuation = 0.7
	light.spot_attenuation = 0.9
	light.set_meta("full_energy", 3.6 if source.pit_road else 5.0)
	add_child(light)
	light.position = source.head
	light.look_at(to_global(source.head + source.direction))
	_lights.append(light)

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
