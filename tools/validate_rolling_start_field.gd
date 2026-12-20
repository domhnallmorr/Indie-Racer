extends SceneTree
var default_track := "phoenix"
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	Engine.physics_ticks_per_second = 120
	var human_pole := "--player-pole" in OS.get_cmdline_user_args()
	var track_id := default_track
	var roster_path := "res://content/rosters/irl_2001/manifest.json"
	var report_path := ""
	var launch_acceleration := -1.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--track="): track_id = arg.trim_prefix("--track=")
		if arg.begins_with("--roster="): roster_path = arg.trim_prefix("--roster=")
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
		if arg.begins_with("--launch-accel="): launch_acceleration = float(arg.trim_prefix("--launch-accel="))
	var selection := {"track_id":track_id,"file":roster_path,"seed":1180272082,"session_mode":"race","incident_mode":"off","ai_telemetry":false,"player_telemetry":false}
	if human_pole: selection["qualifying_grid"] = ["player"]
	root.set_meta("roster_selection",selection)
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	if launch_acceleration > 0:
		for car in main.ai_cars:
			car.get_node("Driver").racecraft.green_launch_acceleration_mps2 = launch_acceleration
	main.player.set_physics_process(false)
	var pilot = load("res://game/ai/oval_driver.gd").new()
	pilot.name = "Driver"
	main.player.add_child(pilot)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/"+track_id+"/ai/race_line.json"))
	data.racing_corridor = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/"+track_id+"/ai/racing_corridor.json"))
	pilot.configure(main.player,data,0)
	pilot.rivals.assign(main.ai_cars)
	pilot.start_formation(pilot.racecraft.coordinates(pilot,main.player).y,main.track_data.pace_speed_kph,main.track_data.grid_row(main.player_grid_slot))
	var columns: int = main.track_data.grid_columns
	var start = main.rolling_start
	start.formation_alignment_enabled = "--no-formation-alignment" not in OS.get_cmdline_user_args()
	# Script player-pole position/speed independently of AI driving decisions.
	# This exercises the human start contract, not a steering autopilot.
	var human_path: Curve3D = main.race_control.circuit
	var human_at: float = human_path.get_closest_offset(main.player.position)
	var human_tangent := (human_path.sample_baked(human_at+1)-human_path.sample_baked(human_at)).normalized()
	var human_lateral: float = (main.player.position-human_path.sample_baked(human_at)).dot(human_tangent.cross(Vector3.UP))
	if human_pole: pilot.set_physics_process(false)
	var launched_at := -1.0
	var first_release: Array = []
	first_release.resize(start.cars.size())
	first_release.fill(-1)
	var launch_metrics := {}
	var contacts := 0
	var walls := 0
	var support_losses := 0
	var finished_tick := -1
	var ticks := 0
	var max_pair_stagger := 0.0
	var final_pair_stagger := 0.0
	for tick in range(14400):
		ticks = tick
		await physics_frame
		if not start.launched and tick > 120 and tick%12 == 0:
			final_pair_stagger = 0.0
			for slot in range(0,start.cars.size()-columns+1,columns):
				var inside_at: float = start.circuit.get_closest_offset(main.get_node("MileOval").to_local(start.cars[slot].global_position))
				for lane in range(1,columns):
					var outside_at: float = start.circuit.get_closest_offset(main.get_node("MileOval").to_local(start.cars[slot+lane].global_position))
					var length: float = start.circuit.get_baked_length()
					var stagger := absf(fposmod(inside_at-outside_at+length*.5,length)-length*.5)
					final_pair_stagger = maxf(final_pair_stagger,stagger)
			max_pair_stagger = maxf(max_pair_stagger,final_pair_stagger)
		if tick%2400 == 0: print("START PROGRESS tick=",tick," leader=",main.formation_leader.position," speed=",main.formation_leader.speed_mps," pace_clear=",main.pace_car.clear_of_track)
		if human_pole:
			var at: float = start.circuit.get_closest_offset(main.player.position)
			var target: float = 55.0 if at >= start.zone_start+50 and main.pace_car.clear_of_track else main.track_data.pace_speed_kph/3.6
			main.player.speed_mps = move_toward(main.player.speed_mps,target,3.0/120.0)
			main.player.sim.u = main.player.speed_mps
			human_at += main.player.speed_mps/120.0
			var p := human_path.sample_baked(fposmod(human_at,human_path.get_baked_length()))
			var ahead := human_path.sample_baked(fposmod(human_at+1,human_path.get_baked_length()))
			var tangent := (ahead-p).normalized()
			main.player.position = p+tangent.cross(Vector3.UP)*human_lateral
			main.player.look_at(main.player.position+tangent)
			main.player.velocity = tangent*main.player.speed_mps
		elif start.released[main.player_grid_slot]:
			pilot.release_to_race()
		if start.launched and launched_at < 0.0:
			launched_at = start.circuit.get_closest_offset(main.get_node("MileOval").to_local(main.formation_leader.global_position))
			check(main.pace_car.clear_of_track,"Pace car clear before launch")
		for i in range(start.cars.size()):
			if start.released[i] and first_release[i] < 0: first_release[i] = tick
			var car = start.cars[i]
			if car == main.player or first_release[i] < 0: continue
			if not launch_metrics.has(str(car.name)):
				launch_metrics[str(car.name)] = {"slot":i,"release_s":tick/120.0,"release_kph":car.speed_mps*3.6}
			var metrics: Dictionary = launch_metrics[str(car.name)]
			var since_release: float = (tick-int(first_release[i]))/120.0
			for threshold in [100,160,200]:
				var key := "to_"+str(threshold)+"_s"
				if not metrics.has(key) and car.speed_mps*3.6 >= threshold: metrics[key] = since_release
			for seconds in [1,3,5]:
				var key := "at_"+str(seconds)+"s_kph"
				if not metrics.has(key) and since_release >= seconds: metrics[key] = car.speed_mps*3.6
		for car in main.ai_cars:
			if tick > 120 and not car.has_road_support(): support_losses += 1
			if car.car_contact_this_step:
				contacts += 1
				if contacts <= 8: print("START CONTACT tick=",tick," car=",car.name," launched=",start.launched," state=",car.get_node("Driver").racecraft.state)
			if not car.wall_impact_this_step.is_empty(): walls += 1
		if start.complete and finished_tick < 0: finished_tick = tick
		if finished_tick >= 0 and tick-finished_tick >= (1200 if not report_path.is_empty() else 600): break
	check(start.complete,"Entire field reacts")
	check(main.session.status == main.session.Status.RUNNING,"Race reaches green")
	check(launched_at >= start.zone_start and launched_at <= start.zone_end+2.0,"Actual launch within track window")
	for i in range(1,first_release.size()):
		check(first_release[i] > first_release[maxi(0,i-columns)],"Reaction follows car ahead: %d" % i)
	check(contacts == 0 and walls == 0 and support_losses == 0,"No AI contacts, wall hits or road support losses")
	if start.formation_alignment_enabled and track_id == "indianapolis":
		check(max_pair_stagger < 5.0 and final_pair_stagger < 3.0,"Formation partners must stay reasonably aligned throughout the approach")
	print("START FORMATION max_pair_stagger_m=",max_pair_stagger," final_pair_stagger_m=",final_pair_stagger," alignment=",start.formation_alignment_enabled)
	print("START FIELD pole=", "player" if human_pole else "AI", " ticks=",ticks," release_ticks=",first_release," contacts=",contacts," walls=",walls," support_losses=",support_losses)
	for failure in failures: push_error(failure)
	if not report_path.is_empty():
		var file := FileAccess.open(report_path,FileAccess.WRITE)
		file.store_string(JSON.stringify({"track":track_id,"launch_acceleration_override":launch_acceleration,"cars":launch_metrics,"contacts":contacts,"walls":walls,"support_losses":support_losses,"errors":failures},"  "))
	if failures.is_empty(): print("START FIELD PASSED")
	main.free()
	quit(0 if failures.is_empty() else 1)
