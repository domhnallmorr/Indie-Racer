extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	Engine.physics_ticks_per_second = 30
	var track_id := "phoenix"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--track="): track_id = arg.trim_prefix("--track=")
	root.set_meta("race_event_directory","res://tmp/rolling_start/events")
	var roster := "res://content/rosters/irl_2001/manifest.json" if "--full-field" in OS.get_cmdline_user_args() else "res://content/rosters/icr2_test/manifest.json"
	root.set_meta("roster_selection",{"track_id":track_id,"session_mode":"race","race_laps":200,"file":roster,"seed":42,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	await process_frame
	main.session.show_green()
	var start = main.rolling_start
	# Exercise the real one-to-green transition, pace-car return and single-file launch.
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.global_transform = main.player.track.global_transform*main.track_data.pit_box_transform(0)
	main.player.reset_dynamics()
	main.player.update_zone_state()
	main.player.set_meta("retired",true)
	for entry in main.lap_timing.entries:
		if entry.car == main.player: entry.retired = true
	var c = main.race_control
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var lead_at: float = start.zone_start-100.0
	for i in range(main.ai_cars.size()):
		var car = main.ai_cars[i]
		var d = car.get_node("Driver")
		d.race_plan.failure_progress = INF
		d.visual_smoothing = null
		fixture.place(car,fposmod(lead_at-i*25.0,d.race_length_m),0,main.track_data.pace_speed_kph/3.6)
		car.update_zone_state()
		car.player_state.fuel_gal = 35.0
		for entry in main.lap_timing.entries:
			if entry.car == car: entry.previous = car.track.to_local(car.global_position)
	check(c.call_caution("Rolling launch test"),"Caution deploys")
	# Physical fixture order is independent of the synthetic scored leader.
	c.queue.assign(main.ai_cars)
	for i in range(c.queue.size()):
		var car = c.queue[i]
		c.last_position[car] = c.position_of(car)
		c.progress[car] = c.position_of(c.queue[0])-i*25.0
	c.phase = c.Phase.ONE_TO_GREEN
	main.pace_car.phase = main.pace_car.Phase.CAUTION
	main.pace_car.caution_picked_up = true
	main.pace_car.caution_at = fposmod(c.position_of(c.queue[0])+25.0,c.length)
	main.pace_car._place_on(c.circuit,main.pace_car.caution_at,true)
	c.phase_distance = main.pace_car.caution_distance-c.length-1.0
	c._update_caution(1.0/30)
	check(c.phase == c.Phase.RESTART and c.restart_launch != null,"One-to-green arms shared controller")
	if c.restart_launch == null:
		print("RESTART ARM FAILED gathered=",c._gathered()," pit_cycles=",c._pit_cycles_active()," phase=",c.phase," queue=",c._queue_names())
		main.free()
		fixture.free()
		quit(1)
		return
	# An incident after the announcement cancels the pending launch.
	var cancelled = c.restart_launch
	check(not c.call_caution("Cancel announced restart"),"Additional incident extends caution")
	check(c.phase == c.Phase.OPEN and c.restart_launch == null and not cancelled.launched,"Pending launch cancelled")
	c.phase = c.Phase.ONE_TO_GREEN
	main.pace_car.phase = main.pace_car.Phase.CAUTION
	main.pace_car.caution_picked_up = true
	main.pace_car._place_on(c.circuit,main.pace_car.caution_at,true)
	c.phase_distance = main.pace_car.caution_distance-c.length-1.0
	c._update_caution(1.0/30)
	var launch = c.restart_launch
	var released_at: Array = []
	released_at.resize(launch.cars.size())
	released_at.fill(-1)
	var restart_green_tick := -1
	for tick in range(30*180):
		if tick%30 == 0: await physics_frame
		c._physics_process(1.0/30)
		if launch.launched and c.phase == c.Phase.RESTART:
			check(is_inf(c.target_speed(launch.cars[0])),"Leader can accelerate before green")
			c._sync_drivers(1.0/30)
			check(launch.cars[0].get_node("Driver").mode == 2,"Leader stays released before green")
		main.pace_car._physics_process(1.0/30)
		for car in main.ai_cars: car.get_node("Driver")._physics_process(1.0/30)
		main.lap_timing._physics_process(1.0/30)
		for i in range(launch.cars.size()):
			if launch.released[i] and released_at[i] < 0:
				released_at[i] = tick
				check(main.pace_car.clear_of_track,"Restart waits for pace car")
		if c.phase == c.Phase.GREEN and restart_green_tick < 0: restart_green_tick = tick
		if launch.complete: break
		if tick%900 == 0: print("RESTART PROGRESS ",track_id," tick=",tick," phase=",c.phase," pace_clear=",main.pace_car.clear_of_track," released=",released_at)
	check(launch.complete and restart_green_tick >= 0,"Restart reaches green and releases entire field")
	for i in range(1,released_at.size()): check(released_at[i] > released_at[i-1],"Single-file reaction order")
	print("ROLLING FIELD ",track_id," restart_green_tick=",restart_green_tick," releases=",released_at," failures=",failures)
	fixture.free()
	main.free()
	quit(0 if failures.is_empty() else 1)
