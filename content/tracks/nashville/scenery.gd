@tool
extends Node3D
## Early-2000s Nashville Superspeedway: silver stands, glazed tower and rural grounds.
## Seating dimensions are authored; native road data are retained; the infield follows the imported pit boundary.
const Floodlights = preload("res://content/tracks/nashville/floodlights.gd")
const ScoringPylon = preload("res://content/tracks/nashville/scoring_pylon.gd")
const Transporters = preload("res://content/tracks/mile_oval/transporters/transporters.gd")
const Media = preload("res://content/tracks/homestead/trackside_details.gd")
const UtilityCarts = preload("res://content/tracks/homestead/paddock_vehicles.gd")
const RVs = preload("res://content/tracks/mile_oval/camping/rvs.gd")
const INFIELD_CAMP_SITE_Z := [
	-103.0,-90.0,-77.0,-21.0,-8.0,5.0,18.0,67.0,80.0,93.0,
	-128.0,-115.0,-59.0,-46.0,-33.0,33.0,46.0,114.0,193.0,153.0,166.0,179.0,
]
const OUTER_CAMP_STARTS := [880.0,978.0,1076.0,1174.0,1272.0]
const CAMP_PAD_LIFT := 0.075
const HAULER_LIVERIES := [
	["TEAM MENARD","27375e"], ["PENNZOIL","dfb21c"], ["DELPHI","b32836"],
	["CHEEVER INDY RACING","8696a1"], ["HEMELGARN RACING","302448"],
	["HOLLYWOOD","3e6883"], ["HARRAH'S","582b62"],
	["WALKER RACING","255984"], ["PLAYSTATION 2","384656"], ["BELTERRA","a43832"],
	["CURB RECORDS","243d6a"], ["PUREX","233d85"], ["HERITAGE MOTORSPORTS","8d989b"],
	["A.J. FOYT RACING","452e74"], ["CAHILL RACING","34554b"], ["SAM SCHMIDT MOTORSPORTS","cf9c2a"],
	["BRADLEY","b83131"], ["EPSON","293e74"], ["BAR NONE","80942d"], ["STARZ","3b4355"],
]
const HOARDING_ART = preload("res://content/tracks/mile_oval/hoardings/hoardings.gd")
const APEX_ADS := [7, 0, 3, 5, 1, 2, 6, 8]
const CROWD_COLOURS := ["7890a2", "c5bc9f", "a7a8a2", "476c86",
	"987c62", "8c554b", "576b55", "d3c6af"]
const CROWD_BAYS_PER_BATCH := 4

var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0
var _materials: Dictionary = {}
var _builders: Dictionary = {}
var _group: Node3D
var _stand_offset := 12.0
var _stand_lift := 0.0
var _straight_stand := false
var _stands: Array[Dictionary] = []
var _crowd_material: ShaderMaterial
var _scoring_pylon: ScoringPylon
var _camp_glow: StandardMaterial3D
var _camp_lights: Array[OmniLight3D] = []

func build(data: Dictionary, floodlights: Floodlights, grounds: ShaderMaterial) -> void:
	var apron: Array = []
	var pits: Array = []
	for strip in data.strips:
		match str(strip.name):
			"OuterWall": _wall = strip.rows
			"Apron": apron = strip.rows
			"PitRoad": pits = strip.rows
	_distances.append(0.0)
	for i in range(1,_wall.size()):
		var delta := _v(_wall[i][0])-_v(_wall[i-1][0])
		_length += Vector2(delta.x,delta.z).length()
		_distances.append(_length)
	for pair in [["Concrete","7c817b"],
		["Steel","76817e"],["DarkSteel","4d5958"],["Cream","cbc9bd"],
		["Roof","b6bdbe"],["Glass","243843"],["White","d6d4c6"],
		["Blue","3567af"],["Gold","c7b772"],["Asphalt","464b48"],
		["Red","883344"],["Rubber","282e30"],
		["GarageDoor","758388"],["GarageRib","879398"],["GarageInterior","4d504c"],
		["VictoryBlue","263e61"],["PlazaDark","343a40"],["PlazaLight","c4c0af"],["MediaDish","d5d8d1"],
		["Foliage","354e33"],["Leaves","4c6341"],["Bark","615747"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 1.0
		material.metallic_specular = 0.05
		_materials[pair[0]] = material
	_materials["MediaDish"].cull_mode = BaseMaterial3D.CULL_DISABLED
	var fixture := StandardMaterial3D.new()
	fixture.albedo_color = Color("fff0cf")
	fixture.emission_enabled = true
	fixture.emission = fixture.albedo_color
	_materials["GarageFixture"] = fixture
	var bleachers := ShaderMaterial.new()
	bleachers.shader = preload("res://content/tracks/nashville/bleachers.gdshader")
	_materials["Seats"] = bleachers
	_materials["Grass"] = grounds
	var wire := ShaderMaterial.new()
	wire.shader = preload("res://content/tracks/nashville/catch_fence.gdshader")
	_materials["Wire"] = wire
	_build_infield(apron,pits,data.get("infield_boundary",[]))
	_build_earth_banks()
	_build_paddock()
	# The 2001 IRL broadcast shows two temporary sections on the Turn 4 side.
	_straight_stand = true
	_build_stand("MainFrontstretch",-115.0,115.0,60,12.0)
	_straight_stand = false
	_build_stand("TurnFourExitStand",-345.0,-292.0,18,16.0)
	_build_stand("TurnFourWing",-268.0,-135.0,22,16.0)
	_build_press_box()
	_build_fence()
	_build_apex_hoardings()
	_build_lights(floodlights)
	_scoring_pylon = ScoringPylon.new()
	_scoring_pylon.name = "ScoringPylon"
	_scoring_pylon.position = Vector3(82, 0.12, -42)
	add_child(_scoring_pylon)
	_scoring_pylon.build()
	_build_water_tower()
	_build_camping()
	_build_trees()
	_builders.clear()

func configure_race(session: Node, timing: Node) -> void:
	_scoring_pylon.configure_race(session, timing)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20010721
	_crowd_material = preload("res://shared/materials/grandstand_crowd.gd").create()
	var bench_sprite := QuadMesh.new()
	bench_sprite.size = Vector2(0.64, 1.24)
	bench_sprite.material = _crowd_material
	for stand in _stands:
		_build_crowd(stand, bench_sprite, rng)

func set_night_lighting(night: float) -> void:
	if _crowd_material != null:
		_crowd_material.set_shader_parameter("light_level", lerpf(0.94, 0.36, night))
	if _camp_glow != null:
		_camp_glow.emission_energy_multiplier = lerpf(0.38, 1.15, night)
	for lamp in _camp_lights:
		lamp.light_energy = lerpf(0.43, 1.05, night)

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
		if key in ["Wire", "Grass"]:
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
	if _straight_stand:
		return Vector3(239.0+depth,3.1964+height+_stand_lift,5.79-s)
	var frame := _frame(s)
	return frame.base + frame.out * (_stand_offset + depth) + Vector3.UP * (height + _stand_lift)

func _row_depth(row: int) -> float:
	return row*0.84+(2.8 if row >= 23 else 0.0)+(2.8 if row >= 44 else 0.0)

func _build_stand(title: String, start: float, end: float, rows: int,
		offset := 12.0, lift := 0.0) -> void:
	_begin_group(title)
	_stand_offset = offset
	_stand_lift = lift
	_group.set_meta("rows",rows)
	_group.set_meta("start_distance_m",start)
	_group.set_meta("end_distance_m",end)
	_group.set_meta("period","early_2000s")
	var bays := ceili((end-start)/11.0)
	var bay_width := (end-start)/bays
	_stands.append({"node": _group, "start": start, "bays": bays, "width": bay_width,
		"rows": rows, "offset": offset, "lift": lift, "straight": _straight_stand})
	var depth := _row_depth(rows)
	var top := 1.2+rows*0.42
	for bay in range(bays):
		var s0 := start+bay*bay_width
		var s1 := s0+bay_width
		for row in range(rows):
			var d0 := _row_depth(row)
			var d1 := d0+0.84
			var h := 1.2+row*0.42
			# Metered, filtered row bands keep aluminium bleachers readable from
			# the cockpit without thousands of shimmering thin bench edges.
			_quad("Seats",_stand_point(s0,d0,h),_stand_point(s0,d1,h+0.42),
				_stand_point(s1,d1,h+0.42),_stand_point(s1,d0,h),Vector2(row,0),Vector2(row+1,1))
			if row in [22,43] and row < rows-1:
				_quad("Concrete",_stand_point(s0,d1,h+0.42),_stand_point(s0,d1+2.8,h+0.42),
					_stand_point(s1,d1+2.8,h+0.42),_stand_point(s1,d1,h+0.42))
			if row%6 == 0:
				_beam("Steel",_stand_point(s0,d0,h),_stand_point(s0,d0,h+1.05),0.035)
		# A middle aisle, rear catwalk, perimeter rails and an exposed frame.
		_quad("Concrete",_stand_point(s0,depth,top),_stand_point(s0,depth+1.8,top),
			_stand_point(s1,depth+1.8,top),_stand_point(s1,depth,top))
		for d in [0.0,depth+1.8]:
			var h := 1.2 if d == 0.0 else top
			for rail in [0.6,1.05]:
				_beam("Steel",_stand_point(s0,d,h+rail),_stand_point(s1,d,h+rail),0.032)
			_beam("Steel",_stand_point(s0,d,h),_stand_point(s0,d,h+1.05),0.045)
		for d in [0.6,depth*0.5,depth+1.0]:
			var seating_depth: float = d-(2.8 if d > 23.0*0.84 else 0.0)-(2.8 if d > 44.0*0.84+2.8 else 0.0)
			var h := 1.2+minf(seating_depth/0.84,rows)*0.42-0.45
			var upper := _stand_point(s0,d,h)
			var foot := Vector3(upper.x,0.0 if _straight_stand else _bank_point(s0,offset+d).y,upper.z)
			_beam("DarkSteel",foot,upper,0.13)
			_box("Concrete",foot+Vector3.UP*0.25,Vector3(1.0,0.5,1.0))
			_beam("Steel",foot+Vector3.UP*0.5,_stand_point(s1,d,h),0.06)
		_beam("DarkSteel",_stand_point(s0,0,0.7),_stand_point(s0,depth,top-0.6),0.12)
		_beam("Steel",_stand_point(s0,0,2.25),_stand_point(s0,depth,top+1.05),0.035)
	# Seal the end frames with rails instead of leaving unsupported last bays.
	for s in [start,end]:
		_beam("Steel",_stand_point(s,0,2.25),_stand_point(s,depth,top+1.05),0.04)
	_commit()

func _build_crowd(stand: Dictionary, sprite: QuadMesh, rng: RandomNumberGenerator) -> void:
	_stand_offset = stand.offset
	_stand_lift = stand.lift
	_straight_stand = stand.straight
	var seats := floori((stand.width - 1.2) / 0.64)
	var fill := 0.66 if _straight_stand else 0.49
	for first in range(0, stand.bays, CROWD_BAYS_PER_BATCH):
		var end := mini(first + CROWD_BAYS_PER_BATCH, stand.bays)
		var capacity: int = (end - first) * stand.rows * seats
		var people := MultiMesh.new()
		people.transform_format = MultiMesh.TRANSFORM_3D
		people.use_colors = true
		people.use_custom_data = true
		people.mesh = sprite
		people.instance_count = roundi(capacity * fill)
		var remaining := capacity
		var instance := 0
		for bay in range(first, end):
			var start: float = stand.start + bay * stand.width
			for row in range(stand.rows):
				var depth := _row_depth(row) + 0.36
				var height := 1.94 + row * 0.42
				var a := _stand_point(start + 0.60, depth, height)
				var b := _stand_point(start + stand.width - 0.60, depth, height)
				var across := ((a - b) * Vector3(1, 0, 1)).normalized()
				var facing := Basis(across, Vector3.UP, across.cross(Vector3.UP))
				for seat in range(seats):
					var occupied := rng.randi_range(1, remaining) <= people.instance_count - instance
					remaining -= 1
					if not occupied:
						continue
					var t := (seat + 0.5 + rng.randf_range(-0.15, 0.15)) / seats
					var size := Vector3(rng.randf_range(0.90, 1.08), rng.randf_range(0.91, 1.07), 1.0)
					people.set_instance_transform(instance, Transform3D(facing.scaled_local(size), a.lerp(b, t)))
					people.set_instance_color(instance, Color(CROWD_COLOURS[rng.randi_range(0, CROWD_COLOURS.size() - 1)]))
					people.set_instance_custom_data(instance, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
					instance += 1
		var crowd := MultiMeshInstance3D.new()
		crowd.name = "RaceCrowd%d" % (first / CROWD_BAYS_PER_BATCH + 1)
		crowd.multimesh = people
		crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stand.node.add_child(crowd)

func _label(text: String, position_: Vector3, pixels: float, yaw: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = pixels
	label.position = position_
	label.rotation.y = yaw
	label.modulate = Color("eee8cc")
	label.outline_size = 2
	_group.add_child(label)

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

func _build_apex_hoardings() -> void:
	var group := Node3D.new()
	group.name = "TurnThreeFourHoardings"
	add_child(group)
	var panel_height := 1.8
	for i in range(APEX_ADS.size()):
		var brand: int = APEX_ADS[i]
		# Use fence chords so the boards sit close to the curved fence at both ends.
		var station := 1568.0 + 23.0 * i
		var a := _fence_base_at(station - 9.0)
		var b := _fence_base_at(station + 9.0)
		var across := (a-b).slide(Vector3.UP).normalized()
		var inward := across.cross(Vector3.UP)
		var width := a.distance_to(b)
		var board := Node3D.new()
		board.name = "%02d_%s" % [i + 1, HOARDING_ART.NAMES[brand]]
		board.transform = Transform3D(Basis(across, Vector3.UP, inward),
			(a + b) * 0.5 + Vector3.UP * 1.13 + inward * 0.18)
		group.add_child(board)

		var backing := BoxMesh.new()
		backing.size = Vector3(width, panel_height, 0.08)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("e9e5d9")
		if brand == 1:
			paint.albedo_color = Color("cf171f")
		elif brand == 7:
			paint.albedo_color = Color("20549a")
		paint.roughness = 0.95
		backing.material = paint
		var plate := MeshInstance3D.new()
		plate.name = "Panel"
		plate.mesh = backing
		board.add_child(plate)

		var logo_material := StandardMaterial3D.new()
		logo_material.albedo_texture = HOARDING_ART.LOGOS[brand]
		logo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		logo_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		logo_material.roughness = 0.95
		var region: Rect2 = HOARDING_ART.REGIONS[brand]
		logo_material.uv1_scale = Vector3(region.size.x, region.size.y, 1.0)
		logo_material.uv1_offset = Vector3(region.position.x, region.position.y, 0.0)
		var logo := QuadMesh.new()
		var original_size: Vector2 = HOARDING_ART.SIZES[brand]
		logo.size = original_size * minf(width * 0.88 / original_size.x, panel_height * 0.80 / original_size.y)
		logo.material = logo_material
		var artwork := MeshInstance3D.new()
		artwork.name = "Artwork"
		artwork.mesh = logo
		artwork.position.z = 0.05
		artwork.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		board.add_child(artwork)

func _fence_base_at(station: float) -> Vector3:
	var i := clampi(_distances.bsearch(station) - 1, 0, _wall.size() - 2)
	var t := inverse_lerp(_distances[i], _distances[i + 1], station)
	var a := (_v(_wall[i][2]) + _v(_wall[i][3])) * 0.5
	var b := (_v(_wall[i + 1][2]) + _v(_wall[i + 1][3])) * 0.5
	return a.lerp(b, t)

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

func _build_infield(apron: Array, pits: Array, imported_boundary: Array = []) -> void:
	_begin_group("Infield")
	var boundary: Array[Vector3] = []
	# Use the back of pit road, then the apron around the rest of the oval.
	# This preserves both merge lanes and the full pit stall footprint.
	if not imported_boundary.is_empty():
		for p in imported_boundary: boundary.append(_v(p))
	else:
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
		_triangle("Grass",boundary[i],boundary[j],plateau[j])
		_triangle("Grass",boundary[i],plateau[j],plateau[i])
	var indices := Geometry2D.triangulate_polygon(polygon)
	for i in range(0,indices.size(),3):
		_triangle("Grass",plateau[indices[i]],plateau[indices[i+1]],plateau[indices[i+2]])
	_commit("Grass")

func _garage(base: Vector3, width: float, depth: float) -> void:
	var mechanics := Node3D.new()
	mechanics.name = "GarageMechanics"
	_group.add_child(mechanics)
	_box("Cream",base+Vector3.UP*2.15,Vector3(depth-9.0,4.3,width))
	for end in [-1.0,1.0]:
		var z: float = end * width * 0.5
		_box("Cream",base+Vector3(0,2.25,z-end*0.18),Vector3(depth,4.5,0.36))
		_triangle("Cream", base+Vector3(-end*depth*0.5,4.48,z),
			base+Vector3(0,5.50,z), base+Vector3(end*depth*0.5,4.48,z))
	_box("Cream",base+Vector3.UP*4.39,Vector3(depth,0.54,width))
	for z in [-68.0,-44.0,-20.0,4.0,28.0,52.0,76.0]:
		_box("DarkSteel",base+Vector3(0,5.63,z),Vector3(0.65,0.50,0.75))
		_box("Roof",base+Vector3(0,5.92,z),Vector3(0.92,0.12,1.04))
	for side in [-1.0,1.0]:
		var a := base+Vector3(side*(depth*0.5+0.6),4.55,-width*0.5-0.6)
		var b := base+Vector3(side*(depth*0.5+0.6),4.55,width*0.5+0.6)
		var c := base+Vector3(0,5.5,width*0.5+0.6)
		var d := base+Vector3(0,5.5,-width*0.5-0.6)
		if side > 0: _quad("Roof",a,d,c,b)
		else: _quad("Roof",a,b,c,d)
		_box("DarkSteel",base+Vector3(side*(depth*0.5+0.05),4.2,0),Vector3(0.16,0.5,width))
		_build_garage_front(base, width, side * depth * 0.5, mechanics)

func _build_garage_front(base: Vector3, width: float, x: float, mechanics: Node3D) -> void:
	var side := signf(x)
	for bay in range(int(width / 6.0)):
		var front := base + Vector3(x, 0, -width * 0.5 + 3.0 + bay * 6.0)
		var open := bay in ([5, 13, 23] if side > 0 else [15])
		_box("Cream", front + Vector3(0, 3.71, 0), Vector3(0.32, 0.72, 6.0))
		_box("Cream", front + Vector3(-side * 2.25, 1.68, 2.68), Vector3(4.5, 3.36, 0.64))
		_box("Steel", front + Vector3(side * 0.025, 1.68, 2.30), Vector3(0.13, 3.36, 0.13))
		_box("Steel", front + Vector3(side * 0.025, 1.68, -2.94), Vector3(0.13, 3.36, 0.13))
		if bay % 4 == 1 and not open:
			_box("GarageInterior", front + Vector3(-side * 0.06, 1.08, 1.65), Vector3(0.20, 2.16, 1.0))
			_box("Steel", front + Vector3(side * 0.057, 1.01, 1.95), Vector3(0.06, 0.05, 0.16))
		var shutter_bottom := 2.95 if open else 0.0
		var shutter_width := 4.12 if bay % 4 == 1 and not open else 5.26
		var shutter_z := -0.90 if shutter_width < 5.0 else -0.33
		_box("GarageDoor", front + Vector3(-side * 0.15, (3.36 + shutter_bottom) * 0.5, shutter_z),
			Vector3(0.16, 3.36 - shutter_bottom, shutter_width))
		for rib in range(1, 17):
			var height := rib * 0.20
			if height > shutter_bottom:
				_box("GarageRib", front + Vector3(-side * 0.057, height, shutter_z),
					Vector3(0.026, 0.025, shutter_width))
		var sign_at := front + Vector3(side * 0.18, 3.69, -0.33)
		_box("DarkSteel", sign_at, Vector3(0.08, 0.35, 0.75))
		_label("%02d" % (bay + 1), sign_at + Vector3(side * 0.055, 0, 0), 0.0040, side * PI * 0.5)
		if open:
			_build_open_garage(front, side)
			# Put the clipboard mechanic by the cabinet and keep the opening clear.
			var pose := 0 if bay in [13,15] else 2
			_add_garage_mechanic(mechanics, front + Vector3(-side*0.86,0.06,1.30), pose, side > 0)
			if bay in [13,15]:
				_add_garage_mechanic(mechanics, front + Vector3(side*1.35,0,-2.36), 2, side < 0)

func _add_garage_mechanic(crew: Node3D, foot: Vector3, pose: int, mirrored: bool) -> void:
	var texture: Texture2D = Media.MECHANICS
	var frame_width := float(texture.get_width()) / 3.0
	var region := Rect2(pose*frame_width, 0, frame_width, texture.get_height())
	Media.add_person_sprite(crew, "Mechanic", texture, foot, 1.84, region, mirrored)

func _build_open_garage(front: Vector3, side: float) -> void:
	_box("GarageInterior", front + Vector3(-side * 2.2, 0.03, -0.33), Vector3(4.4, 0.06, 5.26))
	_box("GarageInterior", front + Vector3(-side * 4.36, 1.68, -0.33), Vector3(0.18, 3.36, 5.26))
	_box("DarkSteel", front + Vector3(-side * 2.15, 3.29, -0.33), Vector3(4.3, 0.14, 5.26))
	_box("Red", front + Vector3(-side * 2.5, 0.62, 1.35), Vector3(0.69, 1.24, 1.05))
	for drawer in range(1, 5):
		_box("Steel", front + Vector3(-side * 2.14, 0.28 + drawer * 0.18, 1.35),
			Vector3(0.035, 0.035, 0.84))
	var tyre := CylinderMesh.new()
	tyre.top_radius = 0.35
	tyre.bottom_radius = 0.35
	tyre.height = 0.24
	tyre.radial_segments = 12
	tyre.rings = 0
	for z in [-1.6,-0.83]:
		for tier in range(4):
			var center := front + Vector3(-side * 3.45, 0.14 + tier * 0.24, z)
			_builder("Rubber").append_from(tyre, 0, Transform3D(Basis.IDENTITY, center))
	var fixture := front + Vector3(-side * 1.65, 3.15, -0.33)
	_box("GarageFixture", fixture, Vector3(0.19, 0.08, 2.2))
	var lamp := SpotLight3D.new()
	lamp.light_color = Color("ffe4bb")
	lamp.light_energy = 2.0
	lamp.spot_range = 8.0
	lamp.spot_angle = 66.0
	lamp.position = fixture - Vector3.UP * 0.09
	lamp.rotation_degrees.x = -86.0
	lamp.rotation_degrees.y = side * 90.0
	_group.add_child(lamp)

func _bank_point(s: float, offset: float) -> Vector3:
	var frame := _frame(s)
	var p: Vector3 = frame.base+frame.out*offset
	var base: float = frame.base.y
	var distances := [0.0,6.0,12.0,30.0,55.0,85.0,100.0,112.0,125.0,180.0]
	var heights := [base,base,base-0.1,base-0.5,base-1.8,0.3,0.1,0.1,-0.1,-0.18]
	p.y = heights[-1]
	for i in range(distances.size()-1):
		if offset <= distances[i+1]:
			p.y = lerpf(heights[i],heights[i+1],clampf((offset-distances[i])/(distances[i+1]-distances[i]),0,1))
			break
	return p

func _build_earth_banks() -> void:
	_begin_group("GrassSlopes")
	var offsets := [0.0,6.0,12.0,30.0,55.0,85.0,100.0,112.0,125.0,180.0]
	var segments := ceili(_length/8.0)
	for i in range(segments):
		var a := float(i)/segments*_length
		var b := float(i+1)/segments*_length
		for j in range(offsets.size()-1):
			var material := "Asphalt" if j in [1,6] else "Grass"
			_triangle(material,_bank_point(a,offsets[j]),_bank_point(b,offsets[j]),_bank_point(b,offsets[j+1]))
			_triangle(material,_bank_point(a,offsets[j]),_bank_point(b,offsets[j+1]),_bank_point(a,offsets[j+1]))
	var profiles: Array = []
	for s in [500.0,1100.0,1650.0]:
		profiles.append([_bank_point(s,16.0),_bank_point(s,65.0),_bank_point(s,106.0)])
	_group.set_meta("validation_profiles",profiles)
	_commit("Grass")
	if not Engine.is_editor_hint(): _group.get_node("Asphalt").create_trimesh_collision()

func _build_press_box() -> void:
	_begin_group("ControlTower")
	# Broad lower glazing, a narrower upper storey and white end stair cores.
	_box("Cream",Vector3(300,35.8,5.79),Vector3(20,13.8,132))
	_box("Cream",Vector3(305,45.2,5.79),Vector3(17,5.0,94))
	for floor_index in range(3):
		var y := 29.3+floor_index*4.5
		_quad("Glass",Vector3(289.8,y,-59),Vector3(289.8,y,70.58),Vector3(288.6,y+3.6,70.58),Vector3(288.6,y+3.6,-59))
		_box("White",Vector3(289,y+3.95,5.79),Vector3(1.8,0.65,133))
		for z in range(-58,71,5):
			_beam("Steel",Vector3(289.7,y,z),Vector3(288.5,y+3.6,z),0.045)
	_box("Glass",Vector3(296.45,45.2,5.79),Vector3(0.08,3.6,91))
	_box("White",Vector3(304,48.0,5.79),Vector3(20,0.65,98))
	for z in [-46.0,-20.0,6.0,32.0,58.0]:
		var top := Vector3(305,57,z)
		_beam("Steel",Vector3(305,43,z),top,0.1)
		for row in range(2):
			_beam("DarkSteel",top+Vector3(0,row,-1.6),top+Vector3(0,row,1.6),0.06)
			for col in [-1.1,0.0,1.1]:
				_box("DarkSteel",top+Vector3(0,row,col),Vector3(0.65,0.6,0.8))
				_box("White",top+Vector3(-0.34,row,col),Vector3(0.06,0.45,0.65))
	for z in [-65.0,76.5]:
		_box("Cream",Vector3(311,23,z),Vector3(13,46,10))
		_box("Glass",Vector3(304.45,22,z),Vector3(0.08,38,3.4))
	for z in range(-52,66,13):
		for x in [294.0,307.0]:
			_beam("DarkSteel",Vector3(x,0,z),Vector3(x,29,z),0.28)
	# Access stairs rise from the tarmac applied to the graded terrain.
	for z in [-109.0,114.0]:
		for flight in range(6):
			var a := Vector3(306,flight*4.8+0.8,z)
			var b := Vector3(306,(flight+1)*4.8+0.8,z+(-8 if flight%2==0 else 8))
			_beam("Concrete",a,b,0.6)
			_beam("Steel",a+Vector3.UP,b+Vector3.UP,0.05)
	_label("NASHVILLE SUPERSPEEDWAY",Vector3(288,42.3,5.79),0.024,-PI/2)
	_commit()

func _build_paddock() -> void:
	_begin_group("Paddock")
	# Small fuel shelter, utility huts and pit-service equipment.
	_box("White",Vector3(96,4.7,275),Vector3(17,0.5,16))
	for x in [89.0,103.0]:
		for z in [269.0,281.0]: _beam("Steel",Vector3(x,0.12,z),Vector3(x,4.5,z),0.1)
	for z in [270.0,275.0,280.0]: _box("Red",Vector3(96,1.4,z),Vector3(1.1,2.5,1.0))
	# Mark a through route between the garages and the central service buildings.
	for z in range(-229, 248, 14):
		_box("Gold", Vector3(8.5, 0.133, z), Vector3(0.16, 0.014, 5.0))
	for z in [-191.0,-54.0,53.0,190.0]:
		for side in [-1.0,1.0]:
			var arrow := Vector3(8.5 + side * 4.0, 0.14, z)
			_box("White", arrow, Vector3(0.20, 0.014, 2.4))
			_triangle("White", arrow+Vector3(-0.65,0,side), arrow+Vector3(0,0,side*2.15),
				arrow+Vector3(0.65,0,side))
	# Keep the former south truck apron available for staging beside the through route.
	for z in range(110, 211, 10):
		_box("Gold", Vector3(-39.0, 0.133, z), Vector3(24.0, 0.014, 0.13))
	_box("Gold", Vector3(-51.0, 0.133, 160.0), Vector3(0.13, 0.014, 100.0))
	_commit()
	_build_garage_row("SouthGarageRow", Vector3(83, 0.12, 155), 168, 22, -1.0, [2,6,9,13], 0)
	_build_garage_row("NorthGarageRow", Vector3(83, 0.12, -155), 168, 22, -1.0, [1,5,8,12], 10)
	_build_garage_row("WestGarageRow", Vector3(-65, 0.12, -155), 156, 19, 1.0, [3,7,10], 4)
	_build_victory_lane()
	_build_media_compound()

func _build_victory_lane() -> void:
	_begin_group("VictoryLane")
	# Homestead's checkered plaza, raised podium and blue fascia, sized for Nashville's apron.
	for column in range(10):
		for row in range(18):
			var material := "PlazaLight" if (column + row) % 2 == 0 else "PlazaDark"
			var corner := Vector3(82.0 + column * 1.5, 0.138, -11.0 + row * 1.5)
			_quad(material, corner, corner+Vector3.BACK*1.5, corner+Vector3(1.5,0,1.5),
				corner+Vector3.RIGHT*1.5)
	_box("VictoryBlue", Vector3(77, 0.49, 2.5), Vector3(10, 0.72, 24))
	_box("PlazaLight", Vector3(77, 0.90, 2.5), Vector3(10.3, 0.14, 24.3))
	for step_index in range(4):
		var height := 0.21 * (step_index + 1)
		_box("Concrete", Vector3(79, 0.12 + height*0.5, 16.7-step_index*0.6),
			Vector3(3.2, height, 0.62))
	_box("VictoryBlue", Vector3(73, 2.71, 2.5), Vector3(0.32, 3.48, 23.8))
	for row in range(3):
		for column in range(19):
			if (row + column) % 2 == 0:
				_box("Blue", Vector3(73.18, 1.52+row*1.17, -8.3+column*1.2), Vector3(0.04, 1.17, 1.2))
	_box("VictoryBlue", Vector3(73.24, 2.86, 2.5), Vector3(0.12, 1.66, 14.8))
	_label("NASHVILLE SUPERSPEEDWAY", Vector3(73.32, 2.85, 2.5), 0.013, PI*0.5)
	for z in [-9.0,14.0]:
		_box("VictoryBlue", Vector3(73, 2.87, z), Vector3(0.7, 5.5, 0.76))
		_beam("Steel", Vector3(73,4.20,z), Vector3(83,5.52,z), 0.12)
		_box("GarageFixture", Vector3(76.5, 5.45, z*0.63+0.85), Vector3(1.7, 0.08, 0.24))
		_paddock_light(Vector3(76.5,5.38,z*0.63+0.85), Vector3(79.5,0.8,z*0.59+0.85), 2.7, 11.0)
	_box("White", Vector3(77.8, 5.70, 2.5), Vector3(12.4, 0.42, 26.0))
	_box("VictoryBlue", Vector3(84.04, 5.65, 2.5), Vector3(0.22, 0.9, 26.0))
	_label("VICTORY LANE", Vector3(84.17, 5.67, 2.5), 0.018, PI*0.5)
	for z in range(-9, 16, 3):
		_box("White", Vector3(97.2, 0.62, z), Vector3(0.12, 1.0, 0.12))
		if z < 15:
			_beam("Steel", Vector3(97.2,0.82,z), Vector3(97.2,0.82,z+3.0), 0.034)
	_commit()
	_add_media_crew([
		["CameraOperator", Vector3(87.8,0.138,-7.2), 1.80, Media.CAMERA_OPERATOR, false],
		["Photographer", Vector3(90.0,0.138,-4.5), 1.75, Media.PHOTOGRAPHER, true],
		["Photographer", Vector3(86.7,0.138,9.3), 1.78, Media.PHOTOGRAPHER, false],
		["CameraOperator", Vector3(90.8,0.138,11.0), 1.83, Media.CAMERA_OPERATOR, true],
		["PodiumOfficial", Vector3(77.8,0.97,10.7), 1.82, Media.CLIPBOARD, true],
		["PressCoordinator", Vector3(84.8,0.12,18.1), 1.76, Media.RADIO, true],
	])

func _build_media_compound() -> void:
	_begin_group("MediaCompound")
	_box("Cream", Vector3(47,3.1,5), Vector3(37,6,31))
	_box("Roof", Vector3(47,6.3,5), Vector3(39,0.5,33))
	_box("VictoryBlue", Vector3(65.56,5.42,5), Vector3(0.16,1.05,31))
	for z in range(-7,19,5):
		_box("Glass", Vector3(65.58,3.41,z), Vector3(0.12,2.3,4.75))
	for z in [-2.0,12.0]:
		_box("DarkSteel", Vector3(65.62,1.28,z), Vector3(0.14,2.28,1.9))
		_box("Roof", Vector3(66.16,2.72,z), Vector3(1.5,0.19,3.2))
	_box("VictoryBlue", Vector3(53,5.17,20.56), Vector3(22.0,1.06,0.16))
	_label("MEDIA CENTER", Vector3(53,5.17,20.67), 0.019, 0.0)
	_box("DarkSteel", Vector3(59.5,1.33,20.60), Vector3(2.85,2.42,0.20))
	_box("Glass", Vector3(59.5,1.84,20.72), Vector3(2.35,1.20,0.05))
	_box("Roof", Vector3(59.5,2.75,21.30), Vector3(4.05,0.22,1.65))
	for x in [46.0,50.0,54.0]:
		_box("Glass", Vector3(x,3.37,20.57), Vector3(3.55,1.42,0.13))
	_box("Cream", Vector3(-61,2.3,5), Vector3(30,4.4,28))
	_box("Roof", Vector3(-61,4.7,5), Vector3(32,0.45,30))
	_box("VictoryBlue", Vector3(-45.95,3.76,5), Vector3(0.16,0.76,26))
	_label("BROADCAST SERVICES", Vector3(-45.84,3.76,5), 0.013, PI*0.5)
	for z in [-2.0,12.0]:
		_box("GarageDoor", Vector3(-45.94,1.63,z), Vector3(0.16,3.02,6.0))
		for rib in range(1,15):
			_box("GarageRib", Vector3(-45.84,0.12+rib*0.20,z), Vector3(0.03,0.028,6.0))

	var production := Transporters.new()
	production.name = "ProductionTruck"
	production.placements.append(Transform3D(Basis(Vector3.UP, -PI*0.5), Vector3(56,0.12,30)))
	production.parking_liveries = [["TV PRODUCTION","556779"]]
	_group.add_child(production)
	for x in [50.5,54.5,58.5]:
		_box("Roof", Vector3(x,4.42,30), Vector3(1.45,0.42,1.72))
		_box("DarkSteel", Vector3(x,4.64,30), Vector3(1.16,0.034,1.5))
	_build_uplink_truck(Vector3(58,0.12,43), "SATELLITE UPLINK", "VictoryBlue", true)
	_build_uplink_truck(Vector3(62,0.12,55), "FIELD UNIT", "Red", false)
	for z in [24.0,36.5,49.0,61.0]:
		_box("Gold", Vector3(58,0.139,z), Vector3(24.0,0.02,0.13))
	_box("Gold", Vector3(46,0.139,42.5), Vector3(0.13,0.02,37))
	_box("DarkSteel", Vector3(46,0.33,26), Vector3(1.4,0.42,0.82))
	_box("DarkSteel", Vector3(46,0.33,53.8), Vector3(1.4,0.42,0.82))
	for z in [28.0,50.0]:
		_beam("Steel", Vector3(44,0.12,z), Vector3(44,5.6,z), 0.065)
		_box("GarageFixture", Vector3(44.34,5.6,z), Vector3(0.64,0.16,0.26))
		_paddock_light(Vector3(44.34,5.49,z), Vector3(52,0.15,z), 2.7, 14.0)
	_commit()
	_add_media_crew([
		["PressCoordinator", Vector3(60.9,0.12,22.9), 1.77, Media.RADIO, false],
		["ProductionAssistant", Vector3(65.0,0.12,34.4), 1.81, Media.CLIPBOARD, false],
		["CameraOperator", Vector3(67.0,0.12,35.8), 1.83, Media.CAMERA_OPERATOR, true],
		["UplinkTechnician", Vector3(54.0,0.12,46.6), 1.75, Media.RADIO, true],
		["Photographer", Vector3(68.7,0.12,51.8), 1.76, Media.PHOTOGRAPHER, true],
	])

func _add_media_crew(placements: Array) -> void:
	var crew := Node3D.new()
	crew.name = "MediaCrew"
	_group.add_child(crew)
	for slot in placements:
		Media.add_person_sprite(crew, slot[0], Media.STAFF, slot[1], slot[2], slot[3], slot[4])

func _build_uplink_truck(base: Vector3, lettering: String, stripe: String, satellite: bool) -> void:
	_box("Rubber", base+Vector3(0,0.77,0), Vector3(9.30,0.34,2.2))
	_box("White", base+Vector3(-1.30,2.21,0), Vector3(6.6,2.46,2.55))
	_box(stripe, base+Vector3(-1.32,1.44,0), Vector3(6.59,0.49,2.59))
	_box("White", base+Vector3(3.25,1.89,0), Vector3(2.48,2.31,2.4))
	_box("Glass", base+Vector3(4.50,2.40,0), Vector3(0.045,0.66,2.15))
	_box("Steel", base+Vector3(4.52,0.85,0), Vector3(0.18,0.19,2.45))
	_box("DarkSteel", base+Vector3(4.50,1.34,0), Vector3(0.055,0.40,1.28))
	_box("DarkSteel", base+Vector3(-4.62,2.01,0), Vector3(0.08,2.00,2.20))
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.47
	wheel.bottom_radius = 0.47
	wheel.height = 0.32
	wheel.radial_segments = 14
	wheel.rings = 0
	var hub := CylinderMesh.new()
	hub.top_radius = 0.25
	hub.bottom_radius = 0.25
	hub.height = 0.035
	hub.radial_segments = 10
	hub.rings = 0
	var wheel_basis := Basis(Vector3.RIGHT, PI*0.5)
	for side in [-1.0,1.0]:
		_box("Glass", base+Vector3(3.71,2.42,side*1.216), Vector3(1.04,0.64,0.03))
		_box("Steel", base+Vector3(4.12,2.44,side*1.34), Vector3(0.20,0.33,0.24))
		_box("White", base+Vector3(4.54,1.25,side*0.93), Vector3(0.06,0.23,0.36))
		_box("Red", base+Vector3(-4.68,1.03,side*0.96), Vector3(0.06,0.19,0.28))
		for x in [-2.72,3.28]:
			var center := base+Vector3(x,0.47,side*1.08)
			_builder("Rubber").append_from(wheel,0,Transform3D(wheel_basis,center))
			center.z += side*0.17
			_builder("Steel").append_from(hub,0,Transform3D(wheel_basis,center))
		_box("Steel", base+Vector3(-0.2,1.94,side*1.29), Vector3(2.9,0.13,0.05))
		_box(stripe, base+Vector3(-1.30,2.62,side*1.285), Vector3(5.85,0.66,0.035))
		_label(lettering, base+Vector3(-1.3,2.62,side*1.318), 0.010, 0.0 if side > 0 else PI)
	_box("Roof", base+Vector3(0.58,3.59,0), Vector3(1.5,0.31,1.48))
	var roof_mount := base+Vector3(-2.0,3.49,0)
	if satellite:
		_build_satellite_dish(roof_mount)
	else:
		_beam("Steel", roof_mount, roof_mount+Vector3.UP*2.7, 0.075)
		_beam("White", roof_mount+Vector3.UP*2.66, roof_mount+Vector3.UP*4.05, 0.038)
		_box("White", roof_mount+Vector3(0,3.12,0.19), Vector3(0.61,0.36,0.11))

func _build_satellite_dish(mount: Vector3) -> void:
	var center := mount + Vector3.UP*1.38
	var tilt := Basis(Vector3.BACK, -0.84) * Basis(Vector3.RIGHT, 0.31)
	_box("DarkSteel", mount+Vector3.UP*0.18, Vector3(1.3,0.36,1.3))
	_beam("Steel", mount+Vector3.UP*0.35, center, 0.13)
	for segment in range(24):
		var a := TAU*segment/24.0
		var b := TAU*(segment+1)/24.0
		var inner_a := center + tilt*Vector3(cos(a)*0.82,0.12,sin(a)*0.82)
		var inner_b := center + tilt*Vector3(cos(b)*0.82,0.12,sin(b)*0.82)
		var rim_a := center + tilt*Vector3(cos(a)*1.58,0.44,sin(a)*1.58)
		var rim_b := center + tilt*Vector3(cos(b)*1.58,0.44,sin(b)*1.58)
		_triangle("MediaDish", center, inner_a, inner_b)
		_triangle("MediaDish", inner_a, rim_a, rim_b)
		_triangle("MediaDish", inner_a, rim_b, inner_b)
	var feed := center+tilt*Vector3.UP*0.98
	for side in [-1.0,1.0]:
		_beam("Steel", center+tilt*Vector3(side*1.19,0.26,0), feed, 0.022)
	_box("DarkSteel", feed, Vector3(0.19,0.25,0.19), tilt)

func _paddock_light(origin: Vector3, target: Vector3, energy: float, reach: float) -> void:
	var lamp := SpotLight3D.new()
	lamp.light_color = Color("ffe6be")
	lamp.light_energy = energy
	lamp.spot_range = reach
	lamp.spot_angle = 60.0
	lamp.position = origin
	_group.add_child(lamp)
	lamp.look_at(to_global(target))

func _build_garage_row(row_name: String, base: Vector3, width: float, depth: float,
		paddock_side: float, vacant: Array[int], first_livery: int) -> void:
	_begin_group(row_name)
	_garage(base, width, depth)
	var transporters := Transporters.new()
	transporters.name = "ParkedTransporters"
	var trailer_pose := Basis(Vector3.UP, -paddock_side * PI * 0.5)
	var rear_edge := base.x + paddock_side * (depth * 0.5 + 11.5)
	var bay_center := rear_edge + paddock_side * 11.5
	var aisle_center := rear_edge + paddock_side * 31.0
	var drain_x := rear_edge - paddock_side * 2.85
	var bay_count := floori(width / 12.0)
	var first_bay_z := base.z - (bay_count - 1) * 5.5 + 0.5
	for bay in range(bay_count):
		var z := first_bay_z + bay * 11.0
		for lane_edge in [-3.1,3.1]:
			_box("White", Vector3(bay_center, 0.133, z + lane_edge), Vector3(23.0, 0.014, 0.14))
		_box("White", Vector3(rear_edge, 0.133, z), Vector3(0.14, 0.014, 6.2))
		if bay not in vacant:
			var x := bay_center + paddock_side * (0.4 - (bay % 3) * 0.42)
			transporters.placements.append(Transform3D(trailer_pose, Vector3(x, base.y, z)))
			transporters.parking_liveries.append(HAULER_LIVERIES[first_livery + transporters.placements.size() - 1])
	for z in range(int(base.z - width * 0.5 + 3.0), int(base.z + width * 0.5 + 2.0), 12):
		_box("Gold", Vector3(aisle_center, 0.133, z), Vector3(0.14, 0.014, 4.0))
	for offset in [-69.0,-35.0,-1.0,33.0,67.0]:
		var z: float = base.z + offset
		_box("DarkSteel", Vector3(drain_x, 0.133, z), Vector3(0.32, 0.014, 0.53))
		for bar in [-0.16,0.0,0.16]:
			_box("Steel", Vector3(drain_x, 0.144, z + bar), Vector3(0.28, 0.012, 0.035))
	_group.add_child(transporters)
	_commit()
	_build_garage_carts(base, width, depth)

func _build_garage_carts(base: Vector3, width: float, depth: float) -> void:
	var carts := UtilityCarts.new()
	carts.name = "GarageUtilityCarts"
	_group.add_child(carts)
	var teal: Array[Transform3D] = []
	var gold: Array[Transform3D] = []
	var first_bay_z := base.z - width*0.5 + 3.0
	var positive_face := base.x + depth*0.5
	var negative_face := base.x - depth*0.5
	# Carts park along the facade beside closed bays, leaving the doors and hauler aisles open.
	teal.append(Transform3D(Basis(Vector3.UP, PI), Vector3(positive_face+2.42, base.y, first_bay_z+34.4)))
	teal.append(Transform3D(Basis.IDENTITY, Vector3(negative_face-3.20, base.y, first_bay_z+95.0)))
	gold.append(Transform3D(Basis.IDENTITY, Vector3(positive_face+2.42, base.y, first_bay_z+142.4)))
	carts.build_utility_carts(teal, gold)

func _build_camping() -> void:
	var gravel := StandardMaterial3D.new()
	gravel.albedo_texture = preload("res://content/tracks/phoenix/textures/gravel_floor_diffuse.jpg")
	gravel.albedo_color = Color("9b9481")
	gravel.uv1_scale = Vector3(3.0,7.0,1.0)
	gravel.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	gravel.roughness = 1.0
	_materials["CampingGravel"] = gravel
	_camp_glow = StandardMaterial3D.new()
	_camp_glow.albedo_color = Color("6b492f")
	_camp_glow.emission_enabled = true
	_camp_glow.emission = Color("ffc886")
	_camp_glow.emission_energy_multiplier = 0.38
	_materials["CamperGlow"] = _camp_glow
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("bc9175")
	skin.roughness = 1.0
	_materials["CampSkin"] = skin

	var factory := RVs.new()
	var models: Array[ArrayMesh] = []
	for variant in range(RVs.MODEL_NAMES.size()):
		models.append(factory.make_rv(variant))
	factory.free()
	_build_infield_campsites(models)
	_build_outer_campsites(models)

func _build_infield_campsites(models: Array[ArrayMesh]) -> void:
	_begin_group("BackstretchCampsites")
	var variants: Array = [[],[],[],[],[]]
	var pad_y := 0.12 + CAMP_PAD_LIFT
	for slot in range(INFIELD_CAMP_SITE_Z.size()):
		var z: float = INFIELD_CAMP_SITE_Z[slot]
		# Short gravel pads lead directly off the existing paved infield service road.
		_quad("CampingGravel", Vector3(-167.08,pad_y,z-4.9), Vector3(-167.08,pad_y,z+4.9),
			Vector3(-146.0,pad_y,z+4.9), Vector3(-146.0,pad_y,z-4.9))
		if slot in [4,8,13,18]:
			continue
		var variant := (slot*3+1) % RVs.MODEL_NAMES.size()
		var yaw := PI*0.5 if slot % 3 != 1 else -PI*0.5
		yaw += (slot % 3 - 1) * 0.075
		var pose := Transform3D(Basis(Vector3.UP,yaw), Vector3(-157.5+float(slot%3)*0.7,pad_y,z))
		variants[variant].append(pose)
		if slot in [0,3,9,12,15,19]:
			_build_occupied_campsite(pose)
	_commit_campsites(models, variants)

func _build_outer_campsites(models: Array[ArrayMesh]) -> void:
	_begin_group("OuterBackstretchCampsites")
	var variants: Array = [[],[],[],[],[]]
	var pad_lift := Vector3.UP*CAMP_PAD_LIFT
	for cluster in range(OUTER_CAMP_STARTS.size()):
		for site in range(6):
			var station: float = OUTER_CAMP_STARTS[cluster] + site*13.0
			var before := station - 4.9
			var after := station + 4.9
			# The pad meets the inner edge of the offset 100–112 m perimeter road.
			_quad("CampingGravel", _bank_point(before,85.0)+pad_lift,
				_bank_point(before,100.0)+pad_lift, _bank_point(after,100.0)+pad_lift,
				_bank_point(after,85.0)+pad_lift)
			var slot := cluster*6 + site
			if slot in [2,10,19,25]:
				continue
			var depth := (_bank_point(station,100.0)-_bank_point(station,85.0)).normalized()
			var tangent := Vector3(depth.z,0,-depth.x).normalized()
			var ground := Basis(tangent,depth.cross(tangent),depth)
			var yaw := PI if slot%4 != 1 else 0.0
			yaw += (slot%3 - 1)*0.065
			var pose := Transform3D(ground * Basis(Vector3.UP,yaw),
				_bank_point(station,92.35+0.25*(slot%3)) + pad_lift)
			var variant := (slot*3+2) % models.size()
			variants[variant].append(pose)
			if slot in [1,8,13,22,28]:
				_build_occupied_campsite(pose)
	_commit_campsites(models, variants)

func _commit_campsites(models: Array[ArrayMesh], variants: Array) -> void:
	for variant in range(models.size()):
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = models[variant]
		batch.instance_count = variants[variant].size()
		for i in range(batch.instance_count):
			batch.set_instance_transform(i,variants[variant][i])
		var model := MultiMeshInstance3D.new()
		model.name = RVs.MODEL_NAMES[variant]
		model.multimesh = batch
		_group.add_child(model)
	_commit()
	_group.get_node("CampingGravel").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_occupied_campsite(pose: Transform3D) -> void:
	for side in [-1.0,1.0]:
		_box("CamperGlow", pose*Vector3(side*1.315,2.25,0.15), Vector3(0.012,0.51,0.83), pose.basis)
	_box("CamperGlow", pose*Vector3(1.33,2.76,-1.55), Vector3(0.08,0.15,0.23), pose.basis)
	var porch := OmniLight3D.new()
	porch.position = pose*Vector3(1.58,2.66,-1.55)
	porch.light_color = Color("ffce93")
	porch.light_energy = 0.43
	porch.omni_range = 4.8
	_group.add_child(porch)
	_camp_lights.append(porch)
	_build_camp_spectator(pose*Vector3(3.32,0,-2.36), pose.basis, "Red", "Cream")
	_build_camp_spectator(pose*Vector3(3.01,0,2.55), pose.basis.rotated(Vector3.UP,0.55), "Gold", "Bark")

func _build_camp_spectator(foot: Vector3, basis: Basis, shirt: String, hat: String) -> void:
	_box(shirt, foot+Vector3.UP*1.19, Vector3(0.43,0.58,0.24), basis)
	_box("CampSkin", foot+Vector3.UP*1.62, Vector3(0.22,0.24,0.21), basis)
	_box(hat, foot+basis*Vector3(0,1.76,-0.025), Vector3(0.24,0.07,0.28), basis)
	for side in [-1.0,1.0]:
		_box("DarkSteel", foot+basis*Vector3(side*0.11,0.43,0), Vector3(0.16,0.86,0.21), basis)
		_box(shirt, foot+basis*Vector3(side*0.27,1.28,0), Vector3(0.13,0.35,0.18), basis)
		_box("CampSkin", foot+basis*Vector3(side*0.27,1.02,-0.02), Vector3(0.11,0.22,0.12), basis)

func _build_water_tower() -> void:
	_begin_group("WaterTower")
	# Concrete pedestal and white cylindrical tank visible in the original aerial.
	var base := Vector3(-405,-0.15,-555)
	for spec in [["Concrete",7.2,8.4,39.0,19.5],["White",16.5,8.0,7.0,42.5],["White",16.5,16.5,14.0,53.0],["White",0.7,16.5,2.0,61.0]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = spec[1]
		mesh.bottom_radius = spec[2]
		mesh.height = spec[3]
		mesh.radial_segments = 40
		mesh.material = _materials[spec[0]]
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.position = base+Vector3.UP*spec[4]
		_group.add_child(instance)
	_box("Asphalt",base+Vector3.UP*0.08,Vector3(53,0.1,48))
	for y in range(0,61,3):
		_beam("Steel",base+Vector3(7.7,y,-0.7),base+Vector3(7.7,y,0.7),0.045)
	for z in [-0.7,0.7]: _beam("Steel",base+Vector3(7.7,0,z),base+Vector3(7.7,60,z),0.055)
	_commit()

func _build_lights(floodlights: Floodlights) -> void:
	_begin_group("TrackLighting")
	_materials["LampFaces"] = floodlights.lamp_faces
	for i in range(30):
		var s := float(i)/30.0*_length
		var frame := _frame(s)
		var base := _bank_point(s,7.0)
		var outward: Vector3 = frame.out
		var head := base + Vector3.UP * 30.0
		_build_light_bank(base, head, outward, false)
		floodlights.add_bank(head, frame.base - outward * 12.0, outward, false)
	# Light pit road from the garage eaves and the victory-lane canopy.
	for z in [-225.0, -175.0, -125.0, -75.0, -5.0, 15.0, 75.0, 125.0, 175.0, 225.0]:
		var roof_y := 5.6 if absf(z) < 20.0 else 4.65
		var base := Vector3(93.7, roof_y, z)
		var head := base + Vector3.UP * 1.55
		_build_light_bank(base, head, Vector3.LEFT, true)
		floodlights.add_bank(head, Vector3(117.5, 0.8, z), Vector3.LEFT, true)
	_commit()

func _build_light_bank(base: Vector3, head: Vector3, outward: Vector3, pit: bool) -> void:
	_beam("Steel", base, head, 0.11 if pit else 0.16)
	if not pit:
		_box("Concrete", base + Vector3.UP * 0.5, Vector3(1.0, 1.0, 1.0))
	var across := Vector3(outward.z, 0, -outward.x)
	var aim := (outward + Vector3.UP * 0.56).normalized()
	var basis := Basis(across, aim.cross(across), aim)
	for row in range(1 if pit else 2):
		var rail := head + Vector3.UP * row
		_beam("DarkSteel", rail - across * 1.6, rail + across * 1.6, 0.075)
		for col in [-1.1, 0.0, 1.1]:
			var lamp: Vector3 = rail + across * col
			_box("DarkSteel", lamp, Vector3(0.8, 0.6, 0.65), basis)
			_box("LampFaces", lamp - aim * 0.34, Vector3(0.65, 0.45, 0.06), basis)

func _build_trees() -> void:
	var forest := Node3D.new()
	forest.name = "DistantTrees"
	add_child(forest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2001
	var poses: Array[Transform3D] = []
	for i in range(1800):
		var angle := rng.randf_range(-PI,PI)
		var spread := rng.randf_range(1.0,1.65)
		var p := Vector3(cos(angle)*660*spread,-0.15,sin(angle)*850*spread)
		# The front of the facility is open grass parking, not woodland.
		if p.x > 600 and absf(p.z) < 420: continue
		var height := rng.randf_range(12.0,22.0)
		poses.append(Transform3D(Basis.IDENTITY.scaled(Vector3(height*0.75,height,height*0.75)),p))
	for layer in range(3):
		var mesh: PrimitiveMesh
		if layer == 0:
			var trunk := CylinderMesh.new()
			trunk.top_radius = 0.035
			trunk.bottom_radius = 0.06
			trunk.height = 0.5
			trunk.radial_segments = 5
			mesh = trunk
		else:
			var crown := SphereMesh.new()
			crown.radius = 0.58 if layer == 1 else 0.44
			crown.height = 0.62 if layer == 1 else 0.53
			crown.radial_segments = 7
			crown.rings = 3
			mesh = crown
		mesh.material = _materials[["Bark","Foliage","Leaves"][layer]]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = poses.size()
		for i in range(poses.size()):
			var pose := poses[i]
			pose.origin += Vector3.UP*pose.basis.y.length()*[0.25,0.57,0.80][layer]
			multimesh.set_instance_transform(i,pose)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		forest.add_child(instance)
