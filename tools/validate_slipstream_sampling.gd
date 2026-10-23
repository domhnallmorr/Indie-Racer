extends SceneTree
const Sampler = preload("res://game/vehicle/slipstream_sampler.gd")
const Tow = preload("res://game/vehicle/slipstream.gd")
const NativeAi = preload("res://game/ai/native_ai.gd")
const Model = preload("res://game/vehicle/bicycle_model.gd")
const Config = preload("res://game/vehicle/physics_config.gd")
var failures: Array[String] = []

class State extends RefCounted:
	var is_in_pit_lane := false
	var is_in_pit_speed_zone := false

class Participant extends Node3D:
	var physics_ready := true
	var slipstream_enabled := true
	var collision_layer := 1
	var player_state := State.new()
	var track: Node3D
	var speed := 70.0
	func slipstream_forward_speed() -> float: return speed

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func validate() -> void:
	if not "--no-telemetry" in OS.get_cmdline_user_args():
		push_error("This fixture requires --no-telemetry")
		quit(1)
		return
	var track := Node3D.new()
	root.add_child(track)
	var leader := Participant.new()
	leader.name = "Leader"
	var follower := Participant.new()
	follower.name = "Follower"
	for car in [leader,follower]:
		car.track = track
		track.add_child(car)
		car.add_to_group(Tow.GROUP)
	follower.position.z = 10.0
	# Count real queries, independent of the physics rate and initial phase.
	for hz in [60,120,240]:
		var clock = Sampler.new()
		for tick in range(hz): clock.update(follower,1.0/hz,true)
		var before: int = clock.sample_count
		for tick in range(hz*3): clock.update(follower,1.0/hz,true)
		var expected := roundi(minf(Sampler.sample_hz,hz)*3)
		check(clock.sample_count-before == expected,"Cadence at "+str(hz)+" Hz physics")
		check(clock.target > .99 and clock.dirty_air_target > .99,"Both wake targets sampled")
	var dt := 1.0/120
	var clock = Sampler.new()
	clock.update(follower,dt,true)
	check(clock.sample_count == 1 and clock.target > .99,"First sample is immediate")
	# Get past the startup phase, then move the source outside the wake.
	while clock.sample_count < 2: clock.update(follower,dt,true)
	leader.position.x = 20.0
	var before: int = clock.sample_count
	var elapsed := 0.0
	while clock.sample_count == before and elapsed < .11:
		clock.update(follower,dt,true)
		elapsed += dt
		if clock.sample_count == before:
			check(clock.target > .99 and clock.dirty_air_target > .99,"Targets held between searches")
	check(elapsed <= .1+1e-8 and clock.target == 0 and clock.dirty_air_target == 0,"Wake exit detected within 100 ms")
	leader.position.x = 0.0
	clock.reset()
	clock.update(follower,dt,true)
	clock.update(follower,dt,false)
	check(clock.dirty_air_target == 0 and clock.target > .99,"Dirty air disable is immediate and independent")
	for exclusion in ["disabled","pit","ghost","retired","slow"]:
		clock.reset()
		clock.update(follower,dt,true)
		match exclusion:
			"disabled": follower.slipstream_enabled = false
			"pit": follower.player_state.is_in_pit_lane = true
			"ghost": follower.set_meta("pit_ghost",true)
			"retired": follower.set_meta("retired",true)
			"slow": follower.speed = 20.0
		before = clock.sample_count
		clock.update(follower,dt,true)
		check(clock.target == 0 and clock.dirty_air_target == 0 and clock.sample_count == before,"Immediate exclusion without search: "+exclusion)
		follower.slipstream_enabled = true
		follower.player_state.is_in_pit_lane = false
		follower.set_meta("pit_ghost",false)
		follower.set_meta("retired",false)
		follower.speed = 70.0
		clock.update(follower,dt,true)
		check(clock.target > .99,"Reactivation samples current wake: "+exclusion)
	before = clock.sample_count
	clock.update(follower,.7,true)
	check(clock.sample_count == before+1,"Long step does not trigger catch-up searches")
	clock.reset()
	leader.position.x = 20.0
	clock.update(follower,dt,true)
	check(clock.target == 0 and clock.dirty_air_target == 0,"Reset discards cached targets")
	# The real dynamic model must continue responding on every physics tick.
	var config = Config.new()
	check(config.load_directory("res://content/vehicles/open_wheel/physics"),"Physics loads")
	var model = Model.new()
	model.configure(config.values)
	leader.position.x = 0.0
	clock.reset()
	for tick in range(24):
		clock.update(follower,dt,true)
		model.slipstream_target = clock.target
		model.dirty_air_target = clock.dirty_air_target
		var previous: float = model.slipstream_strength
		var previous_dirty: float = model.dirty_air_strength
		model.advance(dt,0,0,0)
		check(model.slipstream_strength > previous and model.dirty_air_strength > previous_dirty,"Smoothing advances every physics tick")
	track.free()
	check(NativeAi.failures == 0,"Native/GDScript targets match")
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("SLIPSTREAM SAMPLING PASSED: ",Sampler.sample_hz," Hz, cadence, held targets, exits, exclusions, reset and full-rate smoothing.")
	quit(0 if failures.is_empty() else 1)
