extends SceneTree
## Sequential rendered soak: --script tools/profile_session_resources.gd -- --seconds=180
## Headless runs exercise simulation/cleanup only, not GPU/driver allocations.
func _initialize() -> void:
	call_deferred("profile")

func profile() -> void:
	var seconds := 180.0
	var cycles := 2
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seconds="): seconds = float(argument.trim_prefix("--seconds="))
		if argument.begins_with("--cycles="): cycles = int(argument.trim_prefix("--cycles="))
	assert(seconds > 0 and cycles > 0)
	for cycle in range(cycles):
		for track in ["indianapolis","phoenix"]:
			root.set_meta("roster_selection",{"track_id":track,"file":"res://content/rosters/irl_2001/manifest.json","seed":42,"session_mode":"practice","incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
			var main = load("res://game/main/main.tscn").instantiate()
			root.add_child(main)
			# Exercise the whole field in short tests instead of waiting up to
			# seven minutes for the normal practice departure schedule.
			for i in range(main.ai_cars.size()):
				main.ai_cars[i].get_node("Driver").release_delay = i*0.5
			var counter = main.get_node("HUD/FPSCounter")
			counter.diagnostics_directory = "res://tmp/resource_soak/frames"
			var logger = counter.get_child(0)
			logger.diagnostics_directory = "res://tmp/resource_soak"
			var started := Time.get_ticks_msec()
			while Time.get_ticks_msec()-started < seconds*1000:
				await process_frame
			print("RESOURCE SOAK ",JSON.stringify({"cycle":cycle,"track":track,"path":logger.diagnostics_path,"sample":logger.sample(Time.get_ticks_msec())}))
			main.free()
			for frame in range(5): await process_frame
			print("RESOURCE CLEANUP ",JSON.stringify({"cycle":cycle,"track":track,"engine_bytes":OS.get_static_memory_usage(),"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),"orphans":Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)}))
	quit()
