extends SceneTree
## Run with --main-pack to verify the exported Phoenix resources, not the source tree.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.set_meta("roster_selection",{"track_id":"phoenix","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var driver = main.ai_cars[0].get_node("Driver")
	var ok: bool = driver.profile_ready and driver.racecraft.enabled and driver.lane_speed_profiles.size() == 2
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/phoenix/ai/race.lp.json"))
	ok = ok and profile.lane_speed_mps.inside[roundi(450.0/1609.802216*driver.race.size())] > 240.0/3.6
	var paint_clip := false
	for p in driver.race:
		if p.x > 0 and p.x < 10 and p.z > -168.7: paint_clip = true
	ok = ok and paint_clip
	var fence: Mesh = main.get_node("MileOval/InfieldAndFence/InnerCatchFence").mesh
	for p in fence.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if p.x > -100 and p.x < 180 and p.z > 140 and p.z < 155: ok = false
	print("PHOENIX EXPORTED CONTENT ","PASSED" if ok else "FAILED")
	main.free()
	quit(0 if ok else 1)
