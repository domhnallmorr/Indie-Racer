extends Node
## Non-positional radio calls. Event names match folders under audio/spotter.
signal event_triggered(event: String)
signal clip_started(event: String, path: String)

const AUDIO_BUS := "Spotter"
const PRE_RACE := "pre_race"
const COMING_TO_GREEN := "coming_to_green"
const GREEN_FLAG := "green_flag"
const YELLOW_OUT := "yellow_out"
const YELLOW_OUT_DEBRIS := "yellow_out_debris"
const PIT_OPEN := "pitopen"
const PACECAR_IN := "pacecar_in"
const INSIDE := "inside"
const OUTSIDE := "outside"
const CLEAR := "clear"
const SPOTTER = preload("res://game/race/spotter.gd")
@export_dir var clips_directory := "res://audio/spotter"
@export var enabled := true
@export_range(-40.0, 6.0) var volume_db := 0.0
@export_range(1.0, 120.0) var coming_to_green_lead_seconds := 8.0
@export_range(0.5, 10.0, 0.1) var traffic_call_interval_seconds := 2.0
var main: Node
var voice: AudioStreamPlayer
var banks: Dictionary = {}
var last_clip: Dictionary = {}
var rng := RandomNumberGenerator.new()
var pre_race_called := false
var coming_to_green_called := false
var pacecar_in_called := false
var pending_pacecar_in := false
var current_event := ""
var update_seconds := 0.0
var traffic_cooldown := 0.0
var inside_side := SPOTTER.LEFT
var last_traffic_event := ""
var clear_armed := false
var in_pit_lane := false

func _ready() -> void:
	if AudioServer.get_bus_index(AUDIO_BUS) < 0:
		var index := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, AUDIO_BUS)
		AudioServer.set_bus_send(index, "Master")
	voice = AudioStreamPlayer.new()
	voice.name = "RadioVoice"
	voice.bus = AUDIO_BUS
	add_child(voice)
	voice.finished.connect(_on_voice_finished)
	rng.randomize()

func configure(scene: Node, clockwise: bool = false) -> void:
	main = scene
	inside_side = SPOTTER.RIGHT if clockwise else SPOTTER.LEFT
	reset()
	# Prepare connected calls before driving, avoiding loads at the triggers.
	reload_clips()
	main.session.finished.connect(reset)
	main.session.checkered_flag.connect(reset)
	main.session.green_flag.connect(_on_race_flag.bind(GREEN_FLAG))
	main.race_control.green_flag.connect(_on_race_flag.bind(GREEN_FLAG))
	main.race_control.yellow_out.connect(_on_race_flag.bind(YELLOW_OUT))
	main.race_control.yellow_out_debris.connect(_on_race_flag.bind(YELLOW_OUT_DEBRIS))
	main.race_control.pits_opened.connect(_on_pits_opened)
	main.race_control.one_to_green.connect(_on_one_to_green)
	main.race_control.restart_cancelled.connect(_cancel_start_sequence)
	if main.pace_car != null:
		main.pace_car.pulling_away.connect(_on_pacecar_in)
	_call_pre_race()

func _call_pre_race() -> void:
	if pre_race_called or not enabled:
		return
	if main.session.session_type != main.session.SessionType.RACE or main.session.status != main.session.Status.FORMATION:
		return
	pre_race_called = true
	event_triggered.emit(PRE_RACE)
	play_event(PRE_RACE)

func set_in_pit_lane(value: bool) -> void:
	in_pit_lane = value
	if in_pit_lane:
		pending_pacecar_in = false
		traffic_cooldown = 0.0
		last_traffic_event = ""
		clear_armed = false
		current_event = ""
		voice.stop()

func reset() -> void:
	_reset_start_sequence()
	update_seconds = 0.0
	traffic_cooldown = 0.0
	last_traffic_event = ""
	clear_armed = false
	current_event = ""
	voice.stop()

func _reset_start_sequence() -> void:
	coming_to_green_called = false
	pacecar_in_called = false
	pending_pacecar_in = false

func _cancel_start_sequence() -> void:
	_reset_start_sequence()
	if current_event in [COMING_TO_GREEN, PACECAR_IN]:
		voice.stop()
		current_event = ""

func reload_clips() -> void:
	banks.clear()
	last_clip.clear()
	banks[PRE_RACE] = _load_event(PRE_RACE)
	banks[COMING_TO_GREEN] = _load_event(COMING_TO_GREEN)
	banks[GREEN_FLAG] = _load_event(GREEN_FLAG)
	banks[YELLOW_OUT] = _load_event(YELLOW_OUT)
	banks[YELLOW_OUT_DEBRIS] = _load_event(YELLOW_OUT_DEBRIS)
	banks[PIT_OPEN] = _load_event(PIT_OPEN)
	banks[PACECAR_IN] = _load_event(PACECAR_IN)
	banks[INSIDE] = _load_event(INSIDE)
	banks[OUTSIDE] = _load_event(OUTSIDE)
	banks[CLEAR] = _load_event(CLEAR)

func _load_event(event: String) -> Array[AudioStream]:
	var clips: Array[AudioStream] = []
	var directory := clips_directory.path_join(event)
	if not DirAccess.dir_exists_absolute(directory):
		return clips
	var paths: Array[String] = []
	# ResourceLoader preserves original resource names in exported packs too.
	for filename in ResourceLoader.list_directory(directory):
		var path := directory.path_join(filename)
		if path.get_extension().to_lower() in ["wav", "ogg", "mp3"]:
			paths.append(path)
	paths.sort()
	for path in paths:
		var resource = load(path)
		if not resource is AudioStream:
			continue
		# A donor clip's loop import setting must never loop a radio call.
		var stream: AudioStream = resource.duplicate()
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		elif stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
			stream.loop = false
		stream.set_meta("spotter_path", path)
		clips.append(stream)
	return clips

func play_event(event: String, interrupt: bool = false) -> bool:
	# Priority calls replace an older call; ordinary calls skip a busy radio.
	if not enabled or in_pit_lane or (voice.playing and not interrupt) or event.is_empty() or event.get_file() != event or event in [".", ".."]:
		return false
	if not banks.has(event):
		banks[event] = _load_event(event)
	var clips: Array = banks[event]
	if clips.is_empty():
		return false
	if interrupt:
		voice.stop()
	var index := rng.randi_range(0, clips.size()-1)
	if clips.size() > 1 and index == int(last_clip.get(event, -1)):
		index = (index+rng.randi_range(1, clips.size()-1))%clips.size()
	last_clip[event] = index
	voice.stream = clips[index]
	current_event = event
	voice.volume_db = volume_db
	voice.play()
	traffic_cooldown = traffic_call_interval_seconds
	clip_started.emit(event, str(voice.stream.get_meta("spotter_path", "")))
	return true

func update_traffic(detected_sides: int, occupied_sides: int, driving_enabled: bool) -> void:
	if not enabled or in_pit_lane or not driving_enabled or main == null or main.session.status != main.session.Status.RUNNING:
		clear_armed = false
		return
	# Occupancy includes the detector's clearance delay. Recheck it every tick
	# so a car arriving while the radio is busy can hold the clear call.
	if occupied_sides != 0:
		clear_armed = true
	if traffic_cooldown > 0.0 or voice.playing:
		return
	if detected_sides == 0:
		if clear_armed and occupied_sides == 0:
			clear_armed = false
			if play_event(CLEAR):
				event_triggered.emit(CLEAR)
		return
	var outside_side := (SPOTTER.LEFT | SPOTTER.RIGHT) ^ inside_side
	var inside_detected: bool = (detected_sides & inside_side) != 0 and not banks[INSIDE].is_empty()
	var outside_detected: bool = (detected_sides & outside_side) != 0 and not banks[OUTSIDE].is_empty()
	# Read current overlap rather than queueing calls that can go stale.
	var event := ""
	if inside_detected and (not outside_detected or last_traffic_event != INSIDE):
		event = INSIDE
	elif outside_detected:
		event = OUTSIDE
	if not event.is_empty() and play_event(event):
		last_traffic_event = event
		event_triggered.emit(event)

func _on_race_flag(event: String) -> void:
	_reset_start_sequence()
	if not enabled or main.session.session_type != main.session.SessionType.RACE or main.session.status != main.session.Status.RUNNING:
		return
	event_triggered.emit(event)
	play_event(event, true)

func _on_pits_opened() -> void:
	if not enabled or not _restart_pending():
		return
	event_triggered.emit(PIT_OPEN)
	play_event(PIT_OPEN, true)

func _on_one_to_green() -> void:
	if coming_to_green_called or not _restart_pending() or main.race_control.phase != main.race_control.Phase.ONE_TO_GREEN:
		return
	_reset_start_sequence()
	_call_coming_to_green()

func _restart_pending() -> bool:
	return main.session.session_type == main.session.SessionType.RACE and main.session.status == main.session.Status.RUNNING and main.race_control.active()

func _handoff_allowed() -> bool:
	if main.session.session_type != main.session.SessionType.RACE:
		return false
	return main.session.status == main.session.Status.FORMATION or (_restart_pending() and main.race_control.phase == main.race_control.Phase.RESTART)

func _call_coming_to_green() -> void:
	if coming_to_green_called or not enabled:
		return
	coming_to_green_called = true
	event_triggered.emit(COMING_TO_GREEN)
	play_event(COMING_TO_GREEN, true)

func _on_pacecar_in() -> void:
	if not enabled or pacecar_in_called or not _handoff_allowed():
		return
	# A shortened formation still announces the warning before the handoff.
	_call_coming_to_green()
	pacecar_in_called = true
	event_triggered.emit(PACECAR_IN)
	if voice.playing and current_event == COMING_TO_GREEN:
		pending_pacecar_in = true
	else:
		play_event(PACECAR_IN, true)

func _on_voice_finished() -> void:
	current_event = ""
	if not pending_pacecar_in:
		return
	pending_pacecar_in = false
	if enabled and _handoff_allowed():
		play_event(PACECAR_IN, true)

func _physics_process(delta: float) -> void:
	traffic_cooldown = maxf(0.0, traffic_cooldown - delta)
	update_seconds += delta
	if update_seconds < 0.1:
		return
	update_seconds = 0.0
	update_formation()

func update_formation() -> void:
	if main == null or coming_to_green_called or not enabled:
		return
	if main.session.session_type != main.session.SessionType.RACE or main.session.status != main.session.Status.FORMATION:
		return
	if main.pace_car == null:
		return
	var lead_seconds := coming_to_green_lead_seconds
	for stream: AudioStream in banks.get(COMING_TO_GREEN, []):
		lead_seconds = maxf(lead_seconds, stream.get_length()+1.0)
	if estimated_seconds_to_pacecar_in() <= lead_seconds:
		_call_coming_to_green()

func estimated_seconds_to_pacecar_in() -> float:
	var pace = main.pace_car
	if pace.phase != pace.Phase.LEADING:
		return INF
	var distance: float = maxf(0.0, pace.pull_away_distance-pace.progress)
	if distance > 0.0 and pace.speed_mps <= 0.1:
		return INF
	# The leader can still accelerate. Use the pace controller's upper leading
	# speed, so a slow field cannot shorten the warning while it picks up speed.
	var expected_speed: float = maxf(pace.speed_mps, main.track_data.pace_speed_kph/3.6+4.0)
	return distance/maxf(0.1, expected_speed)
