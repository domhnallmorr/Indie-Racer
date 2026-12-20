extends RefCounted
## Shared leader-controlled rolling launch for grid starts and single-file restarts.
signal green_requested
const RESTART_ACCELERATION_WAIT_S := 1.0
var restart := false
var green_shown := false
var leader_has_control := false
var main
var circuit := Curve3D.new()
var cars: Array = []
var reaction: Array[float] = []
var observed: Array[float] = []
var released: Array[bool] = []
var release_speed: Array[float] = []
var release_time: Array[float] = []
var rng := RandomNumberGenerator.new()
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
	var target_at: float = leader_at-main.track_data.grid_row(slot)*main.track_data.grid_row_spacing_m
	var error := fposmod(target_at-own_at+length*.5,length)-length*.5
	# Leave a metre of natural stagger, and correct position gently. The
	# geometric speed ratio does most of the work through the corners.
	var correction := clampf(signf(error)*maxf(0.0,absf(error)-1.0)*.35,-1.5,1.5)
	return maxf(0.0,(base_kph/3.6*_formation_path_ratio(car)/leader_ratio+correction)*3.6)

func configure(owner_node, order: Array = [], single_file: bool = false, seed_offset: int = 0) -> void:
	main = owner_node
	restart = single_file
	var points: Array = JSON.parse_string(FileAccess.get_file_as_string(main.track_data.reference_paths_file.get_base_dir()+"/race_line.json")).points
	for p in points:
		circuit.add_point(Vector3(p[0],p[1],p[2]))
	var zone: Dictionary = main.track_data.launch_zone
	var start: Array = zone.start_point
	var end: Array = zone.end_point
	zone_start = circuit.get_closest_offset(Vector3(start[0],start[1],start[2]))
	var end_at := circuit.get_closest_offset(Vector3(end[0],end[1],end[2]))+float(zone.end_offset_m)
	zone_end = zone_start+fposmod(end_at-zone_start,circuit.get_baked_length())
	rng.seed = main.active_seed ^ 71933 ^ seed_offset
	launch_at = rng.randf_range(zone_start,zone_end)
	if not restart:
		order = []
		for id in main.grid_ids:
			for car in [main.player]+main.ai_cars:
				if main._car_id(car) == id: order.append(car)
	var reaction_scale: float = 1.0 if restart else zone.get("grid_reaction_scale",1.0)
	for car in order:
		_insert_car(cars.size(),car,reaction_scale)
	if not restart:
		var entry: Array = zone.pace_pull_away_point
		main.pace_car.pull_away_distance = main.pace_car.route.get_closest_offset(Vector3(entry[0],entry[1],entry[2]))

func _insert_car(slot: int, car, reaction_scale: float = 1.0) -> void:
	cars.insert(slot,car)
	formation_targets.insert(slot,main.track_data.pace_speed_kph)
	reaction.insert(slot,rng.randf_range(.075,.15)*reaction_scale)
	observed.insert(slot,-1.0)
	released.insert(slot,false)
	release_speed.insert(slot,0.0)
	release_time.insert(slot,0.0)
	if slot+1 < cars.size(): observed[slot+1] = -1.0
	if slot == 0: leader_has_control = false
	complete = false

func sync_restart_order(order: Array) -> void:
	if cars == order: return
	# Pit returns insert into the queue without changing the order of its existing cars.
	for slot in range(cars.size()-1,-1,-1):
		if not order.has(cars[slot]): remove_car(cars[slot])
	for slot in range(order.size()):
		if slot == cars.size() or cars[slot] != order[slot]:
			_insert_car(slot,order[slot])

func has_released(car) -> bool:
	var slot := cars.find(car)
	return slot >= 0 and released[slot]

func remove_car(car) -> void:
	# A pit commitment or retirement must not leave the reaction chain waiting
	# for acceleration from a car that has left the queue.
	var slot := cars.find(car)
	if slot < 0: return
	cars.remove_at(slot)
	for values in [reaction,observed,released,release_speed,release_time,formation_targets]:
		values.remove_at(slot)
	if slot < cars.size(): observed[slot] = -1.0
	if slot == 0: leader_has_control = false
	# If the only released car leaves before green, the next leader must launch in the zone.
	if not green_shown and not released.has(true): launched = false
	complete = green_shown and not released.has(false)

func step(delta: float, ready: bool = true) -> void:
	if complete or cars.is_empty(): return
	if not restart and main.race_control != null and main.race_control.active():
		complete = true
		return
	clock += delta
	var pace: float = main.track_data.pace_speed_kph/3.6
	var leader = cars[0]
	var at := circuit.get_closest_offset(main.get_node("MileOval").to_local(leader.global_position))
	# Unwrap relative to the launch zone so a zone crossing the lap origin works.
	at = zone_start+fposmod(at-zone_start,circuit.get_baked_length())
	if not launched and not restart:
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
	if not launched:
		# Allow one physics step of overshoot at the end, never the rest of the lap.
		leader_has_control = ready and main.pace_car.clear_of_track and at <= zone_end+maxf(5.0,leader.speed_mps*delta*2.0)
		if not leader_has_control: return
		if leader == main.player:
			# At the end of the zone green is shown even if the player hesitates;
			# following cars still wait for actual acceleration ahead.
			if leader.speed_mps < pace+.8 and at < zone_end: return
		elif at < launch_at:
			return
		launched = true
	if not released[0]:
		_release(0)
	if not green_shown and (leader.speed_mps > pace+.8 or at >= zone_end):
		green_shown = true
		if restart: green_requested.emit()
		elif main.session.status == main.session.Status.FORMATION: main.session.show_green()
	for i in range(1,cars.size()):
		if released[i]: continue
		var columns: int = 1 if restart else main.track_data.grid_columns
		var ahead := maxi(0,i-columns)
		# Observe the car ahead, not a global row timer. Each lane reacts locally.
		# Formation alignment gives different lanes slightly different speeds.
		# Detect acceleration from each car's actual release speed, rather than
		# making a slower lane first climb back above the nominal pace speed.
		if observed[i] < 0.0 and released[ahead]:
			var accelerating: bool = cars[ahead].speed_mps > release_speed[ahead]+.3
			# A car may be released into traffic and have no room to accelerate.
			# Under green its follower can resume normal racing with the traffic guard.
			var wait_elapsed := restart and green_shown and clock-release_time[ahead] >= RESTART_ACCELERATION_WAIT_S
			if accelerating or wait_elapsed:
				observed[i] = clock
		if observed[i] >= 0.0 and clock-observed[i] >= reaction[i]:
			_release(i)
	complete = green_shown and not released.has(false)

func _release(index: int) -> void:
	released[index] = true
	release_speed[index] = cars[index].speed_mps
	release_time[index] = clock
	if cars[index] == main.player: return
	var driver = cars[index].get_node("Driver")
	driver.release_to_race()
	# Reaction has already elapsed; do not also apply the generic row delay.
	driver.racecraft.green_launch_row_delay_remaining_s = 0.0

func instruction() -> String:
	if not cars.is_empty() and cars[0] == main.player:
		return "YOU CONTROL THE PACE — ACCELERATE FROM "+main.track_data.launch_zone.instruction
	return "LEADER CONTROLS THE PACE — FOLLOW THE CAR AHEAD"
