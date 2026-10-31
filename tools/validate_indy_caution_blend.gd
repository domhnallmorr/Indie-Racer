extends SceneTree
## Full 2001 Indy field, telemetry off. Scripted driver controls the player car
## for repeatability; separate assertions exercise the human rejoin contract.
var failures: Array[String] = []
var test_hz := 120 if "--full-rate" in OS.get_cmdline_user_args() else 30
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)
func run() -> void:
	root.set_meta("race_event_directory","res://tmp/indy_caution_report/events")
	root.set_meta("roster_selection",{"track_id":"indianapolis","session_mode":"race","race_laps":200,"file":"res://content/rosters/irl_2001/manifest.json","seed":1405157905,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	var control = main.race_control
	main.session.show_green()
	var cars: Array = [main.player]+main.ai_cars
	check(cars.size() == 33,"Full Indy field must contain 33 cars")
	var front = main.ai_cars[0]
	var back = main.ai_cars[1]
	# Player and AI must insert between traffic ahead/behind, not at the tail.
	control.phase = control.Phase.OPEN
	for car in [front,back,main.player]:
		car.player_state.is_in_pit_lane = false
		car.global_position = car.track.to_global(control.circuit.sample_baked(fposmod(control.blend_at+({front:40.0,back:-40.0,main.player:0.0}[car]),control.length)))
	control.queue.assign([front,back])
	for car in control.queue:
		control.progress[car] = control.position_of(car)
		control.last_position[car] = control.position_of(car)
	control._blend_insert(main.player)
	check(control.queue == [front,main.player,back],"Human blend crossing must join between track cars")
	check(not control._in_pits(main.player),"Human blend slot must survive the apron pit-zone flag")
	check(control.player_instruction().contains("REJOIN BEHIND"),"HUD must name the assigned predecessor")
	control.progress[main.player] = control.progress[front]+10
	check(control.target_speed(main.player) <= 3 and control.player_instruction().contains("LET THROUGH"),"Human overtake must yield without changing order")
	# Ghost vehicles still brake for a stopped ghost ahead, including the player.
	var driver = front.get_node("Driver")
	front.global_position = car_position(control,control.blend_at-50)
	back.global_position = front.global_position-front.global_basis.z*10.0
	back.global_basis = front.global_basis
	front.speed_mps = 20
	back.speed_mps = 0
	front.player_state.is_in_pit_lane = true
	back.player_state.is_in_pit_lane = true
	back.get_node("Driver").mode = driver.Mode.WAITING
	check(control.pit_follow_speed(front,30) == 30,"Parked pit-box car must not block the lane")
	back.get_node("Driver").mode = driver.Mode.PIT_EXIT
	front.set_meta("pit_ghost",true)
	back.set_meta("pit_ghost",true)
	check(control.pit_follow_speed(front,30) < 3,"Ghost queue must brake behind stopped ghost")
	# Reset fixture and attach a production AI driver to autopilot the player.
	control._restart()
	control.pit_pending.clear()
	control.event_states.clear()
	control.blend_previous.clear()
	main.player.set_physics_process(false)
	main.player_state.set_physics_process(false)
	main.player.driving_enabled = true
	# Use reference kinematics for repeatable autonomous steering of the player
	# slot. Human assistance/HUD were checked above on the real player script.
	var saved := {}
	for key in ["track","track_data","player_state","parameters"]: saved[key] = main.player.get(key)
	main.player.set_script(load("res://game/vehicle/icr2_car.gd"))
	for key in saved: main.player.set(key,saved[key])
	main.player.physics_components = front.physics_components
	main.player._ready()
	main.player.human_controlled = true
	var pilot = load("res://game/ai/icr2_driver.gd").new()
	pilot.name = "Driver"
	main.player.add_child(pilot)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/race_line.json"))
	data.racing_corridor = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/racing_corridor.json"))
	data.corner_regions = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/corner_regions.json"))
	data.racecraft_tuning = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/racecraft.json")).overrides
	data.profile_directory = "res://content/tracks/indianapolis/ai/"
	pilot.ratings = driver.ratings.duplicate(true)
	main.player.set_meta("roster_entry",front.get_meta("roster_entry"))
	pilot.configure(main.player,data,0,false)
	pilot.configure_race_pits(main.session,main.get_node("MileOval").global_transform*main.track_data.pit_box_transform())
	pilot.rivals.assign(cars)
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var base: float = driver.race_distances[driver.pit_entry_index]-100.0
	for i in range(cars.size()):
		var car = cars[i]
		var d = car.get_node("Driver")
		d.race_plan.failure_progress = INF
		d.visual_smoothing = null
		d.rivals.assign(cars)
		car.player_state.pit_stall_state = car.player_state.StallState.NONE
		car.player_state.set_engine_running(true)
		fixture.place(car,fposmod(base-i*25.0,d.race_length_m),0,main.track_data.pace_speed_kph/3.6)
		car.update_zone_state()
		d.start_formation(0,main.track_data.pace_speed_kph)
		# Four stay out; 29 service and return, including the player.
		car.player_state.fuel_gal = 35.0 if i in [1,2,3,4] else 8.0
		main.lap_timing.entries[i].previous = car.track.to_local(car.global_position)
	check(control.call_caution("Full field blend validation"),"Caution deploys")
	# Open immediately to exercise a single full-field stop opportunity.
	control.phase = control.Phase.OPEN
	control._plan_caution_pits()
	for i in range(cars.size()): control.caution_pit_decisions[cars[i]] = i not in [1,2,3,4]
	# Drive only the production race subsystems; omit HUD/audio/render work.
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	Engine.physics_ticks_per_second = test_hz
	var minimum_spacing := INF
	var spacing_samples := 0
	var overlaps: Array = []
	var closest_pair: Array = []
	var restarted := false
	for tick in range(test_hz*1000):
		if tick%test_hz == 0: await physics_frame
		control._physics_process(1.0/test_hz)
		main.pace_car._physics_process(1.0/test_hz)
		for car in cars: car.get_node("Driver")._physics_process(1.0/test_hz)
		main.lap_timing._physics_process(1.0/test_hz)
		if tick%test_hz == 0:
			for car in cars:
				var d = car.get_node("Driver")
				if d.mode != d.Mode.PIT_EXIT: continue
				for other in cars:
					if other == car or other.get_node("Driver").mode != d.Mode.PIT_EXIT: continue
					var relative: Vector3 = car.global_basis.inverse()*(other.global_position-car.global_position)
					if car.global_position.distance_to(other.global_position) < 7 and body_overlap(car,other) and overlaps.size() < 5:
						overlaps.append([str(car.name),str(other.name),tick/float(test_hz)])
					if -relative.z > 0 and absf(relative.x) < .8 and car.global_basis.z.dot(other.global_basis.z) > .98:
						var separation: float = car.global_position.distance_to(other.global_position)
						if separation < minimum_spacing:
							minimum_spacing = separation
							closest_pair = [str(car.name),str(other.name),tick/float(test_hz)]
						spacing_samples += 1
		if tick%(test_hz*60) == 0: print("INDY BLEND sim_s=",tick/float(test_hz)," phase=",control.phase," queue=",control.queue.size())
		if control.phase == control.Phase.GREEN:
			restarted = true
			break
	check(restarted,"Full field must complete pit cycles and restart without deadlock")
	check(overlaps.is_empty(),"Pit-exit bodies must not overlap: "+str(overlaps))
	check(spacing_samples > 0 and minimum_spacing > 4.5,"Pit-exit cars must not stack; min spacing="+str(minimum_spacing))
	for i in range(cars.size()):
		check(cars[i].get_node("Driver").completed_fuel_stops == (0 if i in [1,2,3,4] else 1),"Expected pit count: "+str(cars[i].name))
	check(control.event_file != null,"Lightweight log must exist with telemetry disabled")
	var path: String = control.event_path
	main.free()
	var events := FileAccess.get_file_as_string(path)
	check(events.contains('"event":"blend_order"') and events.contains('"event":"service"') and events.contains('"event":"session_end"'),"Flushed event log must contain ordering, service and exit")
	var assignments := {}
	for line in events.split("\n"):
		if line.is_empty(): continue
		var row = JSON.parse_string(line)
		if row.event == "blend_order" and row.caution == 1:
			assignments[row.car] = assignments.get(row.car,0)+1
	check(assignments.size() == 29,"All 29 pit returns must receive a blend slot")
	for car in assignments: check(assignments[car] == 1,"No duplicate blend reservation: "+str(car))
	fixture.free()
	print("INDY CAUTION BLEND ","PASSED" if failures.is_empty() else "FAILED"," minimum_spacing_m=",minimum_spacing," samples=",spacing_samples," closest=",closest_pair," overlaps=",overlaps," log=",path)
	quit(0 if failures.is_empty() else 1)
func car_position(control, at: float) -> Vector3:
	return control.main.get_node("MileOval").to_global(control.circuit.sample_baked(fposmod(at,control.length)))

func body_overlap(a: Node3D, b: Node3D) -> bool:
	# Separating-axis test of the actual horizontal collision boxes. A close
	# side-by-side pass is legal even when centre distance is below car length.
	var sa: Vector3 = a.get_node("CollisionShape3D").shape.size*.5
	var sb: Vector3 = b.get_node("CollisionShape3D").shape.size*.5
	var offset := b.global_position-a.global_position
	for axis in [a.global_basis.x,a.global_basis.z,b.global_basis.x,b.global_basis.z]:
		var ra: float = absf(axis.dot(a.global_basis.x))*sa.x+absf(axis.dot(a.global_basis.z))*sa.z
		var rb: float = absf(axis.dot(b.global_basis.x))*sb.x+absf(axis.dot(b.global_basis.z))*sb.z
		if absf(offset.dot(axis)) >= ra+rb-.05: return false
	return true

