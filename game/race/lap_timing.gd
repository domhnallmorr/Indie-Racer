extends Node
signal lap_completed(entry: Dictionary, seconds: float)
signal lap_invalidated(car: Node3D)
## Ordered track gates; first start/finish crossing begins a timed lap.
var entries: Array[Dictionary] = []
var player_entries: Array[Dictionary] = []
var ai_entries: Array[Dictionary] = []
var ai_clock = preload("res://game/ai/update_clock.gd").new()
var ai_sample_time := 0.0
var gates: Array = []
var clock := 0.0
var track: Node3D
var session: Node
## Signed lateral ranges on the timing plane, in metres from the gate centre.
## Separate ranges keep timing coverage on the racing surface and pit pavement.
var _race_pit_windows: Dictionary[String, Vector2] = {}

func configure(track_node: Node3D, session_node: Node, vehicles: Array, gates_file: String = "res://content/tracks/mile_oval/ai/timing_gates.json") -> void:
	track = track_node
	session = session_node
	var data = JSON.parse_string(FileAccess.get_file_as_string(gates_file))
	gates = data.gates
	_race_pit_windows.clear()
	var windows_file := gates_file.get_base_dir().path_join("pit_timing_windows.json")
	if FileAccess.file_exists(windows_file):
		var windows = JSON.parse_string(FileAccess.get_file_as_string(windows_file))
		if windows is Dictionary:
			for gate in gates:
				var limits = windows.get(gate.name)
				if not limits is Array or limits.size() != 2:
					continue
				if typeof(limits[0]) not in [TYPE_FLOAT, TYPE_INT] or typeof(limits[1]) not in [TYPE_FLOAT, TYPE_INT]:
					continue
				var window := Vector2(limits[0], limits[1])
				if window.is_finite() and window.x <= window.y:
					_race_pit_windows[gate.name] = window
	for car in vehicles:
		entries.append({"car": car, "name": "Player" if car.name == "DisplayCar" else str(car.get_meta("driver_name",String(car.name).replace("AI_", "AI "))),
			"previous": track.to_local(car.global_position), "armed": false, "expected": 0,
			"started": 0.0, "laps": 0, "best": 0.0, "last": 0.0, "order": entries.size()})
		if car.player_state != null:
			car.player_state.pit_service_started.connect(_record_pit_stop.bind(entries[-1]))
		if car.human_controlled: player_entries.append(entries[-1])
		else: ai_entries.append(entries[-1])

func _record_pit_stop(entry: Dictionary) -> void:
	if session.session_type == session.SessionType.RACE and session.status == session.Status.RUNNING:
		entry["last_pit_lap"] = entry.laps

func _physics_process(delta: float) -> void:
	if session == null or session.status != session.Status.RUNNING:
		return
	var previous_time := clock
	clock += delta
	for entry in player_entries:
		sample(entry, track.to_local(entry.car.global_position), previous_time, clock)
	if ai_clock.advance(delta) > 0.0:
		for entry in ai_entries:
			sample(entry,track.to_local(entry.car.global_position),ai_sample_time,clock)
		ai_sample_time = clock

func sample(entry: Dictionary, position: Vector3, from_time: float, to_time: float) -> void:
	if session != null and session.qualifying_control != null and not session.qualifying_control.is_active(entry.car):
		entry.previous = position
		return
	if entry.get("retired",false):
		return
	var previous: Vector3 = entry.previous
	entry.previous = position
	var race: bool = session != null and session.session_type == session.SessionType.RACE
	for i in range(gates.size()):
		var gate: Dictionary = gates[i]
		var center := Vector3(gate.point[0],gate.point[1],gate.point[2])
		var normal := Vector3(gate.normal[0],gate.normal[1],gate.normal[2])
		var before := (previous-center).dot(normal)
		var after := (position-center).dot(normal)
		var forward := before < 0 and after >= 0
		var backward := before > 0 and after <= 0
		if not forward and not backward:
			continue
		var fraction := before/(before-after)
		var crossing := previous.lerp(position,fraction)
		var lateral := (crossing-center).dot(normal.cross(Vector3.UP))
		# At Indy the pit exit passes inside the finish gate's lateral bounds.
		# It must not arm a qualifying warm-up lap.
		var in_pit_lane: bool = entry.car.track_data.contains_pit_lane(crossing)
		if session != null and not race and in_pit_lane:
			continue
		# Race pit lanes cross the ordered timing planes at a lateral offset.
		# Bound the extension so the opposite side's plane cannot reset this lap.
		var race_pit_crossing := race and absf(lateral) <= 50.0 and in_pit_lane
		var in_pit_window := false
		# Access lanes can be wider than the AI pit corridor used for zone queries.
		# Indy also has an inside lane through T3/T4 before the pit zone begins.
		var inner_width: float = gate.half_width_m
		if race:
			inner_width = gate.get("race_inner_half_width_m",inner_width)
			var pit_window: Vector2 = _race_pit_windows.get(gate.name,Vector2(INF,-INF))
			in_pit_window = lateral >= pit_window.x and lateral <= pit_window.y
		if ((lateral < -inner_width or lateral > gate.half_width_m) and not (race_pit_crossing or in_pit_window)) or crossing.y < gate.get("min_height_m",-1) or crossing.y > gate.get("max_height_m",6):
			continue
		if backward:
			entry.armed = false
			entry.expected = 0
			lap_invalidated.emit(entry.car)
			continue
		var at := lerpf(from_time,to_time,fraction)
		if i == 0:
			# The first crossing on a set completes its partial outlap. Repeated
			# crossings cannot repeat the credit, and pit-lane crossings give none.
			if entry.car.player_state != null and not in_pit_lane and not in_pit_window:
				var state = entry.car.player_state
				if not entry.armed or entry.get("tyre_set_id",-1) != state.tyre_set_id:
					state.complete_tyre_lap(state.tyre_set_id,true)
			if entry.armed and entry.expected != 0:
				lap_invalidated.emit(entry.car)
			if entry.armed and entry.expected == 0:
				var lap: float = at-entry.started
				if lap > 0:
					entry.laps += 1
					if entry.car.player_state != null:
						entry.car.player_state.complete_tyre_lap(entry.get("tyre_set_id",-1))
					entry.last = lap
					if entry.best == 0 or lap < entry.best:
						entry.best = lap
					lap_completed.emit(entry, lap)
			entry.armed = true
			entry.expected = 1
			entry.started = at
			# Keep one timestamp per scored start/finish crossing. Invalid laps
			# and repeated rearming must not overwrite an existing split.
			if not entry.has("line_crossings"): entry["line_crossings"] = {}
			if not entry.line_crossings.has(entry.laps): entry.line_crossings[entry.laps] = at
			if entry.car.player_state != null:
				entry["tyre_set_id"] = entry.car.player_state.tyre_set_id
		elif entry.armed and i == entry.expected:
			entry.expected = (i+1)%gates.size()

func retire(car: Node3D, reason: String) -> void:
	for entry in entries:
		if entry.car == car:
			entry["retired"] = true
			entry["retirement_reason"] = reason
			entry["retirement_time"] = clock

func invalidate(car: Node3D) -> void:
	lap_invalidated.emit(car)
	for entry in entries:
		if entry.car == car:
			entry.armed = false
			entry.expected = 0
			entry.previous = track.to_local(car.global_position)

func reset_for_race() -> void:
	clock = 0.0
	ai_sample_time = 0.0
	ai_clock.pending = 0.0
	ai_clock.phase = 0.0
	for entry in entries:
		entry.previous = track.to_local(entry.car.global_position)
		entry["retired"] = false
		entry.armed = false
		entry.expected = 0
		entry.started = 0.0
		entry.laps = 0
		entry.best = 0.0
		entry.last = 0.0
		entry["line_crossings"] = {}
		entry.erase("last_pit_lap")

func gap_to_player(entry: Dictionary, player: Dictionary) -> String:
	if entry.car == player.car: return "PLAYER"
	if entry.get("retired",false): return "OUT"
	var gap := _gap_seconds(entry, player)
	return "%+.3f" % gap if is_finite(gap) else "—"

func gap_to_leader(entry: Dictionary, leader: Dictionary) -> String:
	if entry.get("retired", false): return "OUT"
	var gap := _gap_seconds(entry, leader)
	# An overtake can change the running leader before the next measured split.
	if not is_finite(gap) or gap < 0.0: return "—"
	return "LEADER" if entry.car == leader.car else "+%.3f" % gap

func _gap_seconds(entry: Dictionary, reference: Dictionary) -> float:
	if session != null and session.session_type == session.SessionType.RACE:
		var crossings: Dictionary = entry.get("line_crossings",{})
		var reference_crossings: Dictionary = reference.get("line_crossings",{})
		# Compare the latest lap both cars have crossed, including lapped cars.
		# These measured splits change only at start/finish, never with position.
		var lap := mini(int(entry.laps),int(reference.laps))
		if not crossings.has(lap) or not reference_crossings.has(lap): return NAN
		return float(crossings[lap])-float(reference_crossings[lap])
	# Practice compares personal bests; qualifying compares two-lap totals.
	var key := "qualifying_total" if session != null and session.session_type == session.SessionType.QUALIFYING else "best"
	if entry.get(key,0.0) <= 0.0 or reference.get(key,0.0) <= 0.0: return NAN
	return float(entry[key])-float(reference[key])

func standings() -> Array[Dictionary]:
	var sorted := entries.duplicate()
	if session != null and session.session_type == session.SessionType.QUALIFYING:
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var first: float = a.get("qualifying_total", 0.0)
			var second: float = b.get("qualifying_total", 0.0)
			if first == second: return a.order < b.order
			if first == 0.0: return false
			if second == 0.0: return true
			return first < second)
		return sorted
	if session != null and session.session_type == session.SessionType.RACE:
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a.laps != b.laps:
				return a.laps > b.laps
			if a.get("retired",false) != b.get("retired",false):
				return not a.get("retired",false)
			# A bunched caution train often shares one timing sector. Resolve its
			# real order within that sector rather than reverting to grid order.
			var a_progress := _track_progress(a)
			var b_progress := _track_progress(b)
			if not is_equal_approx(a_progress,b_progress):
				return a_progress > b_progress
			return a.order < b.order)
		return sorted
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.best == b.best:
			return a.order < b.order
		if a.best == 0:
			return false
		if b.best == 0:
			return true
		return a.best < b.best)
	return sorted

## Physical order around the circuit, independent of practice qualifying times.
## Checkpoint progress provides the main ordering; distance to the next checkpoint
## resolves cars which are in the same quarter of the lap.
func track_order() -> Array[Dictionary]:
	var sorted := entries.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_progress := _track_progress(a)
		var b_progress := _track_progress(b)
		if not is_equal_approx(a_progress,b_progress):
			return a_progress > b_progress
		return a.order < b.order)
	return sorted

func _track_progress(entry: Dictionary) -> float:
	var stage := int(entry.expected)
	if stage == 0 and entry.armed:
		stage = gates.size()
	var progress := float(entry.laps*gates.size()+stage)
	if gates.is_empty():
		return progress
	var next_index := stage%gates.size()
	var previous_index := posmod(next_index-1,gates.size())
	var previous_gate: Array = gates[previous_index].point
	var next_gate: Array = gates[next_index].point
	var previous := Vector3(previous_gate[0],previous_gate[1],previous_gate[2])
	var next := Vector3(next_gate[0],next_gate[1],next_gate[2])
	var position: Vector3 = entry.previous
	var travelled := Vector2(position.x-previous.x,position.z-previous.z).length()
	var remaining := Vector2(position.x-next.x,position.z-next.z).length()
	if travelled+remaining > .001:
		progress += clampf(travelled/(travelled+remaining),0.0,.999)
	return progress

static func format_lap(seconds: float) -> String:
	if seconds <= 0:
		return "--:--.---"
	var milliseconds := int(round(seconds*1000))
	return "%d:%02d.%03d" % [milliseconds/60000,(milliseconds/1000)%60,milliseconds%1000]
