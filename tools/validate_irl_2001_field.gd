extends SceneTree
## Exercise the 33-car roster in both pits and rolling grids on every available track.
const ROSTER := "res://content/rosters/irl_2001/manifest.json"
const TRACKS := ["mile_oval", "indianapolis", "michigan", "texas", "surfers_paradise"]

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	for track_id in TRACKS:
		for mode in ["practice", "race"]:
			root.set_meta("roster_selection", {"file":ROSTER, "seed":1234, "track_id":track_id, "session_mode":mode, "ai_telemetry":false, "incident_mode":"off"})
			var main = load("res://game/main/main.tscn").instantiate()
			main.batch_static_visuals = false
			root.add_child(main)
			assert(main.roster.errors.is_empty(), str(main.roster.errors))
			assert(main.ai_cars.size() == 32, track_id+" "+mode)
			assert(main.grid_ids.size() == 33 and main.player_grid_slot >= 0)
			assert(main.track_data.pit_boxes.size() == (34 if track_id == "indianapolis" else 33))
			var boxes := {main.player_state.assigned_pit_box_id:true}
			var cars: Array = [main.player]
			cars.append_array(main.ai_cars)
			for car in main.ai_cars:
				assert(not boxes.has(car.player_state.assigned_pit_box_id))
				boxes[car.player_state.assigned_pit_box_id] = true
				assert(car.physics_ready)
				assert(car.get_node("Driver").profile_ready)
				if mode == "race":
					assert(car.get_node("Driver").mode == car.get_node("Driver").Mode.FORMATION)
			assert(boxes.size() == 33)
			for i in range(cars.size()):
				var car = cars[i]
				assert(car.global_position.is_finite())
				if mode == "practice":
					assert(main.track_data.contains_pit_lane(car.track.to_local(car.global_position)), track_id+" box "+str(i))
				for j in range(i):
					var gap: Vector3 = car.global_position-cars[j].global_position
					if mode == "race":
						# Across a two-wide row compare car width; along the row compare length.
						var basis := Basis(Vector3.UP,deg_to_rad(main.track_data.grid_heading_deg))
						assert(absf(gap.dot(basis.x)) > 2.05 or absf(gap.dot(basis.z)) > 4.85, "Overlapping grid spawn on "+track_id)
					else:
						assert(gap.length() > 4.8, "Overlapping pit spawn on "+track_id)
			# A few physics ticks verify the formation/pit controllers enter the live loop.
			for frame in range(8):
				await physics_frame
			for car in cars:
				assert(car.global_position.is_finite())
			print("33-CAR FIELD PASSED: ", track_id, " ", mode, "; 32 AI, player, unique pits and separated spawns.")
			main.free()
			await process_frame
	root.remove_meta("roster_selection")
	quit()
