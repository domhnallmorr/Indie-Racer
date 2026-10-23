extends SceneTree
## Ghost chassis must not hide the road from suspension or surface queries.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","session_mode":"practice","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.player.telemetry.stop()
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.player
	var rival = main.ai_cars[0]
	var second = main.ai_cars[1]
	check(car._suspension_owns_support(),"Fixture must use wheel-travel suspension")
	var terrain := StaticBody3D.new()
	terrain.position = Vector3(0,49.5,-8)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20,1,40)
	collider.shape = box
	terrain.add_child(collider)
	var surface := Node3D.new()
	root.add_child(surface)
	surface.add_child(terrain)
	car.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,50.16,0))
	car.reset_dynamics()
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	car.sim.gear = 0
	rival.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,50,-7))
	second.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,50.1,-7))
	for ai in [rival,second]:
		var driver = ai.get_node("Driver")
		driver.mode = driver.Mode.WAITING
		driver._update_car_collisions()
		check(ai in car.get_collision_exceptions(),"Parked AI must have a player collision exception")
	await physics_frame
	await physics_frame
	# The old query rejects the chassis hit without continuing to the road.
	car.global_position.z = -7
	var raw := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-.715,50.76,-8.342882),Vector3(-.715,48.16,-8.342882),1))
	check(not raw.is_empty() and raw.collider is CharacterBody3D,"Fixture must obstruct the suspension rays with a chassis")
	car._sample_suspension_road(1.0/120)
	check(car.sim.suspension.road_present.count(1) == 4,"All four wheels must see road through overlapping ghost cars")
	# Surface classification must also see the ground through the same cars.
	surface.name = "GroundGhostFixture"
	car.global_position.y = 50.45
	check(car._surface_grip() == car.parameters.values.grass_grip_multiplier,"Ghost chassis must not hide grass from the grip query")
	surface.name = "RoadGhostFixture"
	car.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,50.16,0))
	car.reset_dynamics()
	car.sim.u = 8
	car.sim.front_omega = 8/car.sim.p.front_radius_m
	car.sim.rear_omega = 8/car.sim.p.rear_radius_m
	var missing_support := 0
	var peak_height := 0.0
	var peak_heave := 0.0
	for tick in range(300):
		await physics_frame
		car.drive_step(1.0/120,0,0,0)
		if car.sim.suspension.road_present.count(1) != 4: missing_support += 1
		peak_height = maxf(peak_height,car.global_position.y-50)
		peak_heave = maxf(peak_heave,absf(car.sim.suspension.heave_velocity_mps))
	check(car.global_position.z < -11,"Player must drive completely through the parked AI")
	check(missing_support == 0,"Driving through ghosts must keep continuous wheel support")
	check(peak_height < .20 and peak_heave < .1,"Driving through ghosts must not launch the player")
	print("PIT GHOST SUSPENSION missing_support=",missing_support," peak_height=",peak_height," peak_heave=",peak_heave," final=",car.global_position)
	surface.free()
	main.free()
	for failure in failures: push_error(failure)
	print("PIT GHOST SUSPENSION PASSED" if failures.is_empty() else "PIT GHOST SUSPENSION FAILED")
	quit(0 if failures.is_empty() else 1)
