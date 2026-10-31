extends SceneTree
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var main = load("res://game/main/practice.gd").new()
	check(main.roster.load_roster("res://content/rosters/irl_2001/manifest.json"),"Load IRL roster")
	main.track_session_file = "res://content/tracks/indianapolis/session.json"
	main.session_mode = "race"
	main.active_seed = 42
	main._build_grid({})
	var first: Array = main.grid_ids.duplicate()
	check(first.size() == main.roster.entries.size()+1 and first.back() == "player","Complete grid with player last")
	check(main.player_grid_slot == first.size()-1,"Player grid slot at rear")
	main._build_grid({})
	check(first == main.grid_ids,"Same weekend reproduces grid")
	var orders := {}
	for seed_value in range(24):
		main.active_seed = seed_value
		main._build_grid({})
		orders[str(main.grid_ids)] = true
	check(orders.size() > 1,"Weekend variation changes grid")
	var saved := first.duplicate()
	saved.erase("player")
	saved.push_front("player")
	main._build_grid({"qualifying_grid":saved})
	check(main.grid_ids == saved and main.player_grid_slot == 0,"Actual qualifying overrides simulation")
	main.roster.entries.resize(2)
	main.roster.data.erase("race_grid")
	main.roster.entries[0].icr2_lap_s = 15.0
	main.roster.entries[1].icr2_lap_s = 60.0
	for seed_value in range(12):
		main.active_seed = seed_value
		main._build_grid({})
		check(main.grid_ids[0] == main.roster.entries[0].id,"Large pace advantage beats random variation")
	main.session_mode = "practice"
	main._build_grid({})
	check(main.grid_ids == [main.roster.entries[0].id,main.roster.entries[1].id,"player"],"Practice order unchanged")
	check(main.roster.load_roster("res://content/rosters/club_1996/manifest.json"),"Load bicycle roster")
	main.ai_profiles = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/mile_oval/ai/profiles.json")).classes
	main.session_mode = "race"
	main._build_grid({})
	check(main.grid_ids.size() == main.roster.entries.size()+1 and main.grid_ids.back() == "player","Bicycle roster also simulates")
	main.free()
	for failure in failures: push_error(failure)
	print("SIMULATED QUALIFYING PASSED" if failures.is_empty() else "SIMULATED QUALIFYING FAILED")
	quit(0 if failures.is_empty() else 1)
