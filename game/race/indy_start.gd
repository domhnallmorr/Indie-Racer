extends RefCounted
## Initial Indy rolling start only; caution restarts retain their own controller.
var main
var circuit := Curve3D.new()
var cars: Array = []
var reaction: Array[float] = []
var observed: Array[float] = []
var released: Array[bool] = []
var release_speed: Array[float] = []
var launch_at := 0.0
var zone_start := 0.0
var zone_end := 0.0
var launched := false
var complete := false
var clock := 0.0
var formation_alignment_enabled := true
var formation_targets: Array[float] = []
var formation_elapsed := 1.0
var formation_initialized := false
var player_progress := 0.0
var player_sample_s := -1.0
var player_sample_speed := 0.0

func _formation_path_ratio(car) -> float:
	var driver = car.get_node_or_null("Driver")
	if car == main.player:
		# A human has no AI path index or prescribed lane. Measure the path
		# ratio from actual progress, including their chosen line and pace.
		var at := circuit.get_closest_offset(main.get_node("MileOval").to_local(car.global_position))
		var length := circuit.get_baked_length()
		var advance := fposmod(at-player_progress+length*.5,length)-length*.5
		var mean_speed: float = (player_sample_speed+car.speed_mps)*.5
		var ratio := 1.0
		if player_sample_s >= 0.0 and advance > .05 and mean_speed > 1.0:
			ratio = clampf(mean_speed*(clock-player_sample_s)/advance,.8,1.2)
		player_progress = at
		player_sample_s = clock
		player_sample_speed = car.speed_mps
		return ratio
	if driver == null or not driver.has_method("_formation_ahead"): return 1.0
	# Equal road speed loses longitudinal alignment on the longer outside arc.
	return clampf(driver._formation_ahead(8.0).distance_to(driver._formation_ahead(-8.0))/16.0,.8,1.2)

func _formation_pace(car, slot: int, leader, leader_at: float, base_kph: float, leader_ratio: float) -> float:
	if not formation_alignment_enabled or car == leader: return base_kph
	var driver = car.get_node("Driver")
	if not driver.has_method("_formation_ahead"): return base_kph
	var track = main.get_node("MileOval")
	var own_at := circuit.get_closest_offset(track.to_local(car.global_position))
	var length := circuit.get_baked_length()
	var target_at: float = leader_at-float(slot/2)*main.track_data.grid_row_spacing_m
	var error := fposmod(target_at-own_at+length*.5,length)-length*.5
	# Leave a metre of natural stagger, and correct position gently. The
	# geometric speed ratio does most of the work through the corners.
	var correction := clampf(signf(error)*maxf(0.0,absf(error)-1.0)*.35,-1.5,1.5)
	return maxf(0.0,(base_kph/3.6*_formation_path_ratio(car)/leader_ratio+correction)*3.6)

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
				formation_targets.append(main.track_data.pace_speed_kph)
				reaction.append(rng.randf_range(.15,.30))
				observed.append(-1.0)
				released.append(false)
				release_speed.append(0.0)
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
		var base_kph: float = clampf(leader.speed_mps*3.6,0.0,main.track_data.pace_speed_kph) if leader == main.player else main.track_data.pace_speed_kph
		# Formation changes slowly: cache geometry/position targets at 10 Hz,
		# while easing the actual speed command every physics update.
		formation_elapsed += delta
		var refresh := formation_elapsed >= .1
		var leader_ratio := _formation_path_ratio(leader) if refresh else 1.0
		if refresh: formation_elapsed = 0.0
		for i in range(cars.size()):
			if cars[i] == main.player: continue
			var driver = cars[i].get_node("Driver")
			if refresh: formation_targets[i] = _formation_pace(cars[i],i,leader,at,base_kph,leader_ratio)
			if formation_initialized:
				driver.formation_speed_kph = move_toward(driver.formation_speed_kph,formation_targets[i],delta*3.6*3.0)
			else:
				driver.formation_speed_kph = formation_targets[i]
		formation_initialized = true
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
		# Formation alignment gives different lanes slightly different speeds.
		# Detect acceleration from each car's actual release speed, rather than
		# making a slower lane first climb back above the nominal pace speed.
		if observed[i] < 0.0 and released[ahead] and cars[ahead].speed_mps > release_speed[ahead]+.3:
			observed[i] = clock
		if observed[i] >= 0.0 and clock-observed[i] >= reaction[i]:
			_release(i)
	complete = not released.has(false)

func _release(index: int) -> void:
	released[index] = true
	release_speed[index] = cars[index].speed_mps
	if cars[index] == main.player: return
	var driver = cars[index].get_node("Driver")
	driver.release_to_race()
	# Reaction has already elapsed; do not also apply the generic row delay.
	driver.racecraft.green_launch_row_delay_remaining_s = 0.0

func instruction() -> String:
	if main.formation_leader == main.player:
		return "YOU CONTROL THE PACE — ACCELERATE FROM TURN 4 APEX TO EXIT"
	return "LEADER CONTROLS THE PACE — FOLLOW THE CAR AHEAD"
