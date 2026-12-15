extends SceneTree
## Build the actual strip meshes and check their visual attributes against the
## source geometry. Run headless, optionally passing track IDs after --.
const TRACKS := [
	"atlanta", "chicagoland", "gateway", "homestead", "indianapolis", "kansas",
	"kentucky", "michigan", "nashville", "phoenix", "pikes_peak", "richmond", "texas",
]
const QUAD := [
	Vector2i(0,0), Vector2i(1,1), Vector2i(1,0),
	Vector2i(0,0), Vector2i(0,1), Vector2i(1,1),
]
const ROAD_TEXTURES := ["aggregate", "asphalt_texture", "aggregate_scan", "road_grain", "finish_texture"]
const WALL_TEXTURES := ["concrete", "concrete_texture", "concrete_color", "wall_grain", "finish_texture"]
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var selected := OS.get_cmdline_user_args()
	var count := 0
	for id: String in TRACKS:
		if not selected.is_empty() and not selected.has(id):
			continue
		var folder := "res://content/tracks/%s/" % id
		var host := Node3D.new()
		root.add_child(host)
		var track := (load(folder+"scenes/track.tscn") as PackedScene).instantiate()
		host.add_child(track)
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder+"geometry.json"))
		var previous := failures.size()
		var checked := 0
		for strip in data.strips:
			if strip.name in ["RacingSurface", "OuterWall"]:
				check_strip(id, track, strip)
				checked += 1
			elif str(strip.name).begins_with("PitWall") or strip.name in ["InnerWall", "InnerPitWall"]:
				check_clean_wall(id, track, strip.name)
		if checked != 2:
			failures.append(id+" missing surface or wall data")
		var grass_node := "PitOutGrass" if id == "phoenix" else "Ground"
		var grass := track.get_node_or_null(grass_node) as MeshInstance3D
		var material := grass.get_active_material(0) as ShaderMaterial if grass else null
		var sampler := "grass_texture" if id in ["kansas", "richmond", "nashville"] else "turf_detail"
		if not material or not material.get_shader_parameter(sampler) is Texture2D:
			failures.append(id+" missing grass detail on "+grass_node)
		print(id, " surfaces ", "PASS" if previous == failures.size() else "FAIL")
		count += 1
		host.free()
		await process_frame
	if count == 0:
		failures.append("No matching tracks")
	for failure in failures:
		push_error(failure)
	print("Track surfaces checked ", count, ", failures ", failures.size())
	quit(0 if failures.is_empty() else 1)

func check_strip(id: String, track: Node, strip: Dictionary) -> void:
	var label := id + "/" + str(strip.name)
	var node := track.get_node_or_null(strip.name) as MeshInstance3D
	if not node or not node.get_active_material(0) is ShaderMaterial:
		failures.append(label+" missing surface shader")
		return
	var rows: Array = strip.rows
	var arrays := node.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var profile = arrays[Mesh.ARRAY_TEX_UV2]
	var columns: int = rows[0].size()-1
	var outer: bool = strip.name == "OuterWall"
	var material := node.get_active_material(0) as ShaderMaterial
	var textured := false
	for sampler in (WALL_TEXTURES if outer else ROAD_TEXTURES):
		if material.get_shader_parameter(sampler) is Texture2D:
			textured = true
			break
	if not textured:
		failures.append(label+" missing texture")
	if vertices.size() != (rows.size()-1)*columns*6:
		failures.append(label+" triangle count changed")
		return
	if outer and (profile == null or profile.size() != vertices.size()):
		failures.append(label+" missing contact mask")
		return
	var max_turn := 0.0
	for i in range(rows.size()-1):
		for j in range(columns):
			for k in range(6):
				var corner: Vector2i = QUAD[k]
				var v: Array = rows[i+corner.x][j+corner.y]
				var index := (i*columns+j)*6+k
				if vertices[index].distance_to(Vector3(v[0],v[1],v[2])) > .001:
					failures.append(label+" changed vertex order or position at %d" % index)
					return
				if outer:
					var contact: Vector2 = profile[index]
					if (contact.y >= .5) != (j == 1) or contact.x < 0 or contact.x > 1:
						failures.append(label+" wrong tyre contact mask at %d" % index)
						return
					if j == 1 and (contact.y < 1 or contact.y > 2):
						failures.append(label+" invalid turn weight at %d" % index)
						return
					max_turn = maxf(max_turn,contact.y)
	if outer and max_turn <= 1.1:
		failures.append(label+" no turn weighting")

func check_clean_wall(id: String, track: Node, label: String) -> void:
	var node := track.get_node_or_null(label) as MeshInstance3D
	if not node:
		return
	var profile = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	if profile != null:
		for value: Vector2 in profile:
			if value.y >= .5:
				failures.append(id+"/"+label+" unexpected tyre contact")
				return
