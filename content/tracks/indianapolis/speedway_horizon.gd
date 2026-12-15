@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Low-detail surroundings based on the period aerial. +X is south, +Z is west.

const GRADE := -0.19
const TREE_MODEL = preload("res://content/tracks/mile_oval/trees/trees.gd")
const TREE_VARIANTS := [0, 2, 4, 5]
const EAST_AVENUES := [-822.0, -919.0, -1019.0, -1119.0, -1226.0, -1343.0, -1454.0, -1563.0]
# West 21st, 20th, 19th, 17th and 16th Street, from north to south.
const CROSS_STREETS := [5.0, 216.0, 417.0, 620.0, 822.0]
const RAIL_Z := -762.0
const WOODLOTS := [
	# Georgetown Road and the residential blocks west of the grandstands.
	[Vector2(-850, 610), Vector2(-190, 590), 31],
	[Vector2(-135, 560), Vector2(510, 598), 32],
	[Vector2(470, 713), Vector2(880, 694), 23],
	[Vector2(-1050, 855), Vector2(920, 913), 52],
	# Broken tree cover behind the east-side fairways and surrounding grounds.
	[Vector2(-880, -705), Vector2(-385, -727), 24],
	[Vector2(-285, -817), Vector2(-48, -838), 16],
	[Vector2(305, -706), Vector2(775, -714), 25],
	[Vector2(-1050, -985), Vector2(-52, -1080), 35],
	# North and south perimeter planting with breaks at roads and paved lots.
	[Vector2(-981, -502), Vector2(-1020, -92), 22],
	[Vector2(-1050, 165), Vector2(-969, 554), 21],
	[Vector2(953, -520), Vector2(997, -147), 25],
	[Vector2(984, 150), Vector2(1050, 582), 26],
]
const HOUSE_ROWS := [
	[Vector2(-750, 520), Vector2(-220, 516), 24],
	[Vector2(-130, 506), Vector2(360, 511), 22],
	[Vector2(438, 532), Vector2(793, 569), 17],
	[Vector2(-602, 682), Vector2(349, 691), 36],
	[Vector2(877, -594), Vector2(915, -188), 17],
	[Vector2(929, 155), Vector2(929, 505), 16],
]

@export var east_neighborhood := false

func _ready() -> void:
	_material("Siding", "b3aca0", true)
	_material("Brick", "988475", true)
	_material("LightShingles", "84827c")
	_material("DarkShingles", "5f6261")
	_material("Windows", "434f53")
	_material("LocalRoad", "666763")
	_material("Driveways", "8b8980")
	_material("WarehouseSiding", "b1b1a9")
	_material("WarehouseRoof", "858d89")

	var rng := RandomNumberGenerator.new()
	if east_neighborhood:
		rng.seed = 20032116
		_build_east_neighborhood(rng)
	else:
		rng.seed = 20010527
		_build_woodlots(rng)
		for row in HOUSE_ROWS:
			_build_house_row(row[0], row[1], row[2], rng)
		_warehouse(Vector2(-925, -33), Vector3(76, 8, 41), 0.06)
		_warehouse(Vector2(-988, 56), Vector3(46, 7, 45), 0.06)
		_warehouse(Vector2(-1008, 113), Vector3(68, 6, 32), 0.06)
		_warehouse(Vector2(970, -73), Vector3(39, 5, 23), -0.04)
		_warehouse(Vector2(957, 52), Vector3(58, 6, 32), -0.04)
		# Secondary streets and service buildings beyond the oval's short chutes.
		_build_house_row(Vector2(-950,238),Vector2(-920,550),15,rng)
		_build_house_row(Vector2(1014,-492),Vector2(1017,-175),16,rng)
		_build_house_row(Vector2(-741,804),Vector2(610,807),58,rng)
		for site in [Vector2(-937,-153),Vector2(-923,168),Vector2(906,112),Vector2(921,-103)]:
			_warehouse(site,Vector3(26,5.4,18),.02)
		var trees: Array[Array] = [[],[],[],[]]
		for row in [[Vector2(-745,459),Vector2(715,462),102],
				[Vector2(860,-417),Vector2(860,-166),30],
				[Vector2(-899,-328),Vector2(-898,277),53]]:
			_plant_woodlot(row[0],row[1],row[2],trees,rng)
		_add_tree_batches(_tree_meshes(),trees,"Perimeter")
	_finish()
	for instance: GeometryInstance3D in get_children():
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _tree_meshes() -> Array[Mesh]:
	var tree_model := TREE_MODEL.new()
	var meshes: Array[Mesh] = []
	for variant in TREE_VARIANTS:
		meshes.append(tree_model.make_tree(variant, true))
	tree_model.free()
	return meshes

func _build_woodlots(rng: RandomNumberGenerator) -> void:
	var meshes := _tree_meshes()
	# Share tree meshes across the four sides, with separate culling bounds.
	var first := 0
	for count in [4, 4, 2, 2]:
		var groups: Array[Array] = [[], [], [], []]
		for i in range(first, first + count):
			var stand: Array = WOODLOTS[i]
			_plant_woodlot(stand[0], stand[1], stand[2], groups, rng)
		_add_tree_batches(meshes, groups, "Woodlot%d" % first)
		first += count

func _add_tree_batches(meshes: Array[Mesh], groups: Array[Array], label: String) -> void:
	for i in range(meshes.size()):
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes[i]
		multi.instance_count = groups[i].size()
		for j in range(multi.instance_count):
			multi.set_instance_transform(j, groups[i][j])
		var batch := MultiMeshInstance3D.new()
		batch.name = "%sTree%d" % [label, i]
		batch.multimesh = multi
		add_child(batch)

func _build_east_neighborhood(rng: RandomNumberGenerator) -> void:
	_material("Arterial", "646767")
	_material("Sidewalks", "9c9b8e")
	_material("CentreLine", "b6a36a")
	_material("RailBed", "68675c")
	_material("Rails", "7c7771")
	_material("RearLanes", "77746a")
	_material("BrownShingles", "76695d")
	var west: float = EAST_AVENUES[0]
	var east: float = EAST_AVENUES[-1]
	for avenue in EAST_AVENUES:
		_pave("LocalRoad", Vector2(_east_x(CROSS_STREETS[0], avenue), avenue),
			Vector2(_east_x(CROSS_STREETS[-1], avenue), avenue), 6.6, 0.14)
		for side in [-1.0, 1.0]:
			var z: float = avenue + side * 4.9
			for row in range(CROSS_STREETS.size() - 1):
				var north := _east_x(CROSS_STREETS[row], z) + 4.0
				var south := _east_x(CROSS_STREETS[row + 1], z) - (7.0 if row == CROSS_STREETS.size() - 2 else 4.0)
				_pave("Sidewalks", Vector2(north, z), Vector2(south, z), 1.3, 0.17)
	for street in CROSS_STREETS.slice(0, -1):
		var start_z: float = west + 4.0
		_pave("LocalRoad", Vector2(_east_x(street, start_z), start_z), Vector2(_east_x(street, east - 36.0), east - 36.0), 7.2, 0.15)
	# West 16th Street is the wider route south of the houses.
	var arterial_start := Vector2(_east_x(CROSS_STREETS[-1], -750.0), -750.0)
	var arterial_end := Vector2(_east_x(CROSS_STREETS[-1], east - 90.0), east - 90.0)
	_pave("Arterial", arterial_start, arterial_end, 13.0, 0.19)
	for i in range(1, 23):
		var center := arterial_start.lerp(arterial_end, i / 23.0)
		var along := arterial_start.direction_to(arterial_end)
		_pave("CentreLine", center - along * 4.5, center + along * 4.5, 0.2, 0.21)

	var meshes := _tree_meshes()
	for row in range(CROSS_STREETS.size() - 1):
		var yard_trees: Array[Array] = [[], [], [], []]
		for col in range(EAST_AVENUES.size() - 1):
			var near_z: float = EAST_AVENUES[col]
			var far_z: float = EAST_AVENUES[col + 1]
			var north: float = CROSS_STREETS[row]
			var south: float = CROSS_STREETS[row + 1]
			var rear_lane := (row + col) % 4 != 1
			if rear_lane:
				var middle := (near_z + far_z) * 0.5
				var south_end := _east_x(south, middle) - (9.0 if row == CROSS_STREETS.size() - 2 else 4.0)
				_pave("RearLanes", Vector2(_east_x(north, middle) + 4.0, middle),
					Vector2(south_end, middle), 2.4, 0.105)
			_build_east_lots(north, south, near_z, -1.0, rear_lane, yard_trees, rng)
			_build_east_lots(north, south, far_z, 1.0, rear_lane, yard_trees, rng)
		_add_tree_batches(meshes, yard_trees, "YardRow%d" % row)
	_build_rail_edge()

func _build_east_lots(north: float, south: float, avenue: float, side: float, rear_lane: bool,
		yard_trees: Array[Array], rng: RandomNumberGenerator) -> void:
	var lots := floori((south - north - 20.0) / 17.6)
	for i in range(lots):
		if rng.randf() < 0.095:
			continue
		var z := avenue + side * rng.randf_range(15.0, 23.0)
		var x := _east_x(lerpf(north + 12.0, south - 12.0, (i + 0.5) / lots), z)
		var point := Vector2(x, z)
		var dimensions := Vector3(rng.randf_range(7.5, 11.6), rng.randf_range(3.0, 4.4), rng.randf_range(7.5, 12.8))
		if i % 8 == 3:
			dimensions.y += 1.55
		var drive_x := x + dimensions.x * 0.29
		_pave("Driveways", Vector2(drive_x, avenue + side * 2.8), Vector2(drive_x, z), 2.55, 0.18)
		_house(point, rng.randf_range(-0.035, 0.035), dimensions, rng.randi_range(0, 11))
		if rear_lane and i % 4 == 2:
			var garage := Vector2(x + rng.randf_range(-3.0, 3.0), avenue + side * 36.0)
			_house(garage, PI * 0.5, Vector3(5.5, 2.25, 4.8), i)
		if rng.randf() < 0.44:
			var tree := Vector3(x + rng.randf_range(-7.0, 7.0), GRADE, z + side * rng.randf_range(8.0, 19.0))
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.48, 0.91))
			yard_trees[rng.randi_range(0, yard_trees.size() - 1)].append(Transform3D(basis, tree))

func _build_rail_edge() -> void:
	# Rail corridor and light-industrial strip between the course and North Luett Avenue.
	_pave("RailBed", Vector2(-315.0, RAIL_Z), Vector2(1020.0, RAIL_Z), 5.2, 0.11)
	for side in [-1.0, 1.0]:
		var z: float = RAIL_Z + side * 0.72
		_pave("Rails", Vector2(-315.0, z), Vector2(1020.0, z), 0.14, 0.13)
	for site in [Vector2(234, -791), Vector2(396, -790), Vector2(548, -786), Vector2(734, -793)]:
		_pave("Driveways", site + Vector2(0, 10.0), site - Vector2(0, 20.0), 13.0, 0.12)
		_warehouse(site, Vector3(36.0, 5.2, 17.0), 0.0)

func _east_x(x: float, z: float) -> float:
	return x + (z - float(EAST_AVENUES[0])) * 0.018

func _pave(key: String, start: Vector2, end: Vector2, width: float, height: float) -> void:
	var center := (start + end) * 0.5
	var angle := (end - start).angle()
	_placement = Transform3D(Basis(Vector3.UP, -angle), Vector3(center.x, height - 0.04, center.y))
	_box(key, Vector3.ZERO, Vector3(start.distance_to(end), 0.08, width))

func _plant_woodlot(start: Vector2, end: Vector2, count: int, groups: Array[Array], rng: RandomNumberGenerator) -> void:
	var along := start.direction_to(end)
	var across := along.orthogonal()
	for i in range(count):
		var point := start.lerp(end, float(i) / (count - 1))
		point += along * rng.randf_range(-11.0, 11.0) + across * (18.0 * sin(i * 0.43) + rng.randf_range(-20.0, 20.0))
		var scale_factor := rng.randf_range(0.73, 1.14)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * scale_factor)
		groups[rng.randi_range(0, groups.size() - 1)].append(Transform3D(basis, Vector3(point.x, GRADE, point.y)))

func _build_house_row(start: Vector2, end: Vector2, count: int, rng: RandomNumberGenerator) -> void:
	var along := start.direction_to(end)
	var side := along.orthogonal()
	var road_center := (start + end) * 0.5 + side * 17.0
	_placement = Transform3D(Basis(Vector3.UP, -along.angle()), Vector3(road_center.x, GRADE + 0.12, road_center.y))
	_box("LocalRoad", Vector3.ZERO, Vector3(start.distance_to(end) + 10.0, 0.12, 6.5))
	for i in range(count):
		if i % 9 == 4 or rng.randf() < 0.10:
			continue
		var point := start.lerp(end, float(i) / (count - 1)) + side * rng.randf_range(-7.0, 7.0)
		var heading := -along.angle() + rng.randf_range(-0.045, 0.045)
		var size := Vector3(rng.randf_range(8.0, 13.0), rng.randf_range(3.2, 5.2), rng.randf_range(7.0, 10.0))
		var driveway_end := start + along * (point - start).dot(along) + side * 17.0
		var drive := point.lerp(driveway_end, 0.5) + along * size.x * 0.31
		_placement = Transform3D(Basis(Vector3.UP, -along.angle()), Vector3(drive.x, GRADE + 0.08, drive.y))
		_box("Driveways", Vector3.ZERO, Vector3(2.4, 0.08, point.distance_to(driveway_end)))
		_house(point, heading, size, i)

func _house(point: Vector2, heading: float, size: Vector3, index: int) -> void:
	_placement = Transform3D(Basis(Vector3.UP, heading), Vector3(point.x, GRADE, point.y))
	var siding := "Brick" if index % 4 == 1 else "Siding"
	var roof := "LightShingles" if index % 3 == 0 else "DarkShingles"
	if east_neighborhood and index % 5 == 1:
		roof = "BrownShingles"
	_box(siding, Vector3.UP * size.y * 0.5, size)
	var rise := size.z * 0.24
	var tilt := atan2(rise, size.z * 0.5)
	for side in [-1.0, 1.0]:
		var center := Vector3(0, size.y + rise * 0.5, side * size.z * 0.25)
		var roof_size := Vector3(size.x + 0.8, 0.14, size.z * 0.5 / cos(tilt) + 0.5)
		_box(roof, center, roof_size, Basis(Vector3.RIGHT, side * tilt))
		var x: float = side * size.x * 0.5
		var gable := _surface(siding)
		gable.set_normal(_placement.basis.x * side)
		for p in [Vector3(x, size.y, -size.z * 0.5), Vector3(x, size.y + rise, 0), Vector3(x, size.y, size.z * 0.5)]:
			gable.add_vertex(_placement * p)
		var front: float = side * (size.z * 0.5 + 0.025)
		for offset in [-0.28, 0.24]:
			_box("Windows", Vector3(size.x * offset, size.y * 0.55, front), Vector3(1.3, 0.9, 0.06))

func _warehouse(point: Vector2, size: Vector3, heading: float) -> void:
	_placement = Transform3D(Basis(Vector3.UP, heading), Vector3(point.x, GRADE, point.y))
	_box("WarehouseSiding", Vector3.UP * size.y * 0.5, size)
	_box("WarehouseRoof", Vector3.UP * size.y, Vector3(size.x + 0.5, 0.38, size.z + 0.5))
