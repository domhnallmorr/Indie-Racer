extends RefCounted
## Passage times for physical neighbours and the cockpit race leaders.
const EACH_SIDE := 3
const MAX_SAMPLES := 600

# Each point stores simulation time and metres along an unwrapped circuit.
# Use the leading car's passage at the trailing car's current position.
class Trace:
	var samples: Array[Vector2] = []
	var offset := 0.0

	func record(now: float, at: float, length: float) -> void:
		var step := wrapf(at - offset, -length * 0.5, length * 0.5)
		offset = at
		if not samples.is_empty():
			var dt := now - samples[-1].x
			if absf(dt) < 0.0001 and absf(step) < 0.01:
				return
			# Discard resets, teleports and breaks in HUD sampling.
			if dt <= 0.0 or dt > 1.0 or absf(step) > 150.0 * dt + 4.0:
				samples.clear()
		var metres := 0.0 if samples.is_empty() else samples[-1].y + step
		samples.append(Vector2(now, metres))
		if samples.size() > MAX_SAMPLES:
			samples.pop_front()

	func elapsed(distance: float) -> float:
		var latest := samples[-1]
		var target := latest.y - distance
		for i in range(samples.size() - 2, -1, -1):
			var a := samples[i]
			var b := samples[i + 1]
			if a.y <= target and target <= b.y and b.y > a.y:
				return latest.x - lerpf(a.x, b.x, inverse_lerp(a.y, b.y, target))
		return NAN

var traces: Dictionary[Node3D, Trace] = {}
var finish := NAN

func update(scene: Node, order: Array, player: Dictionary, leaders_only := false) -> Array[Dictionary]:
	var control = scene.race_control
	var timing = scene.lap_timing
	var length: float = control.length
	if not is_finite(finish):
		# The reference path need not start at the timing line.
		var point: Array = timing.gates[0].point
		finish = control.circuit.get_closest_offset(Vector3(point[0], point[1], point[2]))
	var player_at := fposmod(control.position_of(player.car) - finish, length)
	var racing: bool = scene.session.session_type == scene.session.SessionType.RACE and scene.session.status == scene.session.Status.RUNNING
	var ahead: Array[Dictionary] = []
	var behind: Array[Dictionary] = []
	var centre: Dictionary
	var rows: Array[Dictionary] = []
	_record(player.car, timing.clock, player_at, length)
	for i in (mini(3, order.size()) if leaders_only else order.size()):
		var entry: Dictionary = order[i]
		var car = entry.car
		var own: bool = car == player.car
		if not own and (entry.get("retired", false) or not car.is_visible_in_tree() or car.player_state == null or car.player_state.is_in_pit_lane
				or (scene.qualifying_control != null and not scene.qualifying_control.is_active(car))):
			traces.erase(car)
			if leaders_only:
				var status := "PIT" if car.player_state != null and car.player_state.is_in_pit_lane else "—"
				rows.append({"entry": entry, "gap": "OUT" if entry.get("retired", false) else status})
			continue
		var at := player_at if own else fposmod(control.position_of(car) - finish, length)
		if not own:
			_record(car, timing.clock, at, length)
		var raw := at - player_at
		var distance := wrapf(raw, -length * 0.5, length * 0.5)
		var laps := 0
		if racing:
			# Remove the line crossing between close cars on opposite sides of the stripe.
			laps = _lap(entry) - _lap(player) + roundi((raw - distance) / length)
		var row := {"entry": entry, "position": i + 1, "distance": distance, "laps": laps, "gap": "0.00"}
		if leaders_only:
			# Count only completed passes, even when the leader is close behind.
			row.player_laps = -int(laps + distance / length)
			rows.append(row)
		elif own:
			centre = row
		elif distance > 0.0 or (is_zero_approx(distance) and centre.is_empty()):
			ahead.append(row)
		else:
			behind.append(row)

	if not leaders_only:
		ahead.sort_custom(_nearest)
		behind.sort_custom(_nearest)
		rows = ahead.slice(0, EACH_SIDE)
		rows.reverse()
		rows.append(centre)
		rows.append_array(behind.slice(0, EACH_SIDE))
	for row in rows:
		if not row.has("distance"):
			continue
		var distance: float = row.distance
		if absf(distance) < 0.01:
			continue
		var leader = row.entry.car if distance > 0.0 else player.car
		var seconds := traces[leader].elapsed(absf(distance))
		var estimated := not is_finite(seconds)
		if estimated:
			if leader.speed_mps < 1.0:
				row.gap = "—"
				continue
			seconds = absf(distance) / leader.speed_mps
		if seconds >= 0.005:
			row.gap = ("~" if estimated else "") + ("%+.2f" % (-seconds if distance > 0.0 else seconds))
	return rows

func _record(car: Node3D, now: float, at: float, length: float) -> void:
	if not traces.has(car):
		traces[car] = Trace.new()
	traces[car].record(now, at, length)

static func _lap(entry: Dictionary) -> int:
	# Before the first crossing the car is still on its run to the line.
	return int(entry.laps) + int(entry.armed) - int(entry.get("recross_start", false))

static func _nearest(a: Dictionary, b: Dictionary) -> bool:
	return absf(a.distance) < absf(b.distance)
