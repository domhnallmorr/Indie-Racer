extends SceneTree
## Regression for the 2 November Turn 4 spin into the inside/pit wall.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	root.set_meta("roster_selection",{"track_id":"homestead","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.player
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	for hz in [60,120,240]:
		Engine.physics_ticks_per_second = hz
		for before_impact in [false,true]:
			await run_case(car,hz,before_impact)
	main.free()
	for failure in failures: push_error(failure)
	print("HOMESTEAD WALL LAUNCH PASSED" if failures.is_empty() else "HOMESTEAD WALL LAUNCH FAILED")
	quit(0 if failures.is_empty() else 1)

func run_case(car, hz: int, before_impact: bool) -> void:
	# Rounded telemetry snapshots at 95.842 s (approaching the wall) and
	# 96.575 s (crossing the raised paving edge after the first impact).
	# Replay freely from each snapshot; do not force the recorded trajectory.
	var dt := 1.0/hz
	car.reset_dynamics()
	car.global_position = car.track.to_global(Vector3(-211.063,.409,184.353) if before_impact else Vector3(-197.004,.410,183.850))
	car.rotation.y = deg_to_rad(-16.840 if before_impact else 2.148)
	await physics_frame
	await physics_frame
	car._sample_suspension_road(dt)
	if not before_impact:
		var heights := []
		for point in car.suspension_road_points: heights.append(car.track.to_local(point).y)
		check(heights.max()-heights.min() > .44,"Fixture must straddle the 45 cm paving edge")
	check(car.suspension_normal.dot(Vector3.UP) > .999,"A single-wheel road drop must not tilt the support plane")
	car.sim.u = 24.4095 if before_impact else -2.9109
	car.sim.v = -19.6191 if before_impact else -13.9120
	car.sim.yaw_rate = deg_to_rad(23.9862 if before_impact else 23.1898)
	car.sim.gear = 6
	car.sim.engine_omega = (3079.15 if before_impact else 2428.68)*TAU/60
	car.sim.front_omega = car.sim.u/car.sim.p.front_radius_m
	car.sim.rear_omega = car.sim.u/car.sim.p.rear_radius_m
	var peak_height := 0.0
	var peak_heave := 0.0
	var impacts := 0
	var traced := false
	for tick in range(10*hz):
		await physics_frame
		car.drive_step(dt,0,.9418 if before_impact else 0.0,-1.0 if before_impact else 0.0)
		peak_height = maxf(peak_height,car.track.to_local(car.global_position).y)
		peak_heave = maxf(peak_heave,absf(car.sim.suspension.heave_velocity_mps))
		if not car.wall_impact_this_step.is_empty(): impacts += 1
		if not traced and absf(car.sim.suspension.heave_velocity_mps) > 3:
			traced = true
			print("LAUNCH tick=",tick," at=",car.global_position," normal=",car.suspension_normal," gaps=",car.sim.suspension.gaps," rates=",car.sim.suspension.road_velocity," pitch=",car.sim.suspension.pitch," roll=",car.sim.suspension.roll," points=",car.suspension_road_points)
	if before_impact: check(impacts > 0,"Approach fixture must hit the real inside wall")
	check(peak_height < 1.0,"Inside-wall spin must not launch the chassis")
	check(peak_heave < 2.0,"Inside-wall spin must keep bounded suspension velocity")
	check(car.sim.suspension.has_support(),"Car must settle back onto the road after the spin")
	print("HOMESTEAD WALL hz=",hz," before_impact=",before_impact," impacts=",impacts," peak_height=",peak_height," peak_heave=",peak_heave)
