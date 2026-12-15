extends Node
## Chooses live subjects. The inspection camera owns the actual trackside and onboard shots.
enum Priority { FEATURE, BATTLE, PITS, PASS, CONTACT, FLAG, INCIDENT }
const SAMPLE_INTERVAL := 0.20
const BATTLE_DISTANCE_M := 27.0
const FEATURE_SECONDS := 14.0
const BATTLE_SECONDS := 12.0
const QUALIFYING_SECONDS := 16.0
const ROUTINE_ONBOARD_INTERVAL := 3
const QUALIFYING_ONBOARD_INTERVAL := 4
const MIN_SHOT_SECONDS := 3.0
const EVENT_MAX_AGE := 6.0

var main: Node
var camera: Camera3D
var enabled := false
var shot: Dictionary = {}
var shot_age := 0.0
var shot_id := 0
var _elapsed := 0.0
var _sample_in := 0.0
var _pending: Dictionary = {}
var _previous_battles: Dictionary = {}
var _last_featured: Dictionary = {}
var _last_status := -1
var _onboard_opportunities := 0
var _next_spotlight_mount := 0

func configure(scene: Node, inspection_camera: Camera3D) -> void:
	main = scene
	camera = inspection_camera
	main.race_control.incident_reported.connect(_on_incident)
	main.race_control.pit_entered.connect(_on_pit_entry)
	main.race_control.green_flag.connect(_on_restart)
	set_process(false)

func set_enabled(value: bool) -> void:
	if enabled == value or (value and main.session.is_pre_race()):
		return
	var qualifying: Node = main.qualifying_control
	if value and qualifying != null and qualifying.is_active(main.player):
		return
	enabled = value
	_pending.clear()
	_previous_battles.clear()
	shot = {}
	_last_status = main.session.status if main.session.status == main.session.Status.RUNNING else -1
	_sample_in = 0.0
	set_process(enabled)
	if enabled:
		_sample()

func _process(delta: float) -> void:
	# Keep the time a graphic is on screen readable during qualifying fast-forward.
	var screen_seconds := delta / Engine.time_scale
	_elapsed += screen_seconds
	shot_age += screen_seconds
	_sample_in -= screen_seconds
	if _sample_in <= 0.0:
		_sample_in = SAMPLE_INTERVAL
		_sample()

func _sample() -> void:
	if main.qualifying_control != null:
		_sample_qualifying()
		return
	var standings: Array[Dictionary] = main.lap_timing.standings()
	if standings.is_empty():
		return
	var session: Node = main.session
	var racing: bool = main.session_mode == "race"
	if racing and session.status == session.Status.FORMATION:
		standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	var leader: Node3D = standings[0].car
	if session.status != _last_status:
		_last_status = session.status
		if racing:
			_pending.clear()
			match session.status:
				session.Status.FORMATION:
					_cut(leader, "Starting grid")
					return
				session.Status.RUNNING:
					_cut(leader, "Green flag", Priority.FLAG, 7.0)
					return
				session.Status.COOLDOWN:
					_cut(leader, "Checkered flag", Priority.FLAG, 12.0)
					return
	if session.is_cooldown():
		return

	var battle: Dictionary = {}
	if racing and session.status == session.Status.RUNNING and not main.race_control.active():
		battle = _observe_battles(standings)
	else:
		_previous_battles.clear()
	if not _pending.is_empty():
		var min_hold := 1.0 if _pending.priority >= Priority.FLAG else MIN_SHOT_SECONDS
		if _elapsed > _pending.expires:
			_pending.clear()
		elif shot.is_empty() or (_pending.priority > shot.priority and shot_age >= min_hold) or shot_age >= shot.duration:
			var event := _pending
			_pending = {}
			_cut(event.car, event.title, event.priority, event.duration, -1, event.detail)
			return
	if not shot.is_empty() and shot_age < shot.duration:
		return
	if not battle.is_empty():
		_cut(battle.car, "Battle for P%d" % battle.position, Priority.BATTLE, BATTLE_SECONDS,
			0 if _take_onboard(ROUTINE_ONBOARD_INTERVAL) else -1, "Chasing %s" % battle.ahead.name)
	else:
		_feature_driver(standings, racing)

func _sample_qualifying() -> void:
	var entry: Dictionary = main.qualifying_control.active_entry
	if entry.is_empty():
		return
	if shot.get("car") != entry.car:
		_cut(entry.car, "Qualifying run", Priority.FEATURE, QUALIFYING_SECONDS)
	elif shot_age >= shot.duration:
		var mount := 0 if absf(entry.car.speed_mps) >= 20.0 and _take_onboard(QUALIFYING_ONBOARD_INTERVAL) else -1
		_cut(entry.car, "Qualifying run", Priority.FEATURE, QUALIFYING_SECONDS, mount)

func _observe_battles(standings: Array[Dictionary]) -> Dictionary:
	var pairs := {}
	var best := {}
	var best_score := -INF
	for i in range(1, standings.size()):
		var ahead := standings[i - 1]
		var behind := standings[i]
		if not _on_track(ahead) or not _on_track(behind):
			continue
		var gap: Vector3 = ahead.car.global_position - behind.car.global_position
		var distance := gap.length()
		var timing: Node = main.lap_timing
		if distance > BATTLE_DISTANCE_M or absf(timing._track_progress(ahead) - timing._track_progress(behind)) > .45:
			continue
		# A scoring reorder only counts if the two racing cars actually trade places.
		var separation: float = gap.dot(-behind.car.global_basis.z)
		var reversed: bool = _previous_battles.get(ahead.car) == behind.car
		if separation >= 1.5:
			pairs[behind.car] = ahead.car
			if reversed:
				_offer(ahead.car, "Pass for P%d" % i, Priority.PASS, 8.0, "Passed %s" % behind.name)
		elif reversed:
			pairs[ahead.car] = behind.car
		var score := 30.0 - distance - minf(i, 15) - _recent_penalty(behind.car)
		if score > best_score:
			best = {"car": behind.car, "ahead": ahead, "position": i}
			best_score = score
	_previous_battles = pairs
	return best

func _on_track(entry: Dictionary) -> bool:
	var car: Node3D = entry.car
	var state = car.player_state
	return entry.armed and not entry.get("retired", false) and not car.get_meta("withdrawing", false) \
		and not main.race_control.committed.has(car) \
		and state.incident_name.is_empty() and not state.is_in_pit_lane and not state.is_in_pit_speed_zone \
		and state.pit_stall_state == state.StallState.NONE and absf(car.speed_mps) > 20.0

func _feature_driver(standings: Array[Dictionary], racing: bool) -> void:
	var best_score := -INF
	var subject: Node3D = standings[0].car
	var formation: bool = racing and main.session.status == main.session.Status.FORMATION
	var caution: bool = racing and main.race_control.active()
	for i in range(standings.size()):
		var entry := standings[i]
		if entry.get("retired", false):
			continue
		var car: Node3D = entry.car
		var score := (45.0 if absf(car.speed_mps) > 18.0 else 0.0) - _recent_penalty(car)
		score -= minf(i, 20) * (1.0 if formation or caution else .35)
		if not racing and car.has_node("Driver"):
			var driver = car.get_node("Driver")
			if driver.mode == driver.Mode.WAITING:
				score -= clampf(driver.release_delay - driver.elapsed, 0.0, 30.0)
		if score > best_score:
			subject = car
			best_score = score
	var mount := -1
	if not formation and not caution and absf(subject.speed_mps) > 20.0 and _take_onboard(ROUTINE_ONBOARD_INTERVAL):
		mount = _next_spotlight_mount
		_next_spotlight_mount = (_next_spotlight_mount + 1) % camera.ONBOARD_MOUNTS.size()
	var title := "Formation lap" if formation else "Under caution" if caution else "Driver spotlight"
	_cut(subject, title, Priority.FEATURE, FEATURE_SECONDS, mount)

func _recent_penalty(car: Node3D) -> float:
	return maxf(0.0, 24.0 - (_elapsed - _last_featured.get(car, -INF)))

func _take_onboard(interval: int) -> bool:
	_onboard_opportunities += 1
	return _onboard_opportunities % interval == 0

func _on_incident(kind: String, detail: String, car: Node3D, _other: Node3D) -> void:
	match kind:
		"Retirement", "On-track incident":
			_offer(car, kind, Priority.INCIDENT, 10.0, detail)
		"Car contact", "Wall impact":
			_offer(car, kind, Priority.CONTACT, 8.0, detail)
		"Pit stop error":
			_offer(car, kind, Priority.PITS, 8.0, detail)
		"Full-course yellow":
			_offer(main.race_control._scored_leader(), kind, Priority.CONTACT, 8.0, detail)

func _on_pit_entry(car: Node3D) -> void:
	_offer(car, "Pit lane", Priority.PITS, 10.0)

func _on_restart() -> void:
	_offer(main.race_control._scored_leader(), "Green flag", Priority.FLAG, 7.0)

func _offer(car: Node3D, title: String, priority: Priority, duration: float, detail := "") -> void:
	if not enabled or car == null or (_pending.get("priority", -1) >= priority and _elapsed <= _pending.expires):
		return
	_pending = {"car": car, "title": title, "priority": priority, "duration": duration,
		"detail": detail, "expires": _elapsed + EVENT_MAX_AGE}

func _cut(car: Node3D, title: String, priority := Priority.FEATURE, duration := FEATURE_SECONDS, mount := -1, detail := "") -> void:
	var same_view: bool = camera.tv_mode if mount < 0 else camera.onboard_mode and camera.onboard_index == mount
	if not camera.current or camera.followed_subject() != car or not same_view:
		camera.show_subject(car, mount)
	shot = {"car": car, "title": title, "priority": priority, "duration": duration, "detail": detail}
	shot_age = 0.0
	shot_id += 1
	_last_featured[car] = _elapsed
