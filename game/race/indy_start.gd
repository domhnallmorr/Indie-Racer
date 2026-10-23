extends RefCounted
## Initial Indy rolling start only; caution restarts retain their own controller.
var main
var circuit := Curve3D.new()
var cars: Array = []
var reaction: Array[float] = []
var observed: Array[float] = []
var released: Array[bool] = []
var launch_at := 0.0
var zone_start := 0.0
var zone_end := 0.0
var launched := false
var complete := false
var clock := 0.0

func configure(owner_node) -> void:
	main = owner_node
	var points: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/race_line.json")).points
	for p in points:
		circuit.add_point(Vector3(p[0],p[1],p[2]))
	var regions: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/corner_regions.json")).regions
	var turn: Dictionary = regions[3]
	var apex: Array = points[(int(turn.entry_index)+int(turn.exit_index))/2]
	var end: Array = turn.exit_point
	zone_start = circuit.get_closest_offset(Vector3(apex[0],apex[1],apex[2]))
	zone_end = circuit.get_closest_offset(Vector3(end[0],end[1],end[2]))+30.0
	var rng := RandomNumberGenerator.new()
	rng.seed = main.active_seed ^ 71933
	launch_at = rng.randf_range(zone_start,zone_end)
	for id in main.grid_ids:
		for car in [main.player]+main.ai_cars:
			if main._car_id(car) == id:
				cars.append(car)
				reaction.append(rng.randf_range(.15,.30))
				observed.append(-1.0)
				released.append(false)
	# Use the authored Turn 3 entry, projected onto the actual pace-car route.
	var entry: Array = regions[2].entry_point
	main.pace_car.pull_away_distance = main.pace_car.route.get_closest_offset(Vector3(entry[0],entry[1],entry[2]))

func step(delta: float) -> void:
	if complete or cars.is_empty(): return
	if main.race_control != null and main.race_control.active():
		complete = true
		return
	clock += delta
	var pace: float = main.track_data.pace_speed_kph/3.6
	var leader = cars[0]
	var at := circuit.get_closest_offset(main.get_node("MileOval").to_local(leader.global_position))
	if not launched:
		# A human pole sitter sets the pace after the pace car leaves.
		for car in main.ai_cars:
			car.get_node("Driver").formation_speed_kph = clampf(leader.speed_mps*3.6,0.0,main.track_data.pace_speed_kph) if leader == main.player else main.track_data.pace_speed_kph
		if not main.pace_car.clear_of_track or at < zone_start: return
		if leader == main.player:
			# At the end of the zone green is shown even if the player hesitates;
			# following cars still wait for actual acceleration ahead.
			if leader.speed_mps < pace+.8 and at < zone_end: return
		elif at < launch_at:
			return
		launched = true
		_release(0)
	if main.session.status == main.session.Status.FORMATION and (leader.speed_mps > pace+.8 or at >= zone_end):
		main.session.show_green()
	for i in range(1,cars.size()):
		if released[i]: continue
		var ahead: int = 0 if i == 1 else i-2
		# Observe the car ahead, not a global row timer. Each lane reacts locally.
		if observed[i] < 0.0 and released[ahead] and cars[ahead].speed_mps > pace+.3:
			observed[i] = clock
		if observed[i] >= 0.0 and clock-observed[i] >= reaction[i]:
			_release(i)
	complete = not released.has(false)

func _release(index: int) -> void:
	released[index] = true
	if cars[index] == main.player: return
	var driver = cars[index].get_node("Driver")
	driver.release_to_race()
	# Reaction has already elapsed; do not also apply the generic row delay.
	driver.racecraft.green_launch_row_delay_remaining_s = 0.0

func instruction() -> String:
	if main.formation_leader == main.player:
		return "YOU CONTROL THE PACE — ACCELERATE FROM TURN 4 APEX TO EXIT"
	return "LEADER CONTROLS THE PACE — FOLLOW THE CAR AHEAD"
