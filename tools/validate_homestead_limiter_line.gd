extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.set_meta("roster_selection",{"track_id":"homestead","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var car = main.player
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
	var half := poly.size()/2
	var exit := (poly[half-1]+poly[half])*.5
	for offset in [-.05,.05]:
		var front: Vector2 = exit+forward*offset
		var origin: Vector2 = front-forward*1.342882
		car.global_position = car.track.to_global(Vector3(origin.x,.41,origin.y))
		car.update_zone_state()
		assert(car.player_state.is_in_pit_speed_zone == (offset < 0),"Limiter should release as front wheels cross exit line")
	print("HOMESTEAD LIMITER LINE PASSED")
	main.free()
	quit()

