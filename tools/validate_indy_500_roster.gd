extends SceneTree
## Exercise the historical grid, ordinary grid fallback and full-field car assets.
const ROSTER := "res://content/rosters/irl_2001_indy500/manifest.json"
const STARTING_NUMBERS := [
	"8", "2", "41", "28", "66", "5", "33", "35", "24", "91", "68", "44",
	"4", "10", "15", "52", "77", "6", "3", "50", "39", "49", "9", "12",
	"51", "99", "84", "14", "36", "88", "16", "98", "21",
]
const INDY_LIVERY_NUMBERS := ["10", "16", "36", "41", "49", "52", "77", "98"]
const G_FORCE_NUMBERS := ["3", "5", "16", "21", "24", "33", "35", "36", "44", "49", "50", "77", "88"]
const G_FORCE_BODY := preload("res://content/vehicles/open_wheel/models/g_force_2001.glb")
const DALLARA_BODY := preload("res://content/vehicles/open_wheel/models/dallara_2001_nose.glb")
const TCAM_SHROUD := preload("res://content/vehicles/open_wheel/models/tcam_shroud.glb")
const REAR_WING := preload("res://content/vehicles/open_wheel/models/rear_wing_2001.glb")

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	root.set_meta("roster_selection", {
		"file": ROSTER, "track_id": "indianapolis", "session_mode": "race", "seed": 42,
		"ai_telemetry": false, "player_telemetry": false, "incident_mode": "off",
	})
	var menu = load("res://game/main/menu.tscn").instantiate()
	root.add_child(menu)
	assert(menu.roster_select.get_item_metadata(menu.roster_select.selected) == ROSTER)
	menu.free()

	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	assert(main.roster.errors.is_empty(), str(main.roster.errors))
	assert(main.ai_cars.size() == STARTING_NUMBERS.size())
	assert(main.grid_ids.size() == 34 and main.player_grid_slot == 33)
	assert(main.track_data.grid_columns == 3)
	var g_force_parts := body_meshes(G_FORCE_BODY, "GForceNose")
	var dallara_parts := body_meshes(DALLARA_BODY, "DallaraNose")
	assert(has_g_force_profile(g_force_parts), "G-Force nose length, axle profile or deck blisters")
	var player_visual: Node3D = main.player.get_node("Visual")
	var player_nose := player_visual.find_child("Nose", true, false) as MeshInstance3D
	assert(has_bodywork(player_visual, g_force_parts, main.player.player_livery))
	assert(has_carbon_intake(player_nose))
	assert(has_mirror_stalk_profile(player_visual, true))
	var pit_ids := {main.player_state.assigned_pit_box_id: true}
	for slot in range(main.ai_cars.size()):
		var car = main.ai_cars[slot]
		var entry: Dictionary = car.get_meta("roster_entry")
		assert(entry.number == STARTING_NUMBERS[slot])
		var g_force: bool = entry.number in G_FORCE_NUMBERS
		assert(entry.chassis == ("g_force" if g_force else "dallara"), entry.id)
		var visual: Node3D = car.get_node("Visual")
		var nose := visual.find_child("Nose", true, false) as MeshInstance3D
		assert(nose != null, entry.id)
		assert(has_carbon_intake(nose), entry.id)
		assert(has_mirror_stalk_profile(visual, g_force), entry.id)
		var livery: Texture2D = load(entry.livery)
		assert(has_bodywork(visual, g_force_parts if g_force else dallara_parts, livery), entry.id)
		assert(uses_livery(visual, livery), entry.id)
		if car.has_meta("visual_batches"):
			var batches = car.get_meta("visual_batches")
			assert(batches.batches.size() < batches.sources.size() / 2, entry.id)
		assert(main.track_data.grid_row(slot) == floori(slot / 3.0))
		var driver = car.get_node("Driver")
		assert(driver.formation_row == main.track_data.grid_row(slot))
		assert(is_equal_approx(driver.formation_lane_m, main.track_data.grid_lateral_offset(slot)))
		assert(not pit_ids.has(car.player_state.assigned_pit_box_id))
		pit_ids[car.player_state.assigned_pit_box_id] = true
		if entry.number in INDY_LIVERY_NUMBERS:
			assert(entry.livery.ends_with("_2001_indy500.png"))
	assert(main.ai_cars[25].get_meta("driver_name") == "Davey Hamilton")
	assert(pit_ids.size() == 34)
	assert(main.track_data.grid_lateral_offset(0) == -5.0)
	assert(main.track_data.grid_lateral_offset(1) == 0.0)
	assert(main.track_data.grid_lateral_offset(2) == 5.0)
	for frame in range(8):
		await physics_frame
	main.free()
	await process_frame

	var selection: Dictionary = root.get_meta("roster_selection").duplicate()
	selection.file = "res://content/rosters/irl_2001/manifest.json"
	root.set_meta("roster_selection", selection)
	var season = load("res://game/main/main.tscn").instantiate()
	root.add_child(season)
	assert(season.ai_cars.size() == 32)
	assert(season.track_data.grid_columns == 2)
	assert(season.track_data.grid_lateral_offset(0) == -2.5)
	await process_frame
	season.free()
	await process_frame
	print("INDY 500 ROSTER PASSED: 33 historical starters and chassis, three-wide grid, race liveries and the season roster fallback.")
	quit()

func body_meshes(scene: PackedScene, nose_name: String) -> Dictionary:
	var body := scene.instantiate()
	var shroud := TCAM_SHROUD.instantiate()
	var parts := {
		"Nose": body.get_node(nose_name).mesh,
		"RollHoopFairing": shroud.get_node("RollHoopFairing").mesh,
	}
	shroud.free()
	var wing := REAR_WING.instantiate()
	for panel in ["RearWing", "RearEndplateLeft", "RearEndplateRight"]:
		parts[panel] = wing.get_node(panel).mesh
	wing.free()
	for panel in ["FrontWing", "FrontEndplateLeft", "FrontEndplateRight", "ChassisDetails_Carbon",
			"SidepodExit_045", "SidepodExit_047", "RearGearboxCover"]:
		parts[panel] = body.get_node(panel).mesh
	body.free()
	return parts

func has_bodywork(visual: Node3D, parts: Dictionary, livery: Texture2D) -> bool:
	for panel in parts:
		var part := visual.find_child(panel, true, false) as MeshInstance3D
		if part == null or part.mesh != parts[panel]:
			return false
		if panel != "ChassisDetails_Carbon" and not mesh_uses_livery(part, livery):
			return false
	return has_speedway_wing(visual)

func has_speedway_wing(visual: Node3D) -> bool:
	var wing := visual.find_child("RearWing", true, false) as MeshInstance3D
	var bounds := wing.transform * wing.mesh.get_aabb()
	if not bounds.size.is_equal_approx(Vector3(1.08, .0252, .36)):
		return false
	var paint := wing.get_active_material(0) as StandardMaterial3D
	if paint == null or paint.roughness < .5 or paint.clearcoat > .15:
		return false
	for side in ["Left", "Right"]:
		var plate := wing.get_node("../RearEndplate" + side) as MeshInstance3D
		var box := plate.transform * plate.mesh.get_aabb()
		if absf(box.size.x - .006) > .0001 or absf(box.end.y - bounds.end.y - .015) > .0001:
			return false
		var gap := bounds.position.x - box.end.x if side == "Left" else box.position.x - bounds.end.x
		if absf(gap) > .0001:
			return false
	for name in ["RearWingBrackets", "RearWingScrewsLeft", "RearWingScrewsRight"]:
		var fitting := wing.get_node("../" + name) as MeshInstance3D
		if fitting.get_active_material(0).resource_name != "DallaraFasteners":
			return false
	return true

func has_g_force_profile(parts: Dictionary) -> bool:
	var nose: Mesh = parts.Nose
	var wing: Mesh = parts.FrontWing
	var overhang := wing.get_aabb().position.z - nose.get_aabb().position.z
	if overhang < .24 or overhang > .27:
		return false
	var deck := Vector3.ZERO
	var crown := 0.0
	var vertices: PackedVector3Array = nose.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for point in vertices:
		var x := point.x + .0055
		if absf(point.z + 1.34) < .02 and absf(x) < .05:
			crown = maxf(crown, point.y)
		if absf(point.z + .815) < .02:
			if absf(x) < .025:
				deck.y = maxf(deck.y, point.y)
			elif absf(absf(x) - .142) < .025:
				if x < 0: deck.x = maxf(deck.x, point.y)
				else: deck.z = maxf(deck.z, point.y)
	return crown > .46 and crown < .49 and deck.y > .57 and minf(deck.x, deck.z) > deck.y + .015

func has_carbon_intake(nose: MeshInstance3D) -> bool:
	for surface in range(nose.mesh.get_surface_count()):
		var material := nose.get_active_material(surface) as StandardMaterial3D
		if material != null and material.resource_name == "AirboxInterior":
			var arrays := nose.mesh.surface_get_arrays(surface)
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			return (material.albedo_texture != null and material.roughness_texture != null
				and material.normal_enabled and material.normal_texture != null
				and uv.size() == arrays[Mesh.ARRAY_VERTEX].size() and tangents.size() == 4 * uv.size()
				and Array(uv).any(func(point): return point.x > 1.0))
	return false

func has_mirror_stalk_profile(visual: Node3D, upright: bool) -> bool:
	var stalks := visual.find_child("Mirror_068", true, false) as MeshInstance3D
	if stalks == null:
		return false
	var bounds := stalks.mesh.get_aabb()
	var vertices: PackedVector3Array = stalks.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bottom_span := 0.0
	var top_span := 0.0
	for vertex in vertices:
		if vertex.y - bounds.position.y < 0.008:
			bottom_span = maxf(bottom_span, absf(vertex.x))
		if bounds.end.y - vertex.y < 0.008:
			top_span = maxf(top_span, absf(vertex.x))
	var outward_lean := top_span - bottom_span
	return bounds.size.y > 0.05 and (absf(outward_lean) < 0.005 if upright else outward_lean > 0.025)

func uses_livery(visual: Node3D, livery: Texture2D) -> bool:
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.is_visible_in_tree() and mesh.layers != 0 and mesh_uses_livery(mesh, livery):
			return true
	return false

func mesh_uses_livery(mesh: MeshInstance3D, livery: Texture2D) -> bool:
	for surface in range(mesh.mesh.get_surface_count()):
		var material := mesh.get_active_material(surface)
		if material is StandardMaterial3D and material.albedo_texture == livery:
			return true
		if material is ShaderMaterial and material.get_shader_parameter("skin") == livery:
			return true
	return false
