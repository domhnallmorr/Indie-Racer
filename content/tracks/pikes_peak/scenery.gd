@tool
extends Node3D
## First-pass PPIR scenery, fitted to the imported circuit in metres.
## Reference/assumption notes live in README.md. All static meshes are batched
## by material; the road, outer collision wall and pit routes are never edited.
const GARAGE_ENTRY_X := -64.0
const PADDOCK_SURFACE_Y := 0.12
const SUPPORT_PICKUP := preload("res://content/vehicles/safety_crew/silverado.glb")
const RECOVERY_TRUCK := preload("res://content/vehicles/safety_crew/recovery_truck.gd")

var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _spectator_quad: QuadMesh

func build(data: Dictionary) -> void:
	if not Engine.is_editor_hint() and get_tree().root.get_meta("roster_selection", {}).get("session_mode", "practice") == "race":
		_spectator_quad = QuadMesh.new()
		_spectator_quad.size = Vector2(0.66, 1.24)
		var spectator_material := ShaderMaterial.new()
		spectator_material.shader = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
		spectator_material.set_shader_parameter("light_level", 0.88)
		_spectator_quad.material = spectator_material
	var apron: Array = []
	var pits: Array = []
	for strip in data.strips:
		match str(strip.name):
			"OuterWall": _wall = strip.rows
			"Apron": apron = strip.rows
			"PitRoad": pits = strip.rows
	_distances.append(0.0)
	for i in range(1, _wall.size()):
		var delta := _v(_wall[i][0]) - _v(_wall[i - 1][0])
		_length += Vector2(delta.x, delta.z).length()
		_distances.append(_length)
	for pair in [["Concrete", "7e8981"], ["Seats", "376257"],
		["BenchEdge", "4d7266"], ["Steel", "687675"], ["DarkSteel", "344c4b"],
		["Cream", "b0aa91"], ["Roof", "a2ada5"], ["Glass", "304b58"],
		["Asphalt", "575956"], ["Joint", "454944"], ["Paint", "d0bc77"],
		["White", "e3dfd1"], ["Blue", "385772"], ["Red", "874a3c"], ["Rubber", "292e2e"],
		["SafetyYellow", "e0b148"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 0.9
		material.metallic_specular = 0.15
		_materials[pair[0]] = material
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://content/tracks/pikes_peak/prairie.gdshader")
	grass.set_shader_parameter("turf_detail",preload("res://content/tracks/kansas/textures/grass.png"))
	grass.set_shader_parameter("infield_layout", preload("res://content/tracks/pikes_peak/infield_layout.svg"))
	_materials["Prairie"] = grass
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/pikes_peak/catch_fence.gdshader")
	_materials["Wire"] = wire
	_build_infield(apron, pits)
	_build_paddock()
	_build_stand("NorthGrandstand", -246.0, -80.0, 26)
	_build_stand("MainGrandstand", -78.0, 78.0, 38)
	_build_stand("SouthGrandstand", 80.0, 246.0, 26)
	_build_fence()
	_build_outer_verge()
	_build_speakers()
	_build_wall_lettering()
	# Release CPU-side build buffers after committing the meshes.
	_builders.clear()
	_wall.clear()
	_distances.clear()

func _begin_group(title: String) -> void:
	_group = Node3D.new()
	_group.name = title
	add_child(_group)
	_builders.clear()

func _builder(key: String) -> SurfaceTool:
	if not _builders.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Keep the surface material as well as the instance override: the shared
		# static batcher appends mesh surfaces into its combined geometry.
		surface.set_material(_materials[key])
		_builders[key] = surface
	return _builders[key]

func _commit(collision_key := "") -> void:
	for key in _builders:
		var surface: SurfaceTool = _builders[key]
		surface.generate_normals()
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = surface.commit()
		instance.material_override = _materials[key]
		_group.add_child(instance)
		if key == "Wire" or key == "Prairie":
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key == collision_key and not Engine.is_editor_hint():
			instance.create_trimesh_collision()
	_builders.clear()

func _v(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])

func _quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uv0 := Vector2.ZERO, uv1 := Vector2.ONE) -> void:
	var builder := _builder(key)
	var points := [a, b, c, d]
	var uvs := [uv0, Vector2(uv1.x, uv0.y), uv1, Vector2(uv0.x, uv1.y)]
	for i in [0, 2, 1, 0, 3, 2]:
		builder.set_uv(uvs[i])
		builder.add_vertex(points[i])

func _triangle(key: String, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).y > 0.0:
		var swap := b
		b = c
		c = swap
	var builder := _builder(key)
	for p in [a, b, c]:
		builder.set_uv(Vector2(p.x, p.z))
		builder.add_vertex(p)

func _box(key: String, center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var x := basis.x * size.x * 0.5
	var y := basis.y * size.y * 0.5
	var z := basis.z * size.z * 0.5
	_quad(key, center-x+y-z, center-x+y+z, center+x+y+z, center+x+y-z)
	_quad(key, center-x-y+z, center-x-y-z, center+x-y-z, center+x-y+z)
	_quad(key, center-x-y-z, center-x+y-z, center+x+y-z, center+x-y-z)
	_quad(key, center+x-y+z, center+x+y+z, center-x+y+z, center-x-y+z)
	_quad(key, center-x-y+z, center-x+y+z, center-x+y-z, center-x-y-z)
	_quad(key, center+x-y-z, center+x+y-z, center+x+y+z, center+x-y+z)

func _beam(key: String, a: Vector3, b: Vector3, radius: float) -> void:
	var direction := (b - a).normalized()
	var across := direction.cross(Vector3.UP)
	if across.length_squared() < 0.01: across = direction.cross(Vector3.RIGHT)
	across = across.normalized() * radius
	var other := direction.cross(across).normalized() * radius
	var offsets := [across+other, -across+other, -across-other, across-other]
	for i in range(4):
		var j := (i + 1) % 4
		_quad(key, a+offsets[i], b+offsets[i], b+offsets[j], a+offsets[j])

func _frame(distance: float) -> Dictionary:
	var s := fposmod(distance, _length)
	var i := clampi(_distances.bsearch(s) - 1, 0, _wall.size() - 2)
	var t := (s - _distances[i]) / (_distances[i + 1] - _distances[i])
	var base := _v(_wall[i][0]).lerp(_v(_wall[i + 1][0]), t)
	var inside := _v(_wall[i][1]).lerp(_v(_wall[i + 1][1]), t)
	var outward := base - inside
	outward.y = 0.0
	outward = outward.normalized()
	return {"base": base, "out": outward}

func _stand_point(s: float, depth: float, height: float) -> Vector3:
	var frame := _frame(s)
	return frame.base + frame.out * (14.0 + depth) + Vector3.UP * height

func _build_stand(title: String, start: float, end: float, rows: int) -> void:
	_begin_group(title)
	_group.set_meta("rows", rows)
	_group.set_meta("wall_clearance_m", 14.0)
	var bays := ceili((end - start) / 12.0)
	var bay_width := (end - start) / bays
	var depth := rows * 0.88
	var top := 1.4 + rows * 0.43
	for bay in range(bays):
		var s0 := start + bay * bay_width
		var s1 := s0 + bay_width
		for row in range(rows):
			var d0 := row * 0.88
			var d1 := d0 + 0.88
			var h := 1.4 + row * 0.43
			_quad("Concrete", _stand_point(s0,d0,h), _stand_point(s0,d1,h),
				_stand_point(s1,d1,h), _stand_point(s1,d0,h))
			_quad("Concrete", _stand_point(s0,d0,h-0.43), _stand_point(s0,d0,h),
				_stand_point(s1,d0,h), _stand_point(s1,d0,h-0.43))
			# A clear stair aisle at each bay, with a green bench and pale lip.
			var left := s0 + 0.85
			var right := s1 - 0.85
			_quad("Seats", _stand_point(left,d0+0.24,h+0.26), _stand_point(left,d0+0.68,h+0.26),
				_stand_point(right,d0+0.68,h+0.26), _stand_point(right,d0+0.24,h+0.26))
			_quad("BenchEdge", _stand_point(left,d0+0.24,h+0.20), _stand_point(left,d0+0.24,h+0.26),
				_stand_point(right,d0+0.24,h+0.26), _stand_point(right,d0+0.24,h+0.20))
			_quad("Seats", _stand_point(left,d0+0.69,h+0.26), _stand_point(left,d0+0.69,h+0.54),
				_stand_point(right,d0+0.69,h+0.54), _stand_point(right,d0+0.69,h+0.26))
		# Rear catwalk, safety rails and exposed steel under each seating bay.
		_quad("Concrete", _stand_point(s0,depth,top-0.43), _stand_point(s0,depth+2.0,top-0.43),
			_stand_point(s1,depth+2.0,top-0.43), _stand_point(s1,depth,top-0.43))
		for d in [0.0, depth+2.0]:
			var h := 1.4 if d == 0.0 else top-0.43
			for rail in [0.65, 1.1]:
				_beam("Steel", _stand_point(s0,d,h+rail), _stand_point(s1,d,h+rail), 0.035)
			_beam("Steel", _stand_point(s0,d,h), _stand_point(s0,d,h+1.1), 0.045)
		for d in [1.0, depth*0.52, depth+1.0]:
			var upper := _stand_point(s0,d,1.0+d*0.43/0.88)
			var foot := Vector3(upper.x,-0.12,upper.z)
			_beam("DarkSteel", foot, upper, 0.13)
			_box("Concrete", foot+Vector3.UP*0.25,Vector3(1.1,0.5,1.1))
			_beam("Steel", foot+Vector3.UP*0.5, _stand_point(s1,d,1.0+d*0.43/0.88), 0.055)
		_beam("DarkSteel", _stand_point(s0,0,0.95), _stand_point(s0,depth,top-0.7), 0.13)
		_beam("Steel", _stand_point(s0,0,2.5), _stand_point(s0,depth,top+0.65), 0.038)
		for row in range(0,rows,6):
			var h := 1.4+row*0.43
			_beam("Steel", _stand_point(s0,row*0.88,h), _stand_point(s0,row*0.88,h+1.1), 0.035)
	if title == "MainGrandstand":
		# A modest continuous press/suite block above the central seating.
		for bay in range(8):
			var s := -42.0 + bay * 12.0
			var frame := _frame(s)
			var outward: Vector3 = frame.out
			var basis := Basis(Vector3(outward.z,0,-outward.x),Vector3.UP,outward)
			var center := _stand_point(s,depth+1.7,top+1.4)
			_box("Cream",center,Vector3(11.95,3.5,6.0),basis)
			_box("Glass",center-outward*3.025+Vector3.UP*0.35,Vector3(11.1,1.65,0.06),basis)
			_box("DarkSteel",center+Vector3.UP*1.93,Vector3(12.25,0.38,6.7),basis)
			for x in [-3.7,0.0,3.7]:
				_box("Cream",center+basis.x*x-outward*3.09+Vector3.UP*0.35,Vector3(0.14,1.7,0.12),basis)
		var outward: Vector3 = _frame(0.0).out
		var basis := Basis(Vector3(outward.z, 0, -outward.x), Vector3.UP, outward)
		var fascia := _stand_point(0.0, depth - 2.08, top + 0.30)
		# The flat sign sits ahead of the individual, slightly rotated suites.
		_box("DarkSteel", fascia, Vector3(25.0, 1.65, 0.24), basis)
		for offset in [-10.0, 10.0]:
			_box("Steel", fascia + basis.x * offset + outward * 0.37, Vector3(0.28, 0.25, 0.80), basis)
		var sign := _label("PIKES PEAK INTERNATIONAL RACEWAY", fascia - outward * 0.14, 0.0205,
			atan2(-outward.x, -outward.z))
		var lettering := FontVariation.new()
		lettering.base_font = ThemeDB.fallback_font
		lettering.variation_embolden = 1.15
		sign.font = lettering
	_commit()
	if _spectator_quad != null:
		_build_crowd(start, bay_width, bays, rows)

func _build_crowd(start: float, bay_width: float, bays: int, rows: int) -> void:
	const SHIRTS := ["ded6bc", "998c74", "a24e3d", "416284", "3e6965", "c6a258", "595457", "a5b2ae"]
	const BAYS_PER_BATCH := 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 20010617 + roundi(start)
	for first in range(0, bays, BAYS_PER_BATCH):
		var poses: Array[Transform3D] = []
		for bay in range(first, mini(first + BAYS_PER_BATCH, bays)):
			var s0 := start + bay * bay_width + 0.85
			var seats := floori((bay_width - 1.70) / 0.62)
			var fill := rng.randf_range(0.40, 0.72) if rows > 30 else rng.randf_range(0.16, 0.50)
			for seat in range(seats):
				var s := s0 + (seat + 0.5) * (bay_width - 1.70) / seats
				var frame := _frame(s)
				var base: Vector3 = frame.base
				var outward: Vector3 = frame.out
				var facing := Basis(Vector3.UP, atan2(-outward.x, -outward.z))
				for row in range(rows):
					var occupancy := fill * lerpf(1.25, 0.55, float(row) / (rows - 1))
					if rng.randf() >= occupancy:
						continue
					var position := base + outward * (14.28 + row * 0.88 + rng.randf_range(-0.06, 0.06))
					position += facing.x * rng.randf_range(-0.09, 0.09)
					position.y += 2.01 + row * 0.43
					var height := rng.randf_range(0.91, 1.07)
					poses.append(Transform3D(facing.scaled_local(Vector3(1.0, height, 1.0)), position))
		var sprites := MultiMesh.new()
		sprites.transform_format = MultiMesh.TRANSFORM_3D
		sprites.use_colors = true
		sprites.use_custom_data = true
		sprites.mesh = _spectator_quad
		sprites.instance_count = poses.size()
		for i in range(poses.size()):
			sprites.set_instance_transform(i, poses[i])
			sprites.set_instance_color(i, Color(SHIRTS[rng.randi_range(0, SHIRTS.size() - 1)]))
			sprites.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		var crowd := MultiMeshInstance3D.new()
		crowd.name = "RaceCrowd%d" % (first + 1)
		crowd.multimesh = sprites
		crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_group.add_child(crowd)

func _label(text: String, position_: Vector3, pixels: float, yaw: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = pixels
	label.position = position_
	label.rotation.y = yaw
	label.modulate = Color("eee8cc")
	label.outline_size = 2
	_group.add_child(label)
	return label

func _build_fence() -> void:
	_begin_group("CatchFencing")
	var caution_lights := preload("res://content/tracks/caution_lights.gd").new()
	var distance := 0.0
	var next_post := 0.0
	for i in range(_wall.size()-1):
		var a := (_v(_wall[i][2])+_v(_wall[i][3]))*0.5
		var b := (_v(_wall[i+1][2])+_v(_wall[i+1][3]))*0.5
		var segment := a.distance_to(b)
		var inward_a := (_v(_wall[i][1])-_v(_wall[i][0])).normalized()
		var inward_b := (_v(_wall[i+1][1])-_v(_wall[i+1][0])).normalized()
		var shoulder_a := a+Vector3.UP*2.7
		var shoulder_b := b+Vector3.UP*2.7
		var top_a := shoulder_a+Vector3.UP*0.9+inward_a*0.6
		var top_b := shoulder_b+Vector3.UP*0.9+inward_b*0.6
		_quad("Wire",a,b,shoulder_b,shoulder_a,Vector2(distance,0),Vector2(distance+segment,2.7))
		_quad("Wire",shoulder_a,shoulder_b,top_b,top_a,Vector2(distance,2.7),Vector2(distance+segment,3.78))
		for pair in [[a,b],[shoulder_a,shoulder_b],[top_a,top_b]]:
			_beam("Steel",pair[0],pair[1],0.022)
		while next_post < distance+segment:
			var t := (next_post-distance)/segment
			_beam("Steel",a.lerp(b,t),shoulder_a.lerp(shoulder_b,t),0.055)
			_beam("Steel",shoulder_a.lerp(shoulder_b,t),top_a.lerp(top_b,t),0.055)
			caution_lights.mount_at_post(next_post, a.lerp(b, t) + Vector3.UP * 2.4, inward_a.lerp(inward_b, t))
			next_post += 4.0
		distance += segment
	_group.set_meta("post_spacing_m",4.0)
	_commit()
	caution_lights.build(_group)

func _nearest_row(rows: Array, point: Vector3) -> int:
	var best := 0
	var distance := INF
	for i in range(rows.size()-1):
		var delta := _v(rows[i][-1])-point
		delta.y = 0
		if delta.length_squared() < distance:
			distance = delta.length_squared()
			best = i
	return best

func _build_infield(apron: Array, pits: Array) -> void:
	_begin_group("Infield")
	var boundary: Array[Vector3] = []
	# Use the back of pit road, then the apron around the rest of the oval.
	# This preserves both merge lanes and the full pit stall footprint.
	for row in pits: boundary.append(_v(row[-1]))
	var first := _nearest_row(apron,_v(pits[0][0]))
	var last := _nearest_row(apron,_v(pits[-1][0]))
	var cursor := (last+1) % (apron.size()-1)
	while cursor != first:
		boundary.append(_v(apron[cursor][-1]))
		cursor = (cursor+1) % (apron.size()-1)
	var plateau: Array[Vector3] = []
	var polygon := PackedVector2Array()
	for p in boundary:
		var flat := p*0.89
		flat.y = 0.12
		plateau.append(flat)
		polygon.append(Vector2(flat.x,flat.z))
	for i in range(boundary.size()):
		var j := (i+1) % boundary.size()
		_triangle("Prairie",boundary[i],boundary[j],plateau[j])
		_triangle("Prairie",boundary[i],plateau[j],plateau[i])
	var indices := Geometry2D.triangulate_polygon(polygon)
	for i in range(0,indices.size(),3):
		_triangle("Prairie",plateau[indices[i]],plateau[indices[i+1]],plateau[indices[i+2]])
	_commit("Prairie")

func _build_paddock() -> void:
	_begin_group("Paddock")
	# Paving, road-course edges and bay markings share the grass surface.
	# The authored SVG mask avoids depth fighting at long viewing distances.
	# Low garages with pitched light roofs, dark door openings and green fascia.
	for x in [-105.0,-23.0]:
		_garage(Vector3(x,0.18,78),66.0,13.0)
	_garage(Vector3(-188,0.18,45),24.0,12.0)
	for i in range(6):
		var x := -145.0+i*27.0
		var colour: String = ["White","Blue","White","Red","White","Blue"][i]
		_box(colour,Vector3(x,2.15,-17),Vector3(3.0,3.8,14.5))
		_box("Roof",Vector3(x,4.12,-17),Vector3(3.05,0.15,14.55))
		_box("Cream",Vector3(x,1.65,-6.8),Vector3(2.8,2.8,4.5))
		_box("Glass",Vector3(x,2.3,-4.52),Vector3(2.3,0.8,0.08))
		for z in [-22.0,-12.0,-6.0]:
			for side in [-1.0,1.0]:
				_box("Rubber",Vector3(x+side*1.5,0.65,z),Vector3(0.28,1.05,1.1))
	_build_garage_entrance()
	_park_support_vehicles()
	_commit()

func _build_garage_entrance() -> void:
	# The gantry spans the existing gap between the long garage buildings.
	var center := Vector3(GARAGE_ENTRY_X, PADDOCK_SURFACE_Y, 69.8)
	for side in [-1.0, 1.0]:
		var post := center + Vector3(side * 5.42, 0, 0)
		_box("Concrete", post + Vector3.UP * 0.32, Vector3(1.0, 0.64, 1.1))
		_box("DarkSteel", post + Vector3.UP * 2.25, Vector3(0.30, 4.5, 0.34))
		_box("SafetyYellow", post + Vector3.UP * 0.83, Vector3(0.40, 0.36, 0.43))
		for end in [-1.0, 1.0]:
			var bollard := post + Vector3(0, 0.55, end * 1.75)
			_box("SafetyYellow", bollard, Vector3(0.21, 1.10, 0.21))
			_box("Rubber", bollard + Vector3.UP * 0.22, Vector3(0.22, 0.13, 0.22))
	_box("DarkSteel", center + Vector3.UP * 4.75, Vector3(11.45, 1.28, 0.53))
	_box("Blue", center + Vector3(0, 4.75, -0.29), Vector3(11.15, 1.11, 0.08))
	_box("White", center + Vector3(0, 4.26, -0.34), Vector3(10.98, 0.045, 0.035))
	for side: float in [-1.0, 1.0]:
		for cell in range(3):
			var offset := side * (4.38 + cell * 0.26)
			_box("White", center + Vector3(offset, 4.65, -0.344), Vector3(0.25, 0.25, 0.03))
			_box("White", center + Vector3(offset + side * 0.26, 4.91, -0.344), Vector3(0.25, 0.25, 0.03))
	_label("PIKES PEAK INTERNATIONAL RACEWAY", center + Vector3(0, 5.02, -0.37), 0.0039, PI)
	_label("GARAGE ENTRY", center + Vector3(0, 4.63, -0.37), 0.0105, PI)

func _park_support_vehicles() -> void:
	var pickup := SUPPORT_PICKUP.instantiate() as Node3D
	pickup.name = "ParkedSafetyPickup"
	pickup.position = Vector3(-44.5, PADDOCK_SURFACE_Y, 58.6)
	pickup.rotation.y = -0.19
	_group.add_child(pickup)

	if not Engine.is_editor_hint():
		var rollback := RECOVERY_TRUCK.new()
		rollback.name = "ParkedRecoveryTruck"
		rollback.flatbed = true
		rollback.position = Vector3(-96.4, PADDOCK_SURFACE_Y, 59.4)
		rollback.rotation.y = 0.27
		rollback.process_mode = Node.PROCESS_MODE_DISABLED
		_group.add_child(rollback)

	# A small covered equipment trailer shares the safety crew's parking pocket.
	var trailer := Vector3(-35.6, PADDOCK_SURFACE_Y, 58.1)
	_box("DarkSteel", trailer + Vector3.UP * 0.38, Vector3(1.74, 0.20, 2.85))
	_box("Blue", trailer + Vector3.UP * 0.98, Vector3(1.60, 1.10, 2.56))
	_box("White", trailer + Vector3.UP * 1.56, Vector3(1.66, 0.10, 2.61))
	_box("Steel", trailer + Vector3(0.0, 0.35, -1.60), Vector3(0.10, 0.11, 0.70))
	_box("Steel", trailer + Vector3(0.0, 0.16, -1.72), Vector3(0.075, 0.33, 0.075))
	var tyre := CylinderMesh.new()
	tyre.top_radius = 0.30
	tyre.bottom_radius = 0.30
	tyre.height = 0.17
	tyre.radial_segments = 12
	var axle := Basis(Vector3.FORWARD, PI * 0.5)
	for side in [-1.0, 1.0]:
		_builder("Rubber").append_from(tyre, 0, Transform3D(axle, trailer + Vector3(side * 0.87, 0.30, 0.12)))
		_box("Steel", trailer + Vector3(side * 0.88, 0.64, 0.12), Vector3(0.25, 0.09, 0.74))
		_box("White", trailer + Vector3(side * 0.81, 0.76, 0.02), Vector3(0.025, 0.12, 2.24))

func _garage(base: Vector3, width: float, depth: float) -> void:
	_box("Cream",base+Vector3.UP*2.2,Vector3(width,4.4,depth))
	for side in [-1.0,1.0]:
		var a := base+Vector3(-width*0.5-0.6,4.55,side*(depth*0.5+0.6))
		var b := base+Vector3(width*0.5+0.6,4.55,side*(depth*0.5+0.6))
		var c := base+Vector3(width*0.5+0.6,5.5,0)
		var d := base+Vector3(-width*0.5-0.6,5.5,0)
		if side < 0: _quad("Roof",a,d,c,b)
		else: _quad("Roof",a,b,c,d)
		_box("DarkSteel",base+Vector3(0,4.2,side*(depth*0.5+0.05)),Vector3(width,0.5,0.16))
		for i in range(int(width/6)):
			var x := -width*0.5+3+i*6
			_box("Glass",base+Vector3(x,1.65,side*(depth*0.5+0.025)),Vector3(4.3,3.3,0.06))

func _build_outer_verge() -> void:
	_begin_group("OuterVerge")
	for i in range(_wall.size()-1):
		var a := _v(_wall[i][0])
		var b := _v(_wall[i+1][0])
		var out_a := (a-_v(_wall[i][1])).normalized()
		var out_b := (b-_v(_wall[i+1][1])).normalized()
		var c := b+out_b*12
		var d := a+out_a*12
		c.y = -0.18
		d.y = -0.18
		_triangle("Prairie",a,b,c)
		_triangle("Prairie",a,c,d)
	_commit()

func _build_speakers() -> void:
	_begin_group("FrontstretchSpeakers")
	var horn_material: StandardMaterial3D = _materials["Cream"].duplicate()
	horn_material.albedo_color = Color("aab0ad")
	horn_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["Horn"] = horn_material
	for s in [-180.0,-120.0,-60.0,-10.0,10.0,60.0,120.0,180.0]:
		var frame := _frame(s)
		var base: Vector3 = frame.base+frame.out*.9
		_beam("DarkSteel",base,base+Vector3.UP*8.1,.055)
		var inward: Vector3 = -frame.out
		var right := Vector3(inward.z,0,-inward.x)
		var axis := (inward-Vector3.UP*.18).normalized()
		var up := axis.cross(right).normalized()
		for height in [6.9,7.7]:
			var rear: Vector3 = base+Vector3.UP*height+inward*.13
			var mouth: Vector3 = rear+axis*.6
			_box("DarkSteel",rear,Vector3(.18,.18,.18))
			var small: Array[Vector3] = []
			var large: Array[Vector3] = []
			for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				small.append(rear+right*corner.x*.075+up*corner.y*.065)
				large.append(mouth+right*corner.x*.34+up*corner.y*.23)
			for j in range(4):
				var k := (j+1)%4
				_quad("Horn",small[j],small[k],large[k],large[j])
				_beam("Cream",large[j],large[k],.014)
	_commit()

func _build_wall_lettering() -> void:
	_begin_group("FinishWallLettering")
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.0
	font.variation_transform = Transform2D(Vector2(1,0),Vector2(-.22,1),Vector2.ZERO)
	var text := "PIKES PEAK INTERNATIONAL RACEWAY"
	var pixels := .015
	var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,64).x*pixels
	var cursor := 0.0
	for character in text:
		var advance := font.get_string_size(character,HORIZONTAL_ALIGNMENT_LEFT,-1,64).x*pixels
		var frame := _frame(width*.5-cursor-advance*.5)
		if character != " ":
			var label := Label3D.new()
			label.text = character
			label.font = font
			label.font_size = 64
			label.pixel_size = pixels
			label.outline_size = 0
			label.modulate = Color("182027")
			label.shaded = true
			label.position = frame.base-frame.out*.515+Vector3.UP*.64
			label.rotation.y = atan2(-frame.out.x,-frame.out.z)
			_group.add_child(label)
		cursor += advance
