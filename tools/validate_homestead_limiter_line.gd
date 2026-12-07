extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.set_meta("roster_selection",{"track_id":"homestead","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var car = main.player
	car.driving_enabled = false
	await physics_frame
	var poly: PackedVector2Array = car.track_data.speed_zone
	var a := poly[0]
	var b := poly[-1]
	var across := (b-a).normalized()
	var forward := Vector2(-across.y,across.x)
	if forward.x < 0: forward = -forward
	car.rotation.y = atan2(-forward.x,-forward.y)
	for fraction in [.15,.5,.85]:
		var line := a.lerp(b,fraction)
		for offset in [-.05,.05]:
			var front: Vector2 = line+forward*offset
			var origin: Vector2 = front-forward*1.342882
			car.global_position = car.track.to_global(Vector3(origin.x,.41,origin.y))
			car.update_zone_state()
			assert(car.player_state.is_in_pit_speed_zone == (offset > 0),"Limiter should switch as front wheels cross painted line at fraction "+str(fraction))
			main._update_pit_state()
			assert(car.player_state.is_in_pit_speed_zone == (offset > 0),"Session and car should agree at the entry line")
	var half := poly.size()/2
	var exit := (poly[half-1]+poly[half])*.5
	for offset in [-.05,.05]:
		var front: Vector2 = exit+forward*offset
		var origin: Vector2 = front-forward*1.342882
		car.global_position = car.track.to_global(Vector3(origin.x,.41,origin.y))
		car.update_zone_state()
		assert(car.player_state.is_in_pit_speed_zone == (offset < 0),"Limiter should release as front wheels cross exit line")
	var marker: Vector3 = car.track_data.limiter_pose.origin
	assert(absf((Vector2(marker.x,marker.z)-exit).dot(forward)) < .01,
		"End-of-limit sign should match the painted exit")

	car.player_state.request_departure()
	var limit: float = car.track_data.speed_limit_kph/3.6
	for z in [178.5, 187.0, 194.5]:
		car.reset_dynamics()
		car.global_position = car.track.to_global(Vector3(0,.275,z))
		car.sim.u = 35.0
		await physics_frame
		car.drive_step(1.0/60.0,1.0,0.0,0.0)
		assert(car.player_state.is_in_pit_speed_zone and absf(car.speed_mps) <= limit+.001,
			"Full throttle should be capped across the pit lane at z="+str(z))
	car.reset_dynamics()
	var beyond_exit := exit+forward*3.0
	car.global_position = car.track.to_global(Vector3(beyond_exit.x,.275,beyond_exit.y))
	car.sim.u = 35.0
	await physics_frame
	car.drive_step(1.0/60.0,1.0,0.0,0.0)
	assert(not car.player_state.is_in_pit_speed_zone and car.speed_mps > limit,
		"Player can exceed 60 mph after crossing the painted exit")
	car.reset_dynamics()
	car.global_position = car.track.to_global(Vector3(0,.275,205.0))
	car.update_zone_state()
	assert(not car.player_state.is_in_pit_speed_zone,"Racing surface remains unrestricted")

	# Pose from the practice telemetry where the front tyre test falsely
	# triggered the limiter in Turn 4.
	car.global_position = car.track.to_global(Vector3(-405.481659,1.161366,165.301514))
	car.rotation.y = deg_to_rad(-129.026166629368)
	car.update_zone_state()
	assert(not car.player_state.is_in_pit_speed_zone,"Recorded Turn 4 pose must stay outside the pit limiter")
	print("HOMESTEAD LIMITER LINE PASSED")
	main.free()
	quit()

