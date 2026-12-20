extends Node
## Fixed-rate visual history. Frame numbers are absolute so a scrub across
## the end of the circular buffer works just like any other pair of frames.
const HZ := 30
const CAPACITY := 600 * HZ + 1
const CarTrace = preload("res://game/race/replay_car.gd")

var cars: Array[CarTrace] = []
var session: Node
var last_frame := -1
var first_frame: int:
	get: return maxi(0, last_frame - CAPACITY + 1)
var pending := 0.0

func configure(main: Node) -> void:
	session = main.session
	# Record after the player, AI and pace car have finished their tick.
	process_physics_priority = 200
	for entry in main.lap_timing.entries:
		cars.append(CarTrace.new(entry.car, entry, CAPACITY))
	if main.pace_car != null:
		cars.append(CarTrace.new(main.pace_car, {}, CAPACITY))

func _physics_process(delta: float) -> void:
	if session.is_pre_race():
		return
	pending += delta
	if pending + 1e-9 < 1.0 / HZ:
		return
	pending -= 1.0 / HZ
	last_frame += 1
	var slot := last_frame % CAPACITY
	for car in cars:
		car.capture(slot, 1.0 / HZ)

func begin_playback() -> void:
	for car in cars:
		car.save_visuals()

func present(frame: float) -> void:
	var at := clampf(frame, first_frame, last_frame)
	var left := floori(at)
	var right := mini(left + 1, last_frame)
	for car in cars:
		car.present(left % CAPACITY, right % CAPACITY, at - left)

func end_playback() -> void:
	for car in cars:
		car.restore_visuals()
