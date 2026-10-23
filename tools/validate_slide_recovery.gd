extends "res://tools/compare_slide_recovery.gd"
## Physical recovery contract: shared driver, no stability/traction assistance.
var refine := false

func make_sim(width: float, fine := false):
	return super.make_sim(width,fine or refine)

func _initialize() -> void:
	var config = Config.new()
	assert(config.load_directory("res://content/vehicles/open_wheel/physics"))
	parameters = config.values.duplicate(true)
	parameters.stability_assistance = 0.0
	parameters.traction_control = 0.0
	recovery_steering_limit_deg = 16.0
	var source := FileAccess.get_file_as_string("res://game/vehicle/bicycle_model.gd")
	fine_model = GDScript.new()
	fine_model.source_code = source.replace("MAX_INTEGRATION_STEP_S := .0005","MAX_INTEGRATION_STEP_S := .00025").replace(".8/clutch_rate",".4/clutch_rate")
	assert(fine_model.reload() == OK)
	curve_contract()
	throttle_contract()
	var rows: Array = []
	for mode in ["power","brake","brake_reverse"]:
		for delay in [0.0,.1,.2,.3]:
			calibration = Vector2(2,20)
			var row := controlled(2,mode,delay,1)
			var mirror := controlled(2,mode,delay,-1)
			check(absf(row.peak_beta-mirror.peak_beta) < .001,mode+": recovery mirrors")
			check(row.peak_beta < (25.0 if mode == "power" else 10.0) and row.recovery_seconds >= 0 and row.end_speed > 10,mode+": prompt correction catches without a spin or stop")
			var slide_sign := 0.0
			for frame in row.trace:
				if frame[0] >= row.onset and slide_sign == 0.0: slide_sign = signf(frame[1])
				if frame[0] >= row.onset+delay:
					check(-slide_sign*frame[1] < 2,mode+": steering unwind avoids an opposite slide")
			# Include steering unwind and final settle, not merely a temporary catch.
			for frame in row.trace.slice(row.trace.size()-60):
				check(absf(frame[1]) < 1 and absf(frame[2]) < rad_to_deg(.05),mode+": remains settled through the last second")
			refine = true
			var fine := controlled(2,mode,delay,1)
			refine = false
			check(fine.recovery_seconds >= 0 and fine.end_speed > 10,mode+": recovery survives integration refinement")
			check(absf(row.peak_beta-fine.peak_beta) < .3,mode+": peak sideslip converges")
			calibration = Vector2(1,3)
			var before := controlled(2,mode,delay,1)
			row["before_peak_beta"] = before.peak_beta
			row["refined_peak_beta"] = fine.peak_beta
			rows.append(row)
			if mode == "power":
				check(row.peak_beta < before.peak_beta and row.recovery_seconds < before.recovery_seconds,"Power catch improves over the former calibration")
			print("CATCH %s delay=%.1f before=%.3f after=%.3f refine=%.3f recovery=%.3f" % [mode,delay,before.peak_beta,row.peak_beta,fine.peak_beta,row.recovery_seconds])
	calibration = Vector2(2,20)
	for direction in [-1.0,1.0]:
		for delay in [.4,99.0]:
			var row := controlled(2,"power",delay,direction)
			check(row.peak_beta > 45,"Late or absent correction can still spin")
			rows.append(row)
	# Low/high speed equilibrium must not shift simply to make slides easier.
	for fast in [false,true]:
		calibration = Vector2(1,3)
		var before := steady_corner(2,fast)
		calibration = Vector2(2,20)
		var after := steady_corner(2,fast)
		check(absf(before.beta-after.beta) < .05 and absf(before.yaw-after.yaw) < .05,"Steady corner balance retained")
	DirAccess.make_dir_recursive_absolute("res://tmp")
	var file := FileAccess.open("res://tmp/slide_recovery_validation.json",FileAccess.WRITE)
	if file == null:
		push_error("Cannot write slide validation results")
		quit(1)
		return
	file.store_string(JSON.stringify(rows))
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("SLIDE RECOVERY PASSED: force budget, unchanged longitudinal response, prompt lift, mirrored catches/unwind, refinement, steady balance and retained spins.")
	quit(0 if failures.is_empty() else 1)

func curve_contract() -> void:
	calibration = Vector2(1,3)
	var before = make_sim(2)
	calibration = Vector2(2,20)
	var after = make_sim(2)
	for index in range(4):
		var stiffness: float = parameters.front_cornering_stiffness_n_rad if index < 2 else parameters.rear_cornering_stiffness_n_rad
		for load_n in [100.0,3500.0,12000.0]:
			var peak: float = after._peak_force(load_n,1,index)
			var load_scale: float = pow(load_n/parameters.reference_load_n,parameters.load_stiffness_exponent)
			var peak_angle: float = PI/2*peak/(stiffness*load_scale)
			for slip in [-1.0,-.12,0.0,.12,1.0]:
				for angle in [-.8,-.06,0.0,.06,.8]:
					var a: Vector2 = after._tyre(load_n,slip,angle,stiffness,1,index)
					var b: Vector2 = before._tyre(load_n,slip,angle,stiffness,1,index)
					check(a.is_finite() and a.length() <= peak+.001,"All combined forces stay within the same peak budget")
					check(absf(a.x-b.x) < .001,"Longitudinal force curve is unchanged at equal slip/load")
					check(a.is_equal_approx(-after._tyre(load_n,-slip,-angle,stiffness,1,index)),"Mirrored slip produces mirrored forces")
					if index < 2: check(a.is_equal_approx(b),"Front tyre curve unchanged")
			for fraction in [.001,.5,1.0]:
				check(after._tyre(load_n,0,peak_angle*fraction,stiffness,1,index).is_equal_approx(before._tyre(load_n,0,peak_angle*fraction,stiffness,1,index)),"Pre-peak stiffness and grip unchanged")
			var previous := peak
			for step in range(201):
				var force: Vector2 = after._tyre(load_n,0,peak_angle*(1+step*.1),stiffness,1,index)
				check(force.length() <= previous+.001,"Lateral falloff remains monotonic")
				previous = force.length()
			check(absf(previous/peak-parameters.sliding_grip_fraction) < .000001,"Large slip still tends to the original sliding floor")
			check(after._tyre(0,1,1,stiffness,1,index) == Vector2.ZERO and after._tyre(load_n,1,1,stiffness,0,index) == Vector2.ZERO,"Unloaded/gripless tyres produce no force")

func throttle_contract() -> void:
	var sim = make_sim(2)
	sim.throttle = 1
	sim.gear = 0
	for i in range(3): sim.advance(1.0/60,0,0,0)
	check(sim.throttle < .000001,"Full throttle closes within 50 ms after a lift")
	sim.reset()
	sim.gear = 0
	sim.advance(1.0/60,1,0,0)
	check(absf(sim.throttle-parameters.throttle_rate_s/60.0) < .000001,"Opening ramp retained")
