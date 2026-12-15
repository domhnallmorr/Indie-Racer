extends RefCounted
## An optional, short lift when the race leader catches this AI from behind.
## This never selects a lane, changes pass priority or controls the player.
const APPROACH_M := 50.0
const CLOSE_M := 15.0
const NO_LIFT_CHANCE := .25
const MAX_LIFT_MPS := .65
const DURATION_S := 2.5
const EASE_S := .75

var rng := RandomNumberGenerator.new()
var pursuer: Node3D
var lift_mps := 0.0
var elapsed_s := 0.0

func configure(seed_value: int) -> void:
	rng.seed = seed_value ^ 0xB10E
	_clear()

func _clear() -> void:
	pursuer = null
	lift_mps = 0.0
	elapsed_s = 0.0

func _green(driver) -> bool:
	var session = driver.practice_session
	return (driver.race_pit_cycle and driver.mode == driver.Mode.RACING and not driver.car_ghost
		and not driver.car.human_controlled and not driver.car.player_state.is_in_pit_lane
		and session != null and session.session_type == session.SessionType.RACE and session.status == session.Status.RUNNING
		and session.race_control != null and not session.race_control.active() and session.race_control.restart_launch == null)

func update(driver, delta: float) -> void:
	var craft = driver.racecraft
	if (not _green(driver) or not craft.enabled or craft.launch_weight > 0.0 or craft.green_launch_lane_hold_remaining_s > 0.0
			or craft.green_launch_acceleration_remaining_s > 0.0 or driver.car.get_meta("withdrawing",false)):
		_clear()
		return
	var nearest: Node3D
	var distance := INF
	for other in craft.nearby:
		if other.gap < 0.0 and -other.gap < distance:
			nearest = other.car
			distance = -other.gap
	# A car that just unlapped itself sees the leader appear close behind.
	# Require a fresh catch from a distance, regardless of time spent close.
	# This also prevents repeated rolls when the leader sits on the bumper.
	if nearest == null or distance <= craft.alongside_gap_m:
		_clear()
		return
	if distance >= APPROACH_M:
		pursuer = nearest
		lift_mps = 0.0
		elapsed_s = 0.0
		return
	if nearest != pursuer:
		_clear()
		return
	# The leader may settle at the track's following reserve (20 m at Kansas).
	# A catch in a bend can wait for the straight. Never restart an old lift.
	if distance > maxf(CLOSE_M,craft.collision_guard_gap_m+3.0) or not craft.corner_id.is_empty():
		if lift_mps > 0.0: _clear()
		return
	var control = driver.practice_session.race_control
	var closing: float = pursuer.speed_mps-driver.car.speed_mps
	if (craft.opponent != null or craft._alongside_for_corner()
			or not is_equal_approx(craft.lane,craft.target_lane) or driver.car.speed_mps < 40.0
			or closing < -.2 or closing > 4.0 or not control.is_lapping(pursuer,driver.car)):
		_clear()
		return
	if lift_mps == 0.0:
		var rival := pursuer.get_node_or_null("Driver")
		# A quicker car on fresh tyres should be free to pull away.
		if (rival != null and driver.has_method("target_lap_s") and rival.has_method("target_lap_s")
				and driver.target_lap_s() < rival.target_lap_s()):
			_clear()
			return
		var roll := rng.randf()
		if roll < NO_LIFT_CHANCE:
			_clear()
			return
		lift_mps = remap(roll,NO_LIFT_CHANCE,1.0,.2,MAX_LIFT_MPS)
	elapsed_s += delta
	if elapsed_s >= DURATION_S:
		_clear()

func apply(driver, request: float, delta: float) -> float:
	# Apply after the cached traffic limit, at the actual driving cadence.
	# Never compound collision avoidance, braking for a bend or a yellow.
	if lift_mps <= 0.0 or driver.traffic_reason != "clear" or not _green(driver) or request < driver.car.speed_mps:
		return request
	var weight := smoothstep(0.0,EASE_S,minf(elapsed_s,DURATION_S-elapsed_s))
	var reduction := minf(lift_mps,request*.0075)*weight
	var target := maxf(request-reduction,driver.car.speed_mps-.5*delta)
	if target < request:
		driver.traffic_reason = "blue_flag_lift"
	return target
