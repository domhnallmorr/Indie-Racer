extends SceneTree
## Prescribed inside/RACE overlap through Turns 1-2 using real traffic and movement.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	Engine.physics_ticks_per_second = 120
	root.set_meta("roster_selection",{"track_id":"phoenix","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.player.set_meta("pit_ghost",true)
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var trace := FileAccess.open("res://builds/phoenix_turn12_overlap.csv",FileAccess.WRITE)
	trace.store_line("tick,name,index,speed_kph,requested_kph,lane,line_error_m,x,z,reason")
	for i in range(2):
		var car = main.ai_cars[i]
		var d = car.get_node("Driver")
		d.profile_planner = null # Hold the prescribed lanes; keep real traffic guards.
		d.practice_cycle = false
		d.race_pit_cycle = false
		d.rivals.assign([main.ai_cars[1-i]])
		car.slipstream_enabled = false
		car.dirty_air_enabled = false
		car.player_state.fuel_gal = 31
		car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
		var index := roundi((230.0+3*i)/1609.802216*d.race.size())
		fixture.place(car,d.race_distances[index],-1.0 if i == 0 else 0.0,56)
		d.racecraft.green_launch_lane_hold_remaining_s = 30
		d.racecraft.green_launch_lane = -1.0 if i == 0 else 0.0
	var contacts := 0
	var unsupported := 0
	var max_error := 0.0
	for tick in range(1080):
		await physics_frame
		for car in main.ai_cars:
			var d = car.get_node("Driver")
			d._physics_process(1.0/120)
			if car.car_contact_this_step: contacts += 1
			if tick > 5 and not car.has_road_support(): unsupported += 1
			max_error = maxf(max_error,d.current_line_error)
			if tick%6 == 0:
				trace.store_csv_line([tick,car.name,d.index,car.speed_mps*3.6,d.requested_speed*3.6,d.racecraft.lane,d.current_line_error,car.position.x,car.position.z,d.traffic_reason])
	trace.close()
	print("PHOENIX TURN12 OVERLAP contacts=",contacts," unsupported=",unsupported," max_error_m=",max_error)
	fixture.free()
	main.free()
	quit(0 if contacts == 0 and unsupported == 0 and max_error < 3.0 else 1)
