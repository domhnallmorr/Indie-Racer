@tool
extends Node3D
## Plausible pedestrian bridge and earth bank, interpreted from the supplied
## ICR2 reference. Dimensions and access arrangements are authored estimates.
var _materials: Dictionary = {}
var _frame := Transform3D.IDENTITY
var _groups: Dictionary = {}

func build() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/banking.json"))
	var samples: Array = data.samples
	for entry in [["steel", "703c30"], ["blue", "102c59"], ["deck", "737a7d"], ["concrete", "aaa597"], ["rail", "9d9d92"]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(entry[1])
		mat.roughness = 0.85
		_materials[entry[0]] = mat
	var sample := _sample(samples, 1358.0)
	var outer := _v(sample.outer)
	var inward := _v(sample.inner) - outer
	inward.y = 0
	inward = inward.normalized()
	_frame = Transform3D(Basis(inward, Vector3.UP, inward.cross(Vector3.UP)), outer)
	# Deck underside is 7.7 m above the highest adjacent road edge. Supports
	# sit beyond the outside fence and behind the relocated inside barrier.
	_box("deck", Vector3(18, 8, 0), Vector3(66, 0.6, 3.8))
	for z in [-1.95, 1.95]:
		_box("blue", Vector3(18, 9.45, z), Vector3(66, 2.55, 0.18))
		_box("rail", Vector3(18, 10.78, z), Vector3(66.4, 0.12, 0.22))
		_box("steel", Vector3(18, 7.5, z), Vector3(66, 0.4, 0.25))
		for bay in range(11):
			var x := -15.0 + bay * 6.0
			_bar("steel", Vector3(x, 8.25, z * 0.9), Vector3(x + 6, 10.5, z * 0.9), 0.15)
	for x in [-13.0, 49.0]:
		_box("concrete", Vector3(x, -2.0, 0), Vector3(5.5, 4.0, 6.8))
		for z in [-2.3, 2.3]:
			_bar("steel", Vector3(x, -0.2, z), Vector3(x, 8, z), 0.45)
		_bar("steel", Vector3(x, 0, -2.3), Vector3(x, 7.8, 2.3), 0.22)
		_bar("steel", Vector3(x, 0, 2.3), Vector3(x, 7.8, -2.3), 0.22)
	var bridge_frame := _frame
	# Put the infield stair flights on the approach side, visible to drivers.
	_frame = bridge_frame * Transform3D(Basis(Vector3.UP, PI), Vector3(98, 0, 0))
	_stairs(49.0, 1.0)
	_frame = bridge_frame
	_stairs(-13.0, -1.0)
	for facing in [-1.0, 1.0]:
		var sign := Label3D.new()
		sign.name = "GoodyearApproach" if facing < 0 else "GoodyearReverse"
		sign.text = "GOODYEAR  EAGLE"
		sign.font_size = 160
		sign.pixel_size = 0.024
		sign.modulate = Color("f1cb35")
		sign.outline_size = 0
		sign.no_depth_test = false
		sign.transform = _frame * Transform3D(Basis(Vector3.UP, PI if facing < 0 else 0.0), Vector3(18, 9.45, facing * 2.055))
		add_child(sign)
	for key in _groups:
		var instance := MeshInstance3D.new()
		instance.name = "Bridge_" + str(key)
		instance.mesh = _groups[key].commit()
		instance.material_override = _materials[key]
		add_child(instance)
	_groups.clear()
	_build_bank(samples)

func _stairs(x: float, side: float) -> void:
	# Two switchback flights with a mid landing and enclosing braced frame.
	for dx in [-2.0, 2.0]:
		for z in [3.0, 13.5]:
			_bar("steel", Vector3(x + dx, -3.5, z), Vector3(x + dx, 8.2, z), 0.23)
		_bar("steel", Vector3(x + dx, -3, 3), Vector3(x + dx, 7.8, 13.5), 0.16)
		_bar("steel", Vector3(x + dx, 7.8, 3), Vector3(x + dx, -3, 13.5), 0.16)
	for flight in range(2):
		var start := Vector3(x + (0.95 if flight == 0 else -0.95), -3.6 + flight * 5.8, 3.0 if flight == 0 else 13.0)
		var end := start + Vector3(0, 5.8, 10.0 if flight == 0 else -10.0)
		for step in range(32):
			_box("deck", start.lerp(end, float(step + 1) / 32.0), Vector3(1.8, 0.12, 0.34))
		for dx in [-0.85, 0.85]:
			_bar("steel", start + Vector3(dx, 0, 0), end + Vector3(dx, 0, 0), 0.18)
			_rail(start + Vector3(dx, 0, 0), end + Vector3(dx, 0, 0))
	_box("deck", Vector3(x, 2.2, 13.6), Vector3(4.1, 0.2, 1.8))
	_box("deck", Vector3(x, 8.0, 2.4), Vector3(4.1, 0.2, 2.0))
	_rail(Vector3(x + side * 2, 8, 1.5), Vector3(x + side * 2, 8, 3.5))

func _build_bank(samples: Array) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for s in range(1180, 1381, 2):
		var sample := _sample(samples, float(s))
		var outer := _v(sample.outer)
		var out := outer - _v(sample.inner)
		out.y = 0
		out = out.normalized()
		var taper := _ease((s - 1180.0) / 45.0) * _ease((1380.0 - s) / 45.0)
		var row: Array[Vector3] = []
		for j in range(21):
			var u := float(j) / 20.0
			var p := outer + out * (3.0 + 40.0 * u)
			p.y = -0.25 + taper * pow(sin(PI * u), 1.3) * (outer.y + 11.0 + 0.35 * sin(s * 0.11))
			row.append(p)
		rows.append(row)
	for i in range(rows.size() - 1):
		for j in range(20):
			var a: Vector3 = rows[i][j]
			var b: Vector3 = rows[i+1][j]
			var c: Vector3 = rows[i+1][j+1]
			var d: Vector3 = rows[i][j+1]
			for triangle in [[a,b,c], [a,c,d]]:
				if (triangle[1]-triangle[0]).cross(triangle[2]-triangle[0]).y > 0:
					triangle.reverse()
				for p in triangle:
					surface.set_uv(Vector2(p.x, p.z))
					surface.add_vertex(p)
	surface.generate_normals()
	surface.generate_tangents()
	var bank := MeshInstance3D.new()
	bank.name = "TaperedEarthBank"
	bank.mesh = surface.commit()
	bank.material_override = preload("res://content/tracks/phoenix/earth_bank.tres")
	add_child(bank)
	preload("res://content/tracks/phoenix/bank_scenery.gd").populate(bank, rows, 78, 2.0, 1256)

func _sample(samples: Array, station: float) -> Dictionary:
	for i in range(samples.size()-1):
		if float(samples[i+1].distance_m) >= station:
			var t := (station-float(samples[i].distance_m))/(float(samples[i+1].distance_m)-float(samples[i].distance_m))
			var result := {}
			for key in ["outer", "inner"]:
				var p := _v(samples[i][key]).lerp(_v(samples[i+1][key]), t)
				result[key] = [p.x,p.y,p.z]
			return result
	return samples[-1]

func _ease(t: float) -> float:
	t = clampf(t,0,1)
	return t*t*t*(10+t*(-15+6*t))

func _rail(a: Vector3, b: Vector3) -> void:
	for height in [0.5, 1.05]: _bar("rail", a + Vector3.UP*height, b + Vector3.UP*height, 0.055)
	for i in range(7):
		var p := a.lerp(b, float(i)/6.0)
		_bar("rail", p, p+Vector3.UP*1.05, 0.06)

func _bar(key: String, a: Vector3, b: Vector3, width: float) -> void:
	var along := (b-a).normalized()
	var across := along.cross(Vector3.UP)
	if across.length_squared() < 0.01: across = along.cross(Vector3.RIGHT)
	across = across.normalized()
	_box(key, (a+b)/2, Vector3(width,a.distance_to(b),width), Basis(across,along,across.cross(along)))

func _box(key: String, center: Vector3, size: Vector3, rotation := Basis.IDENTITY) -> void:
	if not _groups.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_groups[key] = surface
	var box := BoxMesh.new()
	box.size = size
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	_groups[key].append_from(mesh,0,_frame * Transform3D(rotation,center))

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
