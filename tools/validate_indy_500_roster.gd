extends SceneTree
## Exercise the historical grid, ordinary grid fallback and full-field car assets.
const ROSTER := "res://content/rosters/irl_2001_indy500/manifest.json"
const STARTING_NUMBERS := [
	"8", "2", "41", "28", "66", "5", "33", "35", "24", "91", "68", "44",
	"4", "10", "15", "52", "77", "6", "3", "50", "39", "49", "9", "12",
	"51", "99", "84", "14", "36", "88", "16", "98", "21",
]
const INDY_LIVERY_NUMBERS := ["10", "16", "36", "41", "49", "52", "77", "98"]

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
	var pit_ids := {main.player_state.assigned_pit_box_id: true}
	for slot in range(main.ai_cars.size()):
		var car = main.ai_cars[slot]
		var entry: Dictionary = car.get_meta("roster_entry")
		assert(entry.number == STARTING_NUMBERS[slot])
		assert(main.track_data.grid_row(slot) == floori(slot / 3.0))
		var driver = car.get_node("Driver")
		assert(driver.formation_row == main.track_data.grid_row(slot))
		assert(is_equal_approx(driver.formation_lane_m, main.track_data.grid_lateral_offset(slot)))
		assert(not pit_ids.has(car.player_state.assigned_pit_box_id))
		pit_ids[car.player_state.assigned_pit_box_id] = true
		if entry.number in INDY_LIVERY_NUMBERS:
			assert(entry.livery.ends_with("_2001_indy500.png"))
			assert(uses_livery(car.get_node("Visual"), load(entry.livery)), entry.id)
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
	print("INDY 500 ROSTER PASSED: 33 historical starters, three-wide grid, eight race liveries and the season roster fallback.")
	quit()

func uses_livery(visual: Node3D, livery: Texture2D) -> bool:
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree() or mesh.layers == 0:
			continue
		for surface in range(mesh.mesh.get_surface_count()):
			var material := mesh.get_active_material(surface)
			if material is StandardMaterial3D and material.albedo_texture == livery:
				return true
	return false
