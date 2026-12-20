extends Node
## Practice clock and lap-limited rolling-start race state.
signal finished
signal green_flag
signal checkered_flag
enum SessionType { PRACTICE, QUALIFYING, RACE, PRIVATE_TESTING }
enum Status { NOT_STARTED, FORMATION, RUNNING, FINISHED, COOLDOWN }
@export var practice_duration_seconds := 3600.0
@export var race_laps := 10
var session_type: SessionType = SessionType.PRACTICE
var status: Status = Status.NOT_STARTED
var remaining_seconds := 0.0
var race_control: Node
var incident_mode := "everyone"
var scale_incidents_with_race_length := false
var full_distance_laps := 200
var circuit_length_m := 1609.344
var qualifying_control: Node
var checkered_time := INF

func scheduled_incident(seed_value: int) -> Dictionary:
	var miles := race_laps * circuit_length_m / 1609.344
	return preload("res://game/race/incident_rules.gd").schedule(seed_value,race_laps,incident_chance_scale(),miles)

func incident_chance_scale() -> float:
	return preload("res://game/race/incident_rules.gd").distance_scale(race_laps,full_distance_laps,scale_incidents_with_race_length)

func start_practice() -> void:
	session_type = SessionType.PRACTICE
	remaining_seconds = maxf(0.0, practice_duration_seconds)
	status = Status.RUNNING
	advance(0.0)

func start_qualifying() -> void:
	session_type = SessionType.QUALIFYING
	remaining_seconds = 0.0
	status = Status.RUNNING

func start_private_testing() -> void:
	session_type = SessionType.PRIVATE_TESTING
	remaining_seconds = maxf(0.0, practice_duration_seconds)
	status = Status.RUNNING
	advance(0.0)

func display_name() -> String:
	return ["Practice", "Qualifying", "Race", "Private Testing"][session_type]

func prepare_race(laps: int) -> void:
	session_type = SessionType.RACE
	race_laps = maxi(1,laps)
	remaining_seconds = 0.0
	checkered_time = INF
	status = Status.NOT_STARTED

func is_pre_race() -> bool:
	return session_type == SessionType.RACE and status == Status.NOT_STARTED

func start_race(laps: int = 10) -> void:
	prepare_race(laps)
	status = Status.FORMATION

func show_green() -> void:
	if session_type != SessionType.RACE or status != Status.FORMATION:
		return
	status = Status.RUNNING
	green_flag.emit()

func show_checkered(at: float) -> void:
	if session_type != SessionType.RACE or status != Status.RUNNING:
		return
	checkered_time = at
	status = Status.COOLDOWN
	checkered_flag.emit()

func is_cooldown() -> bool:
	return status == Status.COOLDOWN

func finish_race() -> void:
	if session_type == SessionType.RACE and status != Status.FINISHED:
		status = Status.FINISHED
		finished.emit()

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	if status != Status.RUNNING or session_type in [SessionType.RACE, SessionType.QUALIFYING]:
		return
	remaining_seconds = maxf(0.0, remaining_seconds - maxf(0.0, delta))
	if remaining_seconds == 0.0:
		status = Status.FINISHED
		finished.emit()

func clock_text() -> String:
	var total := int(ceil(remaining_seconds))
	return "%02d:%02d" % [total / 60, total % 60]
