extends SceneTree
const Start = preload("res://game/race/indy_start.gd")
class FakeDriver extends Node:
	var formation_speed_kph := 100.0
	var racecraft := {"green_launch_row_delay_remaining_s":9.0}
	var launches := 0
	func release_to_race() -> void: launches += 1
class Car extends Node3D:
	var speed_mps := 100.0/3.6
class Session extends RefCounted:
	enum Status { FORMATION, RUNNING }
	var status := Status.FORMATION
	var greens := 0
	func show_green() -> void:
		status = Status.RUNNING
		greens += 1
class Main extends Node3D:
	var active_seed := 42
	var grid_ids := ["a","b","c","d"]
	var player
	var ai_cars: Array = []
	var formation_leader
	var track_data = preload("res://game/race/track_session_data.gd").new()
	var pace_car := {"route":Curve3D.new(),"clear_of_track":false,"pull_away_distance":0.0}
	var race_control = null
	var session := Session.new()
	func _car_id(car) -> String: return str(car.name)
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	for human_pole in [false,true]:
		var main := Main.new()
		root.add_child(main)
		var track := Node3D.new()
		track.name = "MileOval"
		main.add_child(track)
		main.track_data.load_config("res://content/tracks/indianapolis/session.json")
		check(is_equal_approx(main.track_data.grid_row_spacing_m,30.48),"Indy spacing 100 ft / 30.48 m")
		for id in main.grid_ids:
			var car := Car.new()
			car.name = id
			main.add_child(car)
			var driver := FakeDriver.new()
			driver.name = "Driver"
			car.add_child(driver)
			if id == ("a" if human_pole else "d"): main.player = car
			else: main.ai_cars.append(car)
		main.formation_leader = main.get_node("a")
		main.pace_car.route.add_point(Vector3(-500,0,-350))
		main.pace_car.route.add_point(Vector3(-750,0,0))
		var start := Start.new()
		start.configure(main)
		var leader = start.cars[0]
		start.cars[1].speed_mps = 25.0 # Lane correction can leave a car below nominal pace.
		check(start.launch_at >= start.zone_start and start.launch_at <= start.zone_end,"Launch within T4 window")
		leader.position = start.circuit.sample_baked(start.launch_at+1)
		start.step(.01)
		check(not start.launched,"Pace car interlock")
		main.pace_car.clear_of_track = true
		if human_pole:
			leader.position = start.circuit.sample_baked(start.zone_start-30)
			leader.speed_mps = 32.0
			start.step(.01)
			check(not start.launched,"Early human acceleration does not trigger start")
			leader.position = start.circuit.sample_baked(start.zone_start+30)
			leader.speed_mps = 100.0/3.6
			start.step(.01)
			check(not start.launched,"Human pole controls launch")
			leader.position = start.circuit.sample_baked(start.zone_end+2)
			start.step(.01)
			check(main.session.greens == 1,"Hesitant human receives green at zone end")
			start.step(1.0)
			check(not start.released[1],"Green alone does not launch followers past hesitant player")
			leader.speed_mps = 32.0
		start.step(.01)
		check(start.launched and start.released[0],"Leader launched")
		check(not start.released[1] and not start.released[2],"Field is not released in unison")
		leader.speed_mps = 33.0
		start.step(.01)
		check(main.session.greens == 1,"One green follows leader acceleration")
		# A human leader can trigger observation one 10 ms tick earlier.
		start.step(.06)
		check(not start.released[1],"Reaction time enforced")
		start.step(.21)
		check(start.released[1] and start.released[2],"Front partner and next row react")
		check(not start.released[3],"Next lane waits for actual acceleration")
		start.cars[1].speed_mps = 25.2
		start.step(.31)
		check(not start.released[3],"A 0.2 m/s gain must not trigger the next row")
		start.cars[1].speed_mps = 25.4
		start.step(.01)
		start.step(.31)
		check(start.complete,"Reaction reaches entire field even when a corrected lane remains below nominal pace")
		for car in main.ai_cars:
			check(car.get_node("Driver").launches == 1,"Each AI released once")
			check(car.get_node("Driver").racecraft.green_launch_row_delay_remaining_s == 0.0,"No duplicate row delay")
		main.free()
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("INDY START PASSED: AI/player pole, pace interlock, launch zone, spacing, reaction propagation.")
	quit(0 if failures.is_empty() else 1)
