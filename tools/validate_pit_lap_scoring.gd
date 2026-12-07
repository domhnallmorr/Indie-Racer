extends SceneTree
## Replay the authored pit routes through normal player and AI timing updates.

const Timing = preload("res://game/race/lap_timing.gd")
const Session = preload("res://game/race/session.gd")
const TrackData = preload("res://game/race/track_session_data.gd")
const TICK := 1.0 / 120.0
const PAVEMENT_CROSSINGS := {
	"atlanta": {"StartFinish": -55.0},
	"chicagoland": {"StartFinish": -123.0},
	"gateway": {"StartFinish": -27.0, "Turns12": -27.0, "Turns34": -27.0},
	"kansas": {"StartFinish": -120.0},
	"kentucky": {"StartFinish": -135.0, "Turns12": -25.0, "Turns34": -29.0},
	"michigan": {"Turns12": -29.0, "Backstraight": -24.0},
	"nashville": {"StartFinish": -104.0, "Turns12": -32.0, "Turns34": -21.0},
	"phoenix": {"StartFinish": -23.25},
	"richmond": {"StartFinish": -65.0, "Turns12": -25.0, "Turns34": -25.0},
	"surfers_paradise": {"StartFinish": -27.0},
	"texas": {"StartFinish": -54.0, "Turns12": -30.0, "Backstraight": -30.0},
}

class Car extends Node3D:
	var track_data: TrackData
	var player_state = null
	var human_controlled := true

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func vec(point: Array) -> Vector3:
	return Vector3(point[0], point[1], point[2])

func nearest_index(points: PackedVector3Array, target: Vector3) -> int:
	var best := 0
	for i in range(1, points.size()):
		if points[i].distance_squared_to(target) < points[best].distance_squared_to(target):
			best = i
	return best

func replay_pit_route(timing: Timing, entry: Dictionary, circuit: PackedVector3Array,
		pits: PackedVector3Array, stall: Vector3) -> Vector2:
	var pit_in := nearest_index(circuit, pits[0])
	var pit_out := nearest_index(circuit, pits[-1])
	# Resume ahead of the exit point so the splice cannot cross a timing gate backwards.
	var exit_forward := (pits[-1] - pits[-2]).normalized()
	while (circuit[pit_out] - pits[-1]).dot(exit_forward) < 0:
		pit_out = (pit_out + 1) % circuit.size()
	var route := PackedVector3Array()
	for i in range(-circuit.size(), 0):
		route.append(circuit[posmod(pit_in + i, circuit.size())])
	var first_pit_sample := route.size()
	var stop_at := first_pit_sample + nearest_index(pits, stall)
	route.append_array(pits)
	var last_pit_sample := route.size() - 1
	for i in range(circuit.size() + floori(circuit.size() * .25)):
		route.append(circuit[(pit_out + i) % circuit.size()])

	var car: Node3D = entry.car
	car.position = route[0] + Vector3.UP * .15
	timing.reset_for_race()
	var pit_times := Vector2.ZERO
	for i in range(1, route.size()):
		if i == first_pit_sample:
			pit_times.x = timing.clock
		car.position = route[i - 1].lerp(route[i], .5) + Vector3.UP * .15
		timing._physics_process(TICK)
		car.position = route[i] + Vector3.UP * .15
		timing._physics_process(TICK)
		if i == stop_at:
			for tick in range(120):
				timing._physics_process(TICK)
		if i == last_pit_sample:
			pit_times.y = timing.clock
	return pit_times

func cross(timing: Timing, entry: Dictionary, index: int, lateral: float, at: float) -> void:
	var gate: Dictionary = timing.gates[index]
	var normal := vec(gate.normal)
	var point := vec(gate.point) + normal.cross(Vector3.UP) * lateral
	entry.previous = point - normal
	timing.sample(entry, point + normal, at - .1, at + .1)

func check_pavement(timing: Timing, entry: Dictionary, track_id: String) -> void:
	var crossings: Dictionary = PAVEMENT_CROSSINGS[track_id]
	timing.reset_for_race()
	cross(timing, entry, 0, 0.0, 1.0)
	for i in range(1, timing.gates.size()):
		cross(timing, entry, i, crossings.get(timing.gates[i].name, 0.0), 5.0 * i)
	cross(timing, entry, 0, crossings.get("StartFinish", 0.0), 25.0)
	check(entry.laps == 1 and entry.line_crossings.has(1), track_id + " credits a lap using the off-centre pavement")
	cross(timing, entry, 0, crossings.get("StartFinish", 0.0), 30.0)
	check(entry.laps == 1, track_id + " still requires ordered checkpoints")

func run() -> void:
	var session := Session.new()
	session.start_race(200)
	session.show_green()
	var track := Node3D.new()
	root.add_child(track)
	var player := Car.new()
	player.name = "DisplayCar"
	track.add_child(player)
	var ai := Car.new()
	ai.name = "AI_Test"
	ai.human_controlled = false
	track.add_child(ai)
	for track_id in PAVEMENT_CROSSINGS:
		var path := "res://content/tracks/%s/" % track_id
		var data := TrackData.new()
		if data.load_config(path + "session.json") != OK:
			check(false, track_id + " session data loads")
			continue
		player.track_data = data
		ai.track_data = data
		var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data.reference_paths_file))
		var circuit := PackedVector3Array()
		for point in reference.reference_path:
			circuit.append(vec(point))
		var timing := Timing.new()
		timing.configure(track, session, [player, ai], path + "ai/timing_gates.json")
		for i in range(timing.entries.size()):
			var entry: Dictionary = timing.entries[i]
			var pits := data.pit_path if i == 0 else data.ai_pit_path
			var pit_times := replay_pit_route(timing, entry, circuit, pits, data.pit_box_transform(i).origin)
			var splits: Dictionary = entry.line_crossings
			var pit_split: float = splits.get(1, -1.0)
			check(entry.laps == 2 and pit_split > pit_times.x and pit_split < pit_times.y
				and splits.get(2, -1.0) > pit_times.y,
				"%s %s scores start/finish in pit lane and again after rejoining" % [track_id, entry.name])
			check_pavement(timing, entry, track_id)
		if track_id == "chicagoland":
			var entry := timing.entries[0]
			timing.reset_for_race()
			cross(timing, entry, 0, -80.0, 1.0)
			check(not entry.armed, "Infield between the main gate and distant pit lane stays outside timing")
			session.start_qualifying()
			cross(timing, entry, 0, -123.0, 2.0)
			check(not entry.armed, "Qualifying remains unarmed at the pit-side finish crossing")
			session.start_race(200)
			session.show_green()
		timing.free()
	track.free()
	session.free()
	print("PIT LAP SCORING: %d tracks, player and AI routes and off-centre crossings, %d failures" %
		[PAVEMENT_CROSSINGS.size(), failures.size()])
	quit(0 if failures.is_empty() else 1)
