extends SceneTree
## Check roster identities, race order and independent runtime liveries.
func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var roster = preload("res://game/race/roster_data.gd").new()
	var path := "res://content/rosters/irl_2001/manifest.json"
	assert(path in roster.discover())
	assert(roster.load_roster(path), str(roster.errors))
	assert(roster.data.display_name == "2001 IRL")
	assert(roster.entries.size() == 32)
	assert(roster.race_entries()[1].id == "Hornish")
	assert(roster.race_entries()[2].id == "Lazier")
	assert(roster.entries[2].driver_name == "Buddy Lazier" and roster.entries[2].number == "91")
	assert(roster.race_entries()[3].id == "Boat")
	assert(roster.entries[3].driver_name == "Billy Boat" and roster.entries[3].number == "98")
	assert(roster.race_entries()[4].id == "Salazar")
	assert(roster.entries[4].driver_name == "Eliseo Salazar" and roster.entries[4].number == "14")
	var main = load("res://game/main/main.tscn").instantiate()
	main.batch_static_visuals = false
	root.set_meta("roster_selection", {"file":path, "seed":1234, "track_id":"mile_oval", "session_mode":"practice", "ai_telemetry":false,"player_telemetry":false})
	main.roster_file = path
	main.roster_seed = 1234
	root.add_child(main)
	assert(main.ai_cars.size() == 32)
	assert(roster.race_entries()[6].id == "Unser")
	assert(roster.entries[6].driver_name == "Al Unser Jr." and roster.entries[6].number == "3")
	assert(roster.race_entries()[5].id == "Giaffone")
	assert(roster.entries[5].driver_name == "Felipe Giaffone" and roster.entries[5].number == "21")
	assert(roster.race_entries()[7].id == "Cheever")
	assert(roster.entries[7].driver_name == "Eddie Cheever" and roster.entries[7].number == "51")
	assert(roster.race_entries()[8].id == "Calkins")
	assert(roster.entries[8].driver_name == "Buzz Calkins" and roster.entries[8].number == "12")
	assert(roster.race_entries()[9].id == "Dare")
	assert(roster.entries[9].driver_name == "Airton Dar\u00e9" and roster.entries[9].number == "88")
	assert(roster.race_entries()[10].id == "JeffWard")
	assert(roster.entries[10].driver_name == "Jeff Ward" and roster.entries[10].number == "35")
	assert(roster.race_entries()[11].id == "Buhl")
	assert(roster.entries[11].driver_name == "Robbie Buhl" and roster.entries[11].number == "24")
	assert(roster.race_entries()[12].id == "Hattori")
	assert(roster.entries[12].driver_name == "Shigeaki Hattori" and roster.entries[12].number == "55")
	assert(roster.race_entries()[13].id == "Dismore")
	assert(roster.entries[13].driver_name == "Mark Dismore" and roster.entries[13].number == "28")
	assert(roster.entries[13].team == roster.entries[0].team)
	assert(roster.race_entries()[14].id == "Beechler")
	assert(roster.entries[14].driver_name == "Donnie Beechler" and roster.entries[14].number == "84")
	assert(roster.race_entries()[15].id == "McGehee")
	assert(roster.entries[15].driver_name == "Robbie McGehee" and roster.entries[15].number == "10")
	assert(roster.entries[16].driver_name == "Jaques Lazier" and roster.entries[16].number == "99")
	assert(roster.race_entries()[16].id == "JaquesLazier")
	assert(roster.entries[17].driver_name == "Greg Ray" and roster.entries[17].number == "2")
	assert(roster.race_entries()[17].id == "GregRay")
	assert(roster.entries[16].livery != roster.entries[17].livery)
	assert(roster.entries[18].driver_name == "Sarah Fisher" and roster.entries[18].number == "15")
	assert(roster.race_entries()[18].id == "Fisher")
	assert(roster.entries[18].team == "Walker Racing / Kroger")
	assert(roster.entries[18].icr2_lap_s > roster.entries[5].icr2_lap_s)
	assert(roster.entries[19].driver_name == "Didier Andr\u00e9" and roster.entries[19].number == "32")
	assert(roster.race_entries()[19].id == "Andre")
	assert(roster.entries[19].team == "Galles Racing / PlayStation 2")
	assert(roster.entries[19].icr2_lap_s > roster.entries[12].icr2_lap_s)
	assert(roster.entries[12].id == "Hattori" and roster.entries[19].id == "Andre")
	assert(roster.entries.slice(20).size() == 12)
	for entry in roster.entries.slice(20):
		assert(entry.indy_500_2001.finishing_position <= 27)
		if entry.id == "RobbyGordon":
			assert(not entry.livery_placeholder and entry.number == "42")
			assert(entry.indy_500_2001.number == "41")
			assert(entry.livery.ends_with("/robby_gordon_2001.png"))
		elif entry.id == "DeFerran":
			assert(not entry.livery_placeholder and entry.number == "66")
			assert(entry.livery.ends_with("/gil_de_ferran_2001.png"))
		elif entry.id == "Castroneves":
			assert(not entry.livery_placeholder and entry.number == "68")
			assert(entry.livery.ends_with("/helio_castroneves_2001.png"))
		elif entry.id == "Luyendyk":
			assert(not entry.livery_placeholder and entry.number == "5")
			assert(entry.livery.ends_with("/arie_luyendyk_2001.png"))
		elif entry.id == "Junqueira":
			assert(not entry.livery_placeholder and entry.number == "50")
			assert(entry.livery.ends_with("/bruno_junqueira_2001.png"))
		elif entry.id == "Stewart":
			assert(not entry.livery_placeholder and entry.number == "33")
			assert(entry.livery.ends_with("/tony_stewart_2001.png"))
		elif entry.id == "Vasser":
			assert(not entry.livery_placeholder and entry.number == "44")
			assert(entry.livery.ends_with("/jimmy_vasser_2001.png"))
		elif entry.id == "Herb":
			assert(not entry.livery_placeholder and entry.number == "6")
			assert(entry.livery.ends_with("/jon_herb_2001.png"))
		elif entry.id == "MichaelAndretti":
			assert(not entry.livery_placeholder and entry.number == "39")
			assert(entry.livery.ends_with("/michael_andretti_2001.png"))
		elif entry.id == "Schroeder":
			assert(not entry.livery_placeholder and entry.number == "9")
			assert(entry.livery.ends_with("/jeret_schroeder_2001.png"))
		elif entry.id == "Hamilton":
			assert(not entry.livery_placeholder and entry.number == "99")
			assert(entry.livery.ends_with("/davey_hamilton_2001.png"))
		else:
			assert(entry.id == "Witherill")
			assert(not entry.livery_placeholder and entry.number == "16")
			assert(entry.livery.ends_with("/cory_witherill_2001.png"))
	var assigned_boxes := {}
	for entry in roster.entries:
		var car = main.get_node("AI_"+entry.id)
		assert(car.get_meta("driver_name") == entry.driver_name)
		assert(car.get_meta("roster_entry").number == entry.number)
		var box_id = car.get_node("PlayerState").assigned_pit_box_id
		assert(not assigned_boxes.has(box_id))
		assigned_boxes[box_id] = true
		var texture = load(entry.livery)
		var panels := 0
		for mesh in car.get_node("Visual").find_children("*","MeshInstance3D",true,false):
			for surface in range(mesh.mesh.get_surface_count()):
				var mat = mesh.get_active_material(surface)
				if mat is StandardMaterial3D and mat.resource_name.begins_with("Livery_"):
					assert(mat.albedo_texture == texture and mat.albedo_color == Color.WHITE)
					panels += 1
		assert(panels > 0, "Driver needs painted livery surfaces: "+entry.id)
	# Check the loaded controllers actually produce distinct, ordered speeds.
	var ordered_entries: Array = roster.entries.duplicate()
	ordered_entries.sort_custom(func(a,b): return a.icr2_lap_s < b.icr2_lap_s)
	var pace_order: Array = ordered_entries.map(func(e): return e.id)
	var previous = null
	for id in pace_order:
		# Compare the base calibration without random practice fuel loads.
		main.get_node("AI_"+id).player_state.fuel_gal = 0.0
		main.get_node("AI_"+id).player_state.tyre_condition = 1.0
		main.get_node("AI_"+id).player_state.tyre_warmup_laps = 4
		var driver = main.get_node("AI_"+id+"/Driver")
		# Isolate historical calibration; runtime form may reorder close drivers.
		driver.performance.enabled = false
		assert(driver.profile_ready, driver.profile_error)
		if previous != null:
			assert(driver.base_lap_target_s >= previous.base_lap_target_s)
			var slower_samples := 0
			for speed in driver.reference_speeds:
				var current_speed: float = driver._scaled_reference_speed(speed)
				var previous_speed: float = previous._scaled_reference_speed(speed)
				assert(current_speed <= previous_speed + 0.00001)
				if current_speed < previous_speed - 0.00001:
					slower_samples += 1
			assert(slower_samples > 0 or is_equal_approx(driver.base_lap_target_s,previous.base_lap_target_s), "No effective pace difference for "+id)
		previous = driver
	assert(main.get_node("AI_Hornish/Driver").base_lap_target_s < main.get_node("AI_Sharpe/Driver").base_lap_target_s)
	assert(main.get_node("AI_Lazier/Driver").base_lap_target_s < main.get_node("AI_Sharpe/Driver").base_lap_target_s)
	assert(main.get_node("AI_Giaffone/Driver").base_lap_target_s < main.get_node("AI_Beechler/Driver").base_lap_target_s)
	var original = load("res://content/vehicles/open_wheel/models/open_wheel.glb").instantiate()
	assert(original.find_child("Nose",true,false).get_active_material(0).albedo_texture != load(roster.entries[1].livery))
	original.free()
	print("2001 IRL PASSED: thirty-two drivers plus player, race order, painted liveries, material isolation and season-relative runtime speed ordering.")
	quit()
