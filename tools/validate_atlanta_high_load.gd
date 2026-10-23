extends SceneTree
## Recorded-input entries on real Atlanta collision geometry, with free motion
## and suspension. This checks short entries, not completed high-speed laps.
const Model = preload("res://game/vehicle/bicycle_model.gd")
var failures: Array[String] = []
var hz := 120

class ComparedModel extends "res://game/vehicle/bicycle_model.gd":
	var legacy := false
	func _peak_force(load_n: float, grip: float, index: int = 0) -> float:
		if not legacy: return super._peak_force(load_n,grip,index)
		var native: float = maxf(0,load_n)*.5*.469078*(1.1 if index < 2 else 1.0)
		return maxf(0,load_n)*p.friction_coefficient*maxf(0,grip)*maxf(5000,64554-2.95*native-.0004915*native*native)/64554

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--hz=240": hz = 240
	Engine.physics_ticks_per_second = hz
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/atlanta_high_load.json"))
	var metadata := ConfigFile.new()
	assert(metadata.load("res://tools/fixtures/atlanta_high_load.cfg") == OK)
	var results := []
	for window in fixture.windows:
		var variants := []
		for legacy in [true,false]:
			var result: Dictionary = await replay_scene(window,metadata.get_value("run","physics"),legacy,fixture.columns)
			variants.append(result)
			results.append(result)
			if result.lost_support_frames != 0 or not is_finite(result.peak_beta_deg):
				failures.append(window.name+": finite driving state and continuous suspension support")
			var summary: Dictionary = result.duplicate()
			summary.erase("trace")
			print("ATLANTA LOAD REPLAY ",JSON.stringify(summary))
		# Validate that the old curve reconstruction actually follows the data.
		if variants[0].max_recorded_beta_error_deg > .75:
			failures.append(window.name+": legacy replay does not reconstruct the measured entry closely enough")
		if window.name.ends_with("spin"):
			if variants[1].peak_beta_deg >= variants[0].peak_beta_deg*.6:
				failures.append(window.name+": correction must materially reduce recorded-entry breakaway")
		elif variants[1].peak_beta_deg > 3:
			failures.append(window.name+": clean lower-speed entry remains controlled")
	DirAccess.make_dir_recursive_absolute("res://builds/atlanta_analysis")
	var output := FileAccess.open("res://builds/atlanta_analysis/load_curve_replays_%d.json" % hz,FileAccess.WRITE)
	output.store_string(JSON.stringify(results,"  "))
	for failure in failures: push_error(failure)
	print("ATLANTA HIGH LOAD ","PASSED" if failures.is_empty() else "FAILED")
	quit(0 if failures.is_empty() else 1)

func seed_sim(sim, window: Dictionary) -> void:
	var initial: Dictionary = window.initial
	sim.set_vehicle_mass(initial.vehicle_mass_kg)
	sim.u = initial.u_mps
	sim.v = initial.v_left_mps
	sim.yaw_rate = deg_to_rad(initial.yaw_deg_s)
	sim.steer = deg_to_rad(initial.steer_deg)
	sim.gear = int(initial.gear)
	sim.automatic = false
	sim.direct_steering = true
	sim.engine_omega = initial.rpm*TAU/60
	sim.clutch = initial.clutch_engagement
	sim._independent_front_active = true
	sim._independent_rear_active = true
	sim.p.final_drive = initial.final_drive
	for i in range(6): sim.p.forward_ratios[i] = initial["gear_ratio_%d" % (i+1)]
	sim.throttle = initial.engine_opening
	sim.load_transfer_acceleration = initial.load_transfer_accel_mps2
	sim.lateral_contact_acceleration = initial.lateral_contact_accel_mps2
	for axle in ["front","rear"]:
		for side in ["left","right"]:
			sim.set(axle+"_"+side+"_omega",initial[axle+"_"+side+"_omega_rad_s"])
		sim.set(axle+"_omega",(sim.get(axle+"_left_omega")+sim.get(axle+"_right_omega"))*.5)

func replay_scene(window: Dictionary, parameters: Dictionary, legacy: bool, columns: Array) -> Dictionary:
	root.set_meta("roster_selection",{"track_id":"atlanta","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false,"seed":123})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var car = main.player
	car.set_physics_process(false)
	car.sim = ComparedModel.new()
	car.sim.configure(parameters.duplicate(true))
	car.sim.legacy = legacy
	car.load_suspension_setup(main.track_session_file)
	var sim = car.sim
	var initial: Dictionary = window.initial
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	car.global_transform = car.track.global_transform*Transform3D(Basis(Vector3.UP,deg_to_rad(initial.heading_deg)),Vector3(initial.track_x_m,initial.track_y_m,initial.track_z_m))
	# Initialize road samples at the actual recorded pose, then seed the body
	# modes and velocities from the same snapshot. No settling teleports.
	car.suspension_normal = Vector3(initial.normal_x,initial.normal_y,initial.normal_z)
	car.previous_suspension_road_basis = car._suspension_world_road_basis(car.suspension_normal)
	await physics_frame
	car._sample_suspension_road(initial.dt_s)
	seed_sim(sim,window)
	sim.suspension.roll = deg_to_rad(initial.body_roll_deg)
	sim.suspension.pitch = deg_to_rad(initial.body_pitch_deg)
	sim.suspension.roll_rate = deg_to_rad(initial.body_roll_rate_deg_s)
	sim.suspension.pitch_rate = deg_to_rad(initial.body_pitch_rate_deg_s)
	sim.suspension.heave_velocity_mps = initial.heave_velocity_mps
	car.player_state.fuel_gal = initial.fuel_gal
	car.player_state.tyre_warmup_laps = int(initial.tyre_warmup_laps)
	var forward: Vector3 = (-car.global_basis.z).slide(car.suspension_normal).normalized()
	var left: Vector3 = car.suspension_normal.cross(forward).normalized()
	car.velocity = forward*sim.u+left*sim.v+car.suspension_normal*initial.heave_velocity_mps
	var peak := 0.0
	var error := 0.0
	var trace := []
	var lost := 0
	var max_position_error := 0.0
	for frame in window.frames:
		var r := {}
		for i in range(columns.size()): r[columns[i]] = frame[i]
		sim.set_vehicle_mass(r.vehicle_mass_kg)
		sim.p.downforce_area_m2 = r.downforce_area_m2
		sim.p.drag_area_m2 = r.drag_area_m2
		sim.p.front_downforce_fraction = r.front_aero_fraction
		for i in range(4):
			var wheel: String = ["fl","fr","rl","rr"][i]
			car.player_state.tyre_conditions[i] = r[wheel+"_condition"]
		for sub in range(hz/120):
			await physics_frame
			car.drive_step(1.0/hz,r.throttle_input,r.brake_input,r.steering_input,true)
			if not sim.suspension.has_support(): lost += 1
		var at: Vector3 = car.track.to_local(car.global_position)
		max_position_error = maxf(max_position_error,at.distance_to(Vector3(r.track_x_m,r.track_y_m,r.track_z_m)))
		var beta: float = rad_to_deg(atan2(sim.v,sim.u))
		var recorded: float = rad_to_deg(atan2(r.v_left_mps,r.u_mps))
		peak = maxf(peak,absf(beta))
		error = maxf(error,absf(beta-recorded))
		trace.append([r.time_s,beta,recorded,rad_to_deg(sim.yaw_rate)])
	main.free()
	await process_frame
	return {"window":window.name,"legacy":legacy,"hz":hz,"peak_beta_deg":peak,"max_recorded_beta_error_deg":error,"max_position_error_m":max_position_error,"lost_support_frames":lost,"trace":trace}
