extends SceneTree
## Real collision road, parked peaks and a full prescribed 100 m/s lap.
## Prescribed horizontal motion isolates support from driver steering error.
var failures: Array[String] = []
var hz := 120

func check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="): hz = int(arg.trim_prefix("--hz="))
	Engine.physics_ticks_per_second = hz
	Engine.time_scale = 1
	call_deferred("run")

func run() -> void:
	root.set_meta("roster_selection",{"track_id":"texas","session_mode":"private_testing","seed":123})
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	root.add_child(main)
	await physics_frame
	var car = main.player
	car.set_physics_process(false)
	car.driving_enabled = true
	var circuit: Node3D = car.track
	var suspension = car.sim.suspension
	check(car._suspension_owns_support() and car.can_adjust_live_bars(),"Texas defaults to travel suspension with live bars")
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/texas/ai/reference_paths.json"))
	var path: Array = reference.reference_path
	var dt := 1.0/hz
	for index in [0,333,600,874]:
		var row: Array = path[index]
		var next: Array = path[index+1]
		car.reset_dynamics()
		car.global_transform = circuit.global_transform*Transform3D(Basis(Vector3.UP,atan2(-(next[0]-row[0]),-(next[2]-row[2]))),Vector3(row[0],row[1]+.02,row[2]))
		car.sim.gear = 0
		for tick in range(3*hz):
			await physics_frame
			car.drive_step(dt,0,1,0)
		check(suspension.has_support() and suspension.road_present.count(1) == 4,"All four road samples present on parked banking")
		check(absf(suspension.heave_velocity_mps) < .02,"Parked bank heave settles")
		var expected: float = car.sim.vehicle_mass_kg*9.81*car.suspension_normal.y
		check(absf(car.sim.front_load+car.sim.rear_load-expected) < 120,"Parked road-normal weight balance")
		var gap := 0.0
		for wheel in car.suspension_wheels:
			var bottom: Vector3 = wheel.to_global(Vector3(0,-.327,0))
			var query := PhysicsRayQueryParameters3D.create(bottom+Vector3.UP*.5,bottom-Vector3.UP*.5,1)
			query.exclude = [car.get_rid()]
			var hit: Dictionary = root.world_3d.direct_space_state.intersect_ray(query)
			check(not hit.is_empty(),"Rendered wheel has road below it")
			if not hit.is_empty(): gap = maxf(gap,absf((bottom-hit.position).dot(hit.normal)))
		check(gap < .035,"Rendered wheel stays within 35 mm of bank")
		print("TEXAS PARK hz=",hz," index=",index," bank_deg=",rad_to_deg(acos(car.suspension_normal.y))," wheel_gap_m=",gap)
	# Use measured path distances, carrying only the integrated ride height.
	var distances := PackedFloat64Array([0.0])
	for i in range(1,path.size()):
		var a: Array = path[i-1]
		var b: Array = path[i]
		distances.append(distances[-1]+Vector3(b[0]-a[0],b[1]-a[1],b[2]-a[2]).length())
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	car.reset_dynamics()
	var offset := .02
	var index := 0
	var previous_heading := 0.0
	var lost := 0
	var chassis := 0
	var max_roll := 0.0
	var max_heave := 0.0
	var max_load := 0.0
	var max_bank := 0.0
	for tick in range(int(distances[-1]/100.0*hz)):
		await physics_frame
		var distance := tick*100.0*dt
		while index+2 < path.size() and distances[index+1] < distance: index += 1
		var a: Array = path[index]
		var b: Array = path[index+1]
		var fraction := (distance-distances[index])/(distances[index+1]-distances[index])
		var at := Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),fraction)
		var target := circuit.to_global(at)
		var heading := atan2(-(b[0]-a[0]),-(b[2]-a[2]))
		car.global_position = Vector3(target.x,target.y+offset,target.z)
		car.rotation.y = heading
		car.sim.u = 100
		car.sim.v = 0
		car.sim.yaw_rate = wrapf(heading-previous_heading,-PI,PI)*hz if tick > 0 else 0
		for axle in ["front","rear"]:
			var omega: float = 100/car.sim.p.get(axle+"_radius_m")
			for suffix in ["_omega","_left_omega","_right_omega"]: car.sim.set(axle+suffix,omega)
		if tick == hz*6 or tick == hz*16:
			var before: float = suspension.rate_model.bar_scales[0]
			check(car.adjust_live_bar(0,1) and suspension.rate_model.bar_scales[0] > before,"Live bar changes during bank traversal")
		car.drive_step(dt,0,0,.02,true)
		if not suspension.has_support(): lost += 1
		if car.is_on_floor(): chassis += 1
		max_roll = maxf(max_roll,absf(rad_to_deg(suspension.roll)))
		max_heave = maxf(max_heave,absf(suspension.heave_velocity_mps))
		max_bank = maxf(max_bank,rad_to_deg(acos(car.suspension_normal.y)))
		for load_n in car.sim.wheel_loads:
			check(is_finite(load_n) and load_n >= 0,"Finite nonnegative wheel loads at speed")
			max_load = maxf(max_load,load_n)
		check(car.global_position.is_finite(),"Finite position throughout banking transitions")
		var query := PhysicsRayQueryParameters3D.create(car.global_position+Vector3.UP*.6,car.global_position-Vector3.UP*2,1)
		query.exclude = [car.get_rid()]
		var hit: Dictionary = root.world_3d.direct_space_state.intersect_ray(query)
		if not hit.is_empty(): offset = car.global_position.y-hit.position.y
		previous_heading = heading
	check(lost == 0,"Full-speed lap retains suspension support")
	check(chassis == 0,"Suspension supports car without chassis bottoming")
	check(max_roll < 8 and max_heave < 5,"Bank transitions keep body roll and heave bounded")
	check(max_bank > 23,"Traversal reaches Texas steep banking")
	print("TEXAS TRAVEL hz=",hz," lost=",lost," chassis=",chassis," roll_deg=",max_roll," heave_mps=",max_heave," peak_wheel_n=",max_load," bank_deg=",max_bank)
	car.telemetry.stop()
	main.free()
	for failure in failures: push_error(failure)
	print("TEXAS SUSPENSION PASSED" if failures.is_empty() else "TEXAS SUSPENSION FAILED")
	quit(0 if failures.is_empty() else 1)
