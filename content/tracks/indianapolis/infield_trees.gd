@tool
extends "res://content/tracks/indianapolis/backstretch_trees.gd"
## Loose planting behind the backstraight spectator bank, on the infield side.
const BANK = preload("res://content/tracks/indianapolis/spectator_bank.gd")
# Plantings between the eighth and tenth holes and along the course's east edge.
const GOLF_TREES := [
	Vector2(-319,-170), Vector2(-291,-184), Vector2(-268,-199), Vector2(-244,-211),
	Vector2(-217,-221), Vector2(-185,-232), Vector2(-158,-230), Vector2(-131,-235),
	Vector2(-109,-235), Vector2(-82,-245), Vector2(-59,-248), Vector2(-42,-243),
	Vector2(31,-204), Vector2(32,-178), Vector2(44,-169), Vector2(53,-186),
	Vector2(60,-155), Vector2(73,-165), Vector2(83,-174), Vector2(94,-160),
	Vector2(103,-176), Vector2(118,-168), Vector2(124,-151),
	Vector2(145,-275), Vector2(165,-278), Vector2(188,-287), Vector2(226,-273),
	Vector2(245,-257), Vector2(254,-269), Vector2(269,-272),
]
var start_m := 0.0
var end_m := 0.0

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in data.strips:
		if strip.name == "RacingSurface": road = strip.rows
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/reference_paths.json"))
	start_m = reference.bank_turn_sections[1][1]+335.0
	end_m = reference.bank_turn_sections[2][0]-30.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 20010527
	var groups: Array = []
	for i in range(10): groups.append([])
	for site in range(36):
		var s := lerpf(start_m,end_m,float(site)/35)+rng.randf_range(-3,3)
		var count := 2 if site%4 == 1 else 1
		for member in range(count):
			var distance := s+member*rng.randf_range(6,10)
			# Keep crowns behind the bank's 64 m rear toe, leaving an open strip
			# for spectators. Stagger the clusters deeper into the infield.
			var setback := BANK.TOE_OFFSET+BANK.WIDTH+rng.randf_range(13,27)+member*8
			var variant := (site+member*3)%10
			var scale_factor := rng.randf_range(.9,1.2)
			var transform := Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3.ONE*scale_factor),_position(distance,setback))
			if transform.origin.x > -350.0 and transform.origin.x < 320.0:
				continue
			groups[variant].append(transform)
			placements.append(transform)
	for i in range(GOLF_TREES.size()):
		var point: Vector2 = GOLF_TREES[i]
		var scale_factor := rng.randf_range(0.52, 0.88)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * scale_factor)
		var transform := Transform3D(basis, Vector3(point.x, -.19, point.y))
		groups[i % groups.size()].append(transform)
		placements.append(transform)
	# Reuse the ten meshes already built by the outside planting when present.
	var outside := get_parent().get_node_or_null("BackstretchTrees")
	for i in range(10):
		var batch := MultiMeshInstance3D.new()
		batch.name = TREE_NAMES[i]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		var source: MultiMeshInstance3D = outside.get_node_or_null(TREE_NAMES[i]) if outside != null else null
		multi.mesh = source.multimesh.mesh if source != null else make_tree(i)
		multi.instance_count = groups[i].size()
		for j in range(multi.instance_count): multi.set_instance_transform(j,groups[i][j])
		batch.multimesh = multi
		add_child(batch)

func _position(s: float, setback: float) -> Vector3:
	var at := s/4023.36*(road.size()-1)
	var i := int(at)
	var edge := _v(road[i][-1]).lerp(_v(road[i+1][-1]),at-i)
	var outer := _v(road[i][0]).lerp(_v(road[i+1][0]),at-i)
	var inward := (edge-outer)*Vector3(1,0,1)
	var point := edge+inward.normalized()*setback
	point.y = -.19
	return point
