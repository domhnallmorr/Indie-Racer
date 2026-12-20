extends SceneTree
const Fixture = preload("res://tools/validate_indy_start.gd")
const Start = preload("res://game/race/rolling_start.gd")
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var tracks := DirAccess.get_directories_at("res://content/tracks")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--track="):
			tracks = PackedStringArray([arg.trim_prefix("--track=")])
	var count := 0
	var zone_fallbacks: Array[String] = []
	for track_id in tracks:
		var path := "res://content/tracks/"+track_id
		if not FileAccess.file_exists(path+"/manifest.json"): continue
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path+"/manifest.json"))
		if not "race" in manifest.get("supported_session_modes",["race"]): continue
		var craft = preload("res://game/ai/racecraft.gd").new()
		var tuning := path+"/ai/racecraft.json"
		var overrides: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(tuning)).overrides if FileAccess.file_exists(tuning) else {}
		craft._load_tuning(overrides)
		check(is_equal_approx(craft.green_launch_acceleration_mps2,8.0),track_id+": full launch acceleration")
		if not FileAccess.file_exists(path+"/launch_zone.json"):
			craft.begin_green_launch(0.0,NAN,10,22.0)
			check(is_equal_approx(craft.green_launch_row_delay_remaining_s,1.0),track_id+": fallback row delay")
			zone_fallbacks.append(track_id)
			continue
		for single_file in [false,true]:
			for human_pole in [false,true]:
				var label := track_id+" restart="+str(single_file)+" human="+str(human_pole)
				var main := Fixture.Main.new()
				root.add_child(main)
				var track := Node3D.new()
				track.name = "MileOval"
				main.add_child(track)
				check(main.track_data.load_config(path+"/session.json") == OK,label+": config loads")
				check(not main.track_data.launch_zone.is_empty(),label+": authored zone exists")
				var order: Array = []
				for id in main.grid_ids:
					var car := Fixture.Car.new()
					car.name = id
					car.speed_mps = main.track_data.pace_speed_kph/3.6
					main.add_child(car)
					var driver := Fixture.FakeDriver.new()
					driver.name = "Driver"
					car.add_child(driver)
					order.append(car)
					if id == ("a" if human_pole else "d"): main.player = car
					else: main.ai_cars.append(car)
				main.formation_leader = order[0]
				main.pace_car.route.add_point(Vector3.ZERO)
				main.pace_car.route.add_point(Vector3(1,0,0))
				var start := Start.new()
				start.configure(main,order,single_file,17)
				start.formation_alignment_enabled = false
				start.green_requested.connect(func(): main.session.show_green())
				var length := start.circuit.get_baked_length()
				var leader = order[0]
				check(start.zone_end > start.zone_start and start.zone_end-start.zone_start < length*.25,label+": bounded zone")
				leader.position = start.circuit.sample_baked(fposmod(start.launch_at+1,length))
				start.step(.01)
				check(not start.launched,label+": pace interlock")
				main.pace_car.clear_of_track = true
				start.step(.01,false)
				check(not start.launched,label+": gathered interlock")
				leader.position = start.circuit.sample_baked(fposmod(start.zone_start-10,length))
				start.step(.01)
				check(not start.launched,label+": no early launch across lap wrap")
				leader.position = start.circuit.sample_baked(fposmod(start.launch_at+1,length))
				if human_pole:
					start.step(.01)
					if single_file:
						var control = preload("res://game/race/race_control.gd").new()
						control.main = main
						control.restart_launch = start
						check(is_inf(control.target_speed(leader)),label+": human throttle authority before green")
						check(not is_inf(control.target_speed(order[1])),label+": follower remains limited")
						control.free()
					check(not start.launched,label+": player chooses acceleration")
					leader.position = start.circuit.sample_baked(fposmod(start.zone_end+2,length))
				start.step(.01)
				check(start.released[0] and not start.released[1],label+": leader releases alone")
				leader.speed_mps += 1.0
				start.step(.01)
				var minimum_delay := .075
				var maximum_delay := .15
				for delay in start.reaction:
					check(delay >= minimum_delay and delay <= maximum_delay,label+": configured reaction range")
				start.step(minimum_delay-.01)
				check(not start.released[1],label+": reaction delay")
				start.step(maximum_delay-minimum_delay+.02)
				check(start.released[1],label+": first follower reacts")
				check(start.released[2] != single_file,label+": correct lane or single-file predecessor")
				for i in range(1,order.size()):
					order[i].speed_mps += 1.0
					start.step(.01)
					start.step(.31)
				check(start.complete and main.session.greens == 1,label+": one green and whole field released")
				for car in main.ai_cars:
					check(car.get_node("Driver").launches == 1,label+": release once")
					check(car.get_node("Driver").racecraft.green_launch_row_delay_remaining_s == 0.0,label+": no duplicate delay")
				if single_file:
					var departure := Start.new()
					departure.configure(main,order,true)
					departure.remove_car(order[1])
					check(departure.cars == [order[0],order[2],order[3]],label+": pit departure removes chain link")
					leader.position = departure.circuit.sample_baked(fposmod(departure.zone_end+1,length))
					departure.step(.01)
					leader.speed_mps += 1.0
					departure.step(.01)
					departure.step(.31)
					check(departure.released[1],label+": reaction skips departed predecessor")
				main.free()
				count += 1
	check(count > 0,"At least one race-enabled track was selected")
	for failure in failures: push_error(failure)
	print("ROLLING START ",count," scenarios, failures=",failures.size()," legacy zones=",zone_fallbacks)
	quit(0 if failures.is_empty() else 1)
