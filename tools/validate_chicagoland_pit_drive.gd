extends SceneTree
## Low-speed physics traversal; this controller is not an opponent AI profile.

func _initialize() -> void:
	call_deferred("run")

func v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func run() -> void:
	Engine.physics_ticks_per_second=120
	root.set_meta("roster_selection",{"track_id":"chicagoland","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var main=load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for i in range(5):await physics_frame
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode=CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode=Node.PROCESS_MODE_DISABLED
	var car=main.player
	car.player_state.request_departure()
	var paths:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/chicagoland/ai/reference_paths.json"))
	var route:Array=paths.pit_path
	car.reset_dynamics()
	car.global_position=v(route[0])+Vector3.UP*.08
	var direction:Vector3=v(route[1])-v(route[0])
	car.rotation.y=atan2(-direction.x,-direction.z)
	car.sim.u=12
	car.sim.select_gear(2)
	car.sim.front_omega=12/car.sim.p.front_radius_m
	car.sim.rear_omega=12/car.sim.p.rear_radius_m
	car.sim.engine_omega=maxf(car.sim.rear_omega*car.sim.ratio(),3000*TAU/60)
	var at:=0
	var impacts:=0
	var unsupported:=0
	var peak_heave:=0.0
	var max_error:=0.0
	var complete:=false
	for tick in range(240*120):
		await physics_frame
		var p:Vector3=car.global_position
		var best:=at
		for i in range(maxi(0,at-5),mini(route.size(),at+25)):
			if p.distance_squared_to(v(route[i]))<p.distance_squared_to(v(route[best])):best=i
		at=best
		var target:=at
		while target<route.size()-1 and p.distance_to(v(route[target]))<12:target+=1
		var delta:Vector3=v(route[target])-p
		var forward:Vector3=-car.global_basis.z
		var left:Vector3=Vector3.UP.cross(forward)
		var curvature:float=2*delta.dot(left)/maxf(4,Vector2(delta.x,delta.z).length_squared())
		var road_angle:float=atan(car.sim.p.wheelbase_m*curvature)
		var steering:float=rad_to_deg(road_angle)/car.sim.steering_lock_at_speed(absf(car.sim.u))
		car.drive_step(1.0/120,clampf((12-car.sim.u)*.2,0,.4),clampf((car.sim.u-12)*.2,0,.5),clampf(steering,-1,1))
		if not car.wall_impact_this_step.is_empty():impacts+=1
		if not car.sim.suspension.has_support():unsupported+=1
		peak_heave=maxf(peak_heave,absf(car.sim.suspension.heave_velocity_mps))
		max_error=maxf(max_error,Vector2(p.x-v(route[at]).x,p.z-v(route[at]).z).length())
		if tick%2400==0:print("DRIVE tick=",tick," route_index=",at," speed=",car.sim.u," pos=",p)
		if at>=route.size()-4:
			complete=true
			break
		if impacts>0 or max_error>4:break
	print("CHICAGOLAND DRIVE: complete=",complete," index=",at," impacts=",impacts," unsupported_ticks=",unsupported," peak_heave=",peak_heave," maximum_route_distance=",max_error)
	main.free()
	quit(0 if complete and impacts==0 and unsupported==0 and peak_heave<2 else 1)
