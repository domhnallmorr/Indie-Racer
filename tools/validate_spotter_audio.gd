extends SceneTree

const SpotterAudio = preload("res://game/race/spotter_audio.gd")
class EntrySpotter extends SpotterAudio:
	var entry_clips: Array[AudioStream] = []
	func _load_event(event: String) -> Array[AudioStream]:
		return entry_clips if event == PRE_RACE else []

class RaceControl extends Node:
	signal green_flag
	signal yellow_out
	signal yellow_out_debris
	signal pits_opened
	signal one_to_green
	signal restart_cancelled
	enum Phase { GREEN, OPEN, ONE_TO_GREEN, RESTART }
	var phase := Phase.GREEN
	var circuit := Curve3D.new()
	func active() -> bool: return phase != Phase.GREEN

class PaceCar extends Node:
	signal pulling_away
	enum Phase { LEADING, PULLING_AWAY }
	var phase := Phase.LEADING
	var speed_mps := 20.0
	var progress := 0.0
	var pull_away_distance := 800.0

class Main extends Node3D:
	var session = preload("res://game/race/session.gd").new()
	var track_data = preload("res://game/race/track_session_data.gd").new()
	var race_control := RaceControl.new()
	var pace_car := PaceCar.new()
	var rolling_start = null
	var formation_leader: Node3D
	var player: Node3D

var failures: Array[String] = []
var events: Array[String] = []
var played: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func tone(id: String, seconds: float = 0.1) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 8000
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	for i in range(int(8000*seconds)):
		samples.append(int(sin(i*TAU*440.0/8000.0)*16.0) & 255)
	stream.data = samples
	stream.set_meta("spotter_path", id)
	return stream

func run() -> void:
	await validate_pre_race_entry()
	var main := Main.new()
	root.add_child(main)
	main.add_child(main.session)
	main.add_child(main.race_control)
	main.add_child(main.pace_car)
	main.session.set_process(false)
	var track := Node3D.new()
	track.name = "MileOval"
	main.add_child(track)
	# Transformed track verifies that leader projections use track coordinates.
	track.position = Vector3(100, 20, -40)
	main.formation_leader = Node3D.new()
	main.add_child(main.formation_leader)
	main.player = Node3D.new()
	main.add_child(main.player)
	var circuit: Curve3D = main.race_control.circuit
	for p in [Vector3.ZERO, Vector3(1000,0,0), Vector3(1000,0,1000), Vector3(0,0,1000), Vector3.ZERO]:
		circuit.add_point(p)
	main.track_data.pace_speed_kph = 72.0
	main.track_data.green_point = Vector3(800,0,0)
	var audio := SpotterAudio.new()
	main.add_child(audio)
	audio.set_physics_process(false)
	# Keep validation independent of recordings the user has added to the pack.
	audio.clips_directory = "res://tmp/spotter_audio_validation_empty"
	audio.configure(main)
	audio.event_triggered.connect(func(event: String): events.append(event))
	audio.clip_started.connect(func(_event: String, path: String): played.append(path))
	main.session.start_race()
	main.race_control.yellow_out.emit()
	main.race_control.yellow_out_debris.emit()
	main.pace_car.progress = 606.0
	audio.update_formation()
	check(events.is_empty(), "No call more than eight seconds before pace-car departure")
	main.pace_car.progress = 610.0
	audio.update_formation()
	check(events == ["coming_to_green"], "Warning precedes pace-car departure by about eight seconds")
	audio.update_formation()
	check(events.size() == 1, "Empty bank still consumes the event once")
	check(not audio.play_event("missing_event"), "Missing event folder is silent")
	check(not audio.play_event("../coming_to_green"), "Event names cannot traverse folders")
	for mode in ["practice", "qualifying", "private_testing", "green", "finished"]:
		audio.reset()
		match mode:
			"practice": main.session.start_practice()
			"qualifying": main.session.start_qualifying()
			"private_testing": main.session.start_private_testing()
			"green":
				main.session.start_race()
				main.session.show_green()
			"finished": main.session.finish_race()
		audio.update_formation()
		if mode != "green":
			main.race_control.yellow_out.emit()
			main.race_control.yellow_out_debris.emit()
			main.pace_car.pulling_away.emit()
	check(events.count("coming_to_green") == 1, "No formation call in other sessions, at green or after finish")
	check(events.count("yellow_out") == 0, "No caution call in formation, other sessions or after finish")
	check(events.count("yellow_out_debris") == 0, "No debris call outside a running race")
	check(events.count("pacecar_in") == 0, "No pace-car call outside a race start/restart")
	main.session.start_race()
	audio.enabled = false
	audio.update_formation()
	check(not audio.coming_to_green_called, "Disabled audio does not consume the event")
	audio.enabled = true
	audio.update_formation()
	check(events.count("coming_to_green") == 2, "Reset rearms the next formation")
	check(absf(audio.estimated_seconds_to_pacecar_in()-190.0/24.0) < 0.01, "Warning allows for the pace car accelerating to its leading speed")
	validate_start_sequence(main, audio)
	audio.clips_directory = "res://content/vehicles/open_wheel"
	var original := load("res://content/vehicles/open_wheel/audio/internal_h1f.wav") as AudioStreamWAV
	var original_loop := original.loop_mode
	original.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var imported := audio._load_event("audio")
	check(imported.size() == 11, "Discovers imported WAV assets and ignores README/import sidecars")
	for stream in imported:
		check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Radio copies cannot loop")
	check(original.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Loading radio copies preserves donor loop settings")
	original.loop_mode = original_loop
	audio.banks["test"] = [tone("a"), tone("b")]
	audio.rng.seed = 42
	for i in range(12):
		check(audio.play_event("test"), "Generated test clip starts")
		check(audio.voice.playing and audio.voice.bus == "Spotter", "Playback uses the radio bus")
		check(not audio.play_event("test"), "Busy radio does not overlap or queue clips")
		audio.voice.stop()
		if played.size() > 1:
			check(played[-1] != played[-2], "Variants do not immediately repeat")
	audio.play_event("test")
	audio.banks["green_flag"] = [tone("green_a"), tone("green_b")]
	var greens_before: int = events.count("green_flag")
	main.session.show_green()
	check(events.count("green_flag") == greens_before+1, "Initial green triggers a call")
	check(audio.voice.playing and played.back().begins_with("green_"), "Green interrupts the older radio call")
	var first_green: String = played.back()
	main.session.show_green()
	check(events.count("green_flag") == greens_before+1, "Initial green cannot fire twice")
	main.race_control.green_flag.emit()
	check(events.count("green_flag") == greens_before+2, "Caution restart triggers the same green event")
	check(played.back().begins_with("green_") and played.back() != first_green, "Restart plays a different green variant immediately")
	main.race_control.green_flag.emit()
	check(events.count("green_flag") == greens_before+3, "Repeated restarts each trigger green")
	audio.banks["green_flag"] = []
	var previous_stream := audio.voice.stream
	var previous_plays := played.size()
	main.race_control.green_flag.emit()
	check(audio.voice.playing and audio.voice.stream == previous_stream and played.size() == previous_plays, "Empty green bank does not interrupt the current call")
	audio.enabled = false
	var previous_events := events.size()
	main.race_control.green_flag.emit()
	main.race_control.yellow_out.emit()
	check(events.size() == previous_events, "Disabled audio ignores green signals")
	audio.enabled = true
	audio.banks["yellow_out"] = [tone("yellow_a"), tone("yellow_b")]
	main.race_control.yellow_out.emit()
	check(events.count("yellow_out") == 1, "New caution triggers a yellow-out call")
	check(audio.voice.playing and played.back().begins_with("yellow_"), "Yellow interrupts the older radio call")
	var first_yellow: String = played.back()
	main.race_control.yellow_out.emit()
	check(events.count("yellow_out") == 2 and played.back() != first_yellow, "Later cautions use random variants without immediate repeats")
	audio.banks["yellow_out"] = []
	previous_stream = audio.voice.stream
	previous_plays = played.size()
	main.race_control.yellow_out.emit()
	check(audio.voice.playing and audio.voice.stream == previous_stream and played.size() == previous_plays, "Empty caution bank does not interrupt the current call")
	audio.banks["yellow_out_debris"] = [tone("debris_a"), tone("debris_b")]
	var generic_yellows: int = events.count("yellow_out")
	main.race_control.yellow_out_debris.emit()
	check(events.count("yellow_out_debris") == 1 and events.count("yellow_out") == generic_yellows, "Debris uses its separate event without the generic call")
	check(audio.voice.playing and played.back().begins_with("debris_"), "Debris immediately interrupts the older call")
	audio.banks["yellow_out_debris"] = []
	audio.banks["yellow_out"] = [tone("generic_fallback")]
	previous_stream = audio.voice.stream
	previous_plays = played.size()
	main.race_control.yellow_out_debris.emit()
	check(audio.voice.playing and audio.voice.stream == previous_stream and played.size() == previous_plays, "Empty debris bank stays silent without generic fallback")
	audio.enabled = false
	previous_events = events.size()
	main.race_control.yellow_out_debris.emit()
	check(events.size() == previous_events, "Disabled audio ignores debris signals")
	audio.enabled = true
	previous_events = events.size()
	main.session.finish_race()
	check(not audio.voice.playing, "Session finish stops radio playback")
	main.race_control.green_flag.emit()
	main.race_control.yellow_out.emit()
	main.race_control.yellow_out_debris.emit()
	check(events.size() == previous_events, "Finished sessions ignore flag signals")
	validate_pit_open(main, audio)
	validate_traffic(main, audio)
	validate_clear(main, audio)
	# The mixer runs on another thread; allow it to drain the rapid test calls.
	await create_timer(0.3).timeout
	main.free()
	if "--integration" in OS.get_cmdline_user_args():
		for track_id in ["mile_oval", "indianapolis"]:
			await validate_live_start(track_id)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("SPOTTER AUDIO PASSED: race-entry pep talks, pace-car handoff sequence, clip-length timing, session gating, clip discovery, flags, cautions, pit opening and traffic calls.")
	quit(0 if failures.is_empty() else 1)

func validate_pit_open(main: Main, audio: Node) -> void:
	audio.banks["pitopen"] = [tone("pitopen_a"), tone("pitopen_b")]
	var before := played.size()
	main.race_control.phase = main.race_control.Phase.OPEN
	main.race_control.pits_opened.emit()
	check(played.size() == before, "Finished races suppress pit opening calls")
	main.session.start_race()
	main.race_control.pits_opened.emit()
	check(played.size() == before, "Formation suppresses pit opening calls")
	main.session.show_green()
	main.race_control.phase = main.race_control.Phase.GREEN
	main.race_control.pits_opened.emit()
	check(played.size() == before, "Green running suppresses pit opening calls")
	main.race_control.phase = main.race_control.Phase.OPEN
	audio.play_event("test")
	main.race_control.pits_opened.emit()
	check(audio.current_event == "pitopen" and played.size() == before+2, "Opening the pits under caution interrupts an older call")
	var first_clip: String = played.back()
	main.race_control.pits_opened.emit()
	check(played.size() == before+3 and played.back() != first_clip, "Later pit openings choose another clip")
	main.session.finish_race()
	main.race_control.phase = main.race_control.Phase.GREEN

func validate_traffic(main: Main, audio: Node) -> void:
	const Spotter = preload("res://game/race/spotter.gd")
	var both := Spotter.LEFT | Spotter.RIGHT
	audio.banks["inside"] = [tone("inside")]
	audio.banks["outside"] = [tone("outside")]
	var before := played.size()
	audio.update_traffic(both, both, true)
	check(played.size() == before, "Finished sessions suppress traffic calls")
	main.session.start_practice()
	audio.update_traffic(both, both, true)
	check(played.size() == before+1 and audio.current_event == "inside", "Inside starts immediately on the left")
	audio.voice.stop()
	audio._physics_process(1.9)
	audio.update_traffic(both, both, true)
	check(played.size() == before+1, "Traffic calls wait two seconds between starts")
	audio._physics_process(0.11)
	audio.update_traffic(both, both, true)
	check(audio.current_event == "outside", "Both occupied sides alternate calls")
	audio._physics_process(2.0)
	audio.update_traffic(both, both, true)
	check(played.size() == before+2, "Traffic waits for the voice to finish after the interval")
	audio.voice.stop()
	audio.update_traffic(0, 0, true)
	check(played.size() == before+2, "Cleared cars do not play a delayed call")
	audio.update_traffic(Spotter.RIGHT, Spotter.RIGHT, true)
	check(audio.current_event == "outside" and played.size() == before+3, "Only the current side is announced")
	main.session.start_race()
	audio.banks["green_flag"] = [tone("traffic_green")]
	main.session.show_green()
	check(audio.current_event == "green_flag", "Green takes priority over an active traffic call")
	audio.reset()
	audio.inside_side = Spotter.RIGHT
	audio.update_traffic(Spotter.RIGHT, Spotter.RIGHT, true)
	check(audio.current_event == "inside", "Right is inside on a clockwise track")

func validate_clear(main: Main, audio: Node) -> void:
	const Spotter = preload("res://game/race/spotter.gd")
	var side := Spotter.RIGHT
	audio.reset()
	main.session.start_practice()
	audio.banks["clear"] = [tone("clear")]
	var before := played.count("clear")
	audio.update_traffic(0, 0, true)
	check(played.count("clear") == before, "Empty track does not announce clear at startup")
	audio.update_traffic(side, side, true)
	audio.voice.stop()
	audio._physics_process(1.9)
	audio.update_traffic(0, 0, true)
	check(played.count("clear") == before, "Clear waits for the two-second interval")
	audio._physics_process(0.11)
	audio.update_traffic(0, side, true)
	check(played.count("clear") == before, "Returning overlap holds clear until the side is confirmed vacant")
	audio.update_traffic(0, 0, true)
	check(played.count("clear") == before+1, "Clear plays once when the radio and both sides are free")
	audio.voice.stop()
	audio._physics_process(2.0)
	audio.update_traffic(0, 0, true)
	check(played.count("clear") == before+1, "Clear does not repeat while the track stays empty")
	audio.update_traffic(side, side, true)
	audio.update_traffic(0, 0, false)
	audio.voice.stop()
	audio._physics_process(2.0)
	audio.update_traffic(0, 0, true)
	check(played.count("clear") == before+1, "Returning from the menu does not replay stale clearance")

func validate_pre_race_entry() -> void:
	for mode in ["race", "practice", "qualifying", "private_testing", "finished", "disabled", "empty"]:
		var main := Main.new()
		root.add_child(main)
		main.add_child(main.session)
		main.add_child(main.race_control)
		main.add_child(main.pace_car)
		main.session.set_process(false)
		match mode:
			"practice": main.session.start_practice()
			"qualifying": main.session.start_qualifying()
			"private_testing": main.session.start_private_testing()
			_:
				main.session.start_race()
				if mode == "finished": main.session.finish_race()
		var audio := EntrySpotter.new()
		audio.entry_clips.assign([tone("pep_a", 12.0), tone("pep_b", 12.0)] if mode != "empty" else [])
		audio.enabled = mode != "disabled"
		main.add_child(audio)
		audio.set_physics_process(false)
		var entry_events: Array[String] = []
		var entry_plays: Array[String] = []
		audio.event_triggered.connect(func(event: String): entry_events.append(event))
		audio.clip_started.connect(func(_event: String, path: String): entry_plays.append(path))
		audio.configure(main)
		if mode in ["race", "empty"]:
			check(entry_events == ["pre_race"], mode+": configure triggers one race-entry event")
			audio._call_pre_race()
			check(entry_events.size() == 1, mode+": repeated entry notification does not replay the pep talk")
			if mode == "empty":
				check(entry_plays.is_empty() and not audio.voice.playing, "Empty pep-talk folder stays silent")
			else:
				check(entry_plays.size() == 1 and entry_plays[0] in ["pep_a", "pep_b"] and audio.voice.playing, "Race entry immediately plays a random pep talk")
				audio.banks["coming_to_green"] = [tone("ready")]
				main.pace_car.progress = 800.0
				audio.update_formation()
				check(audio.current_event == "coming_to_green" and entry_plays.back() == "ready", "Start preparation interrupts a long pep talk")
				main.session.show_green()
				main.race_control.phase = main.race_control.Phase.ONE_TO_GREEN
				main.race_control.one_to_green.emit()
				audio.reset()
				audio.reload_clips()
				audio._call_pre_race()
				check(entry_events.count("pre_race") == 1, "Flags, restarts, resets and clip reloads do not replay the pep talk")
		else:
			check(entry_events.is_empty() and entry_plays.is_empty(), mode+": no pre-race call")
		audio.reset()
		if mode == "race":
			await create_timer(0.3).timeout
		main.free()

func validate_start_sequence(main: Main, audio) -> void:
	audio.reset()
	audio.banks["coming_to_green"] = [tone("long_warning", 12.0)]
	audio.banks["pacecar_in"] = [tone("pace_in")]
	main.pace_car.progress = 500.0 # 12.5 seconds at the upper leading speed.
	audio.update_formation()
	check(audio.coming_to_green_called and audio.current_event == "coming_to_green", "Long clips bring the warning forward to leave room before departure")
	var before := played.size()
	main.pace_car.phase = main.pace_car.Phase.PULLING_AWAY
	main.pace_car.pulling_away.emit()
	check(audio.pending_pacecar_in and played.size() == before, "Handoff waits for a warning that is still speaking")
	main.pace_car.pulling_away.emit()
	check(played.size() == before, "Duplicate handoff cannot queue another call")
	audio.voice.stop()
	audio.voice.finished.emit()
	check(played.size() == before+1 and played.back() == "pace_in", "Pace-car call follows the complete warning")
	# An abnormally short formation still preserves the order of the two calls.
	audio.reset()
	before = played.size()
	main.pace_car.pulling_away.emit()
	check(audio.current_event == "coming_to_green" and audio.pending_pacecar_in, "Late handoff first supplies a missing warning")
	main.session.show_green()
	audio.voice.stop()
	audio.voice.finished.emit()
	check(played.size() == before+1 and not audio.pending_pacecar_in, "Green discards a stale deferred handoff")
	# One-to-green announces each restart attempt; a wave-off cancels its calls.
	main.race_control.phase = main.race_control.Phase.ONE_TO_GREEN
	main.race_control.one_to_green.emit()
	check(audio.current_event == "coming_to_green", "Restart's final pace lap announces coming to green")
	before = played.size()
	main.race_control.one_to_green.emit()
	check(played.size() == before, "Repeated one-to-green notification is silent")
	main.race_control.phase = main.race_control.Phase.RESTART
	main.pace_car.pulling_away.emit()
	check(audio.pending_pacecar_in, "Restart handoff also preserves the warning")
	main.race_control.phase = main.race_control.Phase.OPEN
	main.race_control.restart_cancelled.emit()
	audio.voice.finished.emit()
	check(not audio.voice.playing and not audio.pending_pacecar_in, "Waved-off restart stops and discards preparation calls")
	main.race_control.phase = main.race_control.Phase.ONE_TO_GREEN
	main.race_control.one_to_green.emit()
	check(audio.current_event == "coming_to_green" and played.size() == before+1, "A later restart attempt rearms the warning")
	audio.reset()
	audio.banks["coming_to_green"] = []
	audio.banks["pacecar_in"] = []
	main.race_control.phase = main.race_control.Phase.GREEN
	main.pace_car.phase = main.pace_car.Phase.LEADING
	main.session.start_race()

func validate_live_start(track_id: String) -> void:
	Engine.physics_ticks_per_second = 120
	root.set_meta("roster_selection", {"file": "res://content/rosters/icr2_test/manifest.json",
		"seed": 42, "session_mode": "race", "track_id": track_id, "incident_mode": "off",
		"qualifying_grid": ["West", "Grant", "player"], "ai_telemetry": false, "player_telemetry": false})
	var scene = load("res://game/main/main.tscn").instantiate()
	scene.batch_static_visuals = false
	var radio = scene.get_node("SpotterAudio")
	var entry_events: Array[String] = []
	radio.event_triggered.connect(func(event: String):
		if event == "pre_race": entry_events.append(event))
	root.add_child(scene)
	check(radio.main == scene, "Live race configures the radio controller")
	check(entry_events == ["pre_race"], track_id+": live race entry triggers the pep talk once")
	# Keep the headless player out of the formation and outside the pit mute zone.
	scene.player.global_transform = scene.get_node("MileOval").global_transform*scene.track_data.pit_box_transform()
	scene.player.reset_dynamics()
	scene.player.set_physics_process(false)
	scene.player.global_position += Vector3.UP * 100.0
	scene._update_pit_state()
	check(not scene.player_state.is_in_pit_lane, track_id+": live radio fixture is outside pit lane")
	radio.banks["coming_to_green"] = [tone("live_start")]
	radio.banks["green_flag"] = [tone("live_green")]
	radio.banks["yellow_out"] = [tone("live_yellow")]
	radio.banks["yellow_out_debris"] = [tone("live_debris")]
	radio.banks["pacecar_in"] = [tone("live_pace_in")]
	var call_ticks: Array[int] = []
	var green_ticks: Array[int] = []
	var yellow_ticks: Array[int] = []
	var debris_ticks: Array[int] = []
	var pace_ticks: Array[int] = []
	var handoff_ticks: Array[int] = []
	scene.pace_car.pulling_away.connect(func(): handoff_ticks.append(Engine.get_physics_frames()))
	radio.clip_started.connect(func(event: String, _path: String):
		if event == "coming_to_green": call_ticks.append(Engine.get_physics_frames())
		if event == "green_flag": green_ticks.append(Engine.get_physics_frames())
		if event == "yellow_out": yellow_ticks.append(Engine.get_physics_frames())
		if event == "yellow_out_debris": debris_ticks.append(Engine.get_physics_frames())
		if event == "pacecar_in": pace_ticks.append(Engine.get_physics_frames()))
	check(not scene.race_control.call_caution("Formation test"), track_id+": no caution during formation")
	check(not scene.race_control.call_caution("Debris on track", scene.race_control.CautionCause.DEBRIS), track_id+": no debris caution during formation")
	check(debris_ticks.is_empty(), track_id+": rejected debris caution stays silent")
	check(yellow_ticks.is_empty(), track_id+": rejected caution stays silent")
	var green_tick := -1
	for tick in range(30000):
		await physics_frame
		if scene.session.status == scene.session.Status.RUNNING:
			green_tick = Engine.get_physics_frames()
			break
	check(green_tick >= 0, track_id+": formation reaches green")
	check(call_ticks.size() == 1, track_id+": one clip plays before green")
	check(handoff_ticks.size() == 1 and pace_ticks.size() == 1, track_id+": one initial handoff call")
	if call_ticks.size() == 1 and handoff_ticks.size() == 1 and pace_ticks.size() == 1:
		var lead_seconds := float(handoff_ticks[0]-call_ticks[0])/120.0
		print("LIVE SPOTTER ", track_id, ": warning ", lead_seconds, " seconds before pace-car handoff")
		check(lead_seconds >= 7.0, track_id+": warning leaves at least the configured preparation time before handoff")
		check(pace_ticks[0] == handoff_ticks[0] and pace_ticks[0] < green_tick, track_id+": pace-car call matches the actual handoff and precedes green")
	check(green_ticks.size() == 1, track_id+": initial green plays one clip")
	var control = scene.race_control
	var laps_before: Array = scene.lap_timing.entries.map(func(entry: Dictionary): return entry.laps)
	for restart in range(2):
		check(control.call_caution("Debris on track" if restart == 0 else "Mechanical failure"), track_id+": ordinary caution accepted regardless of display text")
		check(yellow_ticks.size() == restart+1 and radio.voice.stream.get_meta("spotter_path") == "live_yellow", track_id+": new caution plays one priority call")
		check(debris_ticks.is_empty(), track_id+": non-debris causes cannot trigger debris audio")
		check(not control.call_caution("Additional incident"), track_id+": duplicate caution rejected")
		check(yellow_ticks.size() == restart+1, track_id+": existing yellow does not repeat call")
		var warnings_before: int = call_ticks.size()
		control.phase = control.Phase.ONE_TO_GREEN
		control.one_to_green.emit()
		check(call_ticks.size() == warnings_before+1, track_id+": coming-to-green plays on the final pace lap")
		control.call_caution("Restart waved off")
		check(control.phase == control.Phase.OPEN and yellow_ticks.size() == restart+1, track_id+": waved-off restart does not repeat yellow")
		check(not radio.voice.playing and not radio.pending_pacecar_in, track_id+": wave-off cancels preparation audio")
		control.phase = control.Phase.ONE_TO_GREEN
		control.one_to_green.emit()
		check(call_ticks.size() == warnings_before+2, track_id+": next restart attempt announces a fresh warning")
		control.phase = control.Phase.RESTART
		scene.pace_car.phase = scene.pace_car.Phase.CAUTION
		scene.pace_car.return_from_caution()
		check(radio.pending_pacecar_in and pace_ticks.size() == restart+1, track_id+": restart handoff waits for the current warning")
		radio.voice.stop()
		radio.voice.finished.emit()
		check(pace_ticks.size() == restart+2 and radio.current_event == "pacecar_in", track_id+": restart handoff follows the warning")
		scene.pace_car.return_from_caution()
		check(pace_ticks.size() == restart+2 and handoff_ticks.size() == restart+2, track_id+": repeated return request cannot repeat the handoff")
		control._restart()
		check(green_ticks.size() == restart+2, track_id+": restart plays exactly one green clip")
		control._restart()
		check(green_ticks.size() == restart+2, track_id+": duplicate cleanup does not replay green")
	check(scene.lap_timing.entries.map(func(entry: Dictionary): return entry.laps) == laps_before, track_id+": restart audio preserves scored laps")
	# Exercise the real debris incident path, without waiting for its seeded schedule.
	scene.session.incident_mode = "ai_only"
	control.scripted_incident_until = -INF
	scene.incidents.failure_progress = INF
	scene.incidents.debris_progress = 0.0
	scene.incidents._physics_process(0.0)
	check(control.active() and control.reason == "Debris on track", track_id+": debris incident throws a caution")
	check(debris_ticks.size() == 1 and yellow_ticks.size() == 2 and radio.voice.stream.get_meta("spotter_path") == "live_debris", track_id+": debris selects its exclusive priority call")
	check(not control.call_caution("More debris", control.CautionCause.DEBRIS) and debris_ticks.size() == 1, track_id+": existing debris caution does not repeat")
	scene.incidents._physics_process(0.0)
	check(debris_ticks.size() == 1, track_id+": consumed debris incident does not repeat")
	scene.session.finish_race()
	check(green_ticks.size() == 3, track_id+": finishing under yellow does not call green")
	check(not radio.voice.playing, track_id+": finishing stops the radio")
	check(pace_ticks.size() == 3, track_id+": returning the pace car after finish stays silent")
	check(entry_events.size() == 1, track_id+": starts and cautions do not repeat the pep talk")
	check(not control.call_caution("After finish") and yellow_ticks.size() == 2, track_id+": finished race does not call yellow")
	check(not control.call_caution("Debris after finish", control.CautionCause.DEBRIS) and debris_ticks.size() == 1, track_id+": finished race does not call debris")
	await create_timer(0.15).timeout
	scene.free()
