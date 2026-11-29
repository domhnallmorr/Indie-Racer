extends SceneTree
var failures: Array[String] = []
const Reference = preload("res://tools/fixtures/gdscript_ai_reference.gd")
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func run() -> void:
	for track_id in ["pikes_peak","phoenix","homestead","indianapolis"]:
		root.set_meta("roster_selection",{"track_id":track_id,"file":"res://content/rosters/icr2_test/manifest.json","session_mode":"practice","player_telemetry":false,"ai_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		main.process_mode = Node.PROCESS_MODE_DISABLED
		var car = main.ai_cars[0]
		var d = car.get_node("Driver")
		check(d.profile_ready,track_id+" profile loads")
		d.mode = d.Mode.RACING
		d.racecraft.nearby.clear()
		d.racecraft.launch_weight = 0
		car.slipstream_enabled = false
		car.dirty_air_enabled = false
		car.speed_mps = 80
		car.player_state.tyre_warmup_laps = 4
		check(not d.lane_speed_profiles.is_empty() == (track_id in ["pikes_peak","homestead"]),track_id+" opt-in isolation")
		for at in [70,97,124,180,282,462,635]:
			d.index = at % d.race.size()
			for choice in [-1.0,0.0,1.0]:
				d.racecraft.lane = choice
				d.racecraft.target_lane = choice
				car.global_position = car.track.to_global(d.race[d.index])
				if track_id not in ["pikes_peak","homestead"]:
					var expected: float = Reference.planned_speed(d)
					if d.groove_speed.enabled:
						expected = minf(expected,d.groove_speed.limit(d,0,d.groove_speed.effective_choice(d)))
					check(absf(d._planned_speed()-expected) < .00001,track_id+" legacy numerical parity")
					continue
				var base: float = d._planned_speed()
				d.racecraft.lane = 0
				d.racecraft.target_lane = 0
				check(absf(d._planned_speed()-base) < .00001,"Target lane alone does not slow RACE")
				var path = d.racecraft.inside if choice < 0 else d.racecraft.outside
				var previous_speed := base
				for weight in [.25,.5,.75,1.0]:
					car.global_position = car.track.to_global(d.race[d.index].lerp(path[d.index],weight))
					var speed: float = d._planned_speed()
					check(is_finite(speed) and speed > 0 and speed <= base+.1,"Physical lane cap is finite and cannot boost pace")
					check(absf(speed-previous_speed) < 2.0,"Lane-speed blend has no abrupt switch")
					previous_speed = speed
			if track_id == "pikes_peak" and at == 97:
				car.global_position = car.track.to_global(d.race[d.index])
				d.racecraft.lane = -1
				d.racecraft.target_lane = -1
				var profiles: Dictionary = d.lane_speed_profiles
				var updated: float = d._planned_speed()
				d.lane_speed_profiles = {}
				var previous: float = d._planned_speed()
				d.lane_speed_profiles = profiles
				print("TURN 1 RACE beside passing car: old=",previous*3.6," new=",updated*3.6)
				check(updated > previous+5.0,"Reported turn 1 encounter no longer imposes unrelated lane cap")
		main.free()
		await process_frame
	for failure in failures: push_error(failure)
	print("LANE SPEED VALIDATION: ","PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
