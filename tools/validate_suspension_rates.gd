extends SceneTree
const Travel = preload("res://game/vehicle/travel_suspension.gd")
const Config = preload("res://game/vehicle/physics_config.gd")
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)

func _initialize() -> void:
	var config = Config.new()
	check(config.load_directory("res://content/vehicles/open_wheel/physics"),"Vehicle config loads")
	var p: Dictionary = config.values
	var body = Travel.new()
	check(body.configure_indy("res://content/vehicles/open_wheel/physics/indy_suspension.cfg"),"Spring network loads")
	var network = body.rate_model
	var f: float = p.front_weight_fraction
	var a: float = p.wheelbase_m*(1-f)
	var b: float = p.wheelbase_m*f
	var xs := [a,a,-b,-b]
	var ys := [p.front_track_m*.5,-p.front_track_m*.5,p.rear_track_m*.5,-p.rear_track_m*.5]
	var w := [f*.5,f*.5,(1-f)*.5,(1-f)*.5]
	var zeros := PackedFloat64Array([0,0,0,0])
	var kh := 1200000.0
	var kp: float = body.pitch_stiffness_nm_rad*6
	var kr: float = body.roll_stiffness_nm_rad*2
	var worst_match := 0.0
	# Compare planar body motions and velocities against accepted v6 modal
	# forces, including the complete supported balance range and fuel masses.
	for mass in [700.0,800.0]:
		var ch := 1.6*sqrt(kh*mass)
		var cp := 1.6*sqrt(kp*1000*mass/p.mass_kg)
		var cr := 1.6*sqrt(kr*2000*mass/p.mass_kg)
		for balance in [.35,.5,.65]:
			p.front_roll_stiffness_fraction = balance
			var q := PackedFloat64Array()
			var v := PackedFloat64Array()
			for i in range(4):
				q.append(.004+xs[i]*.002+ys[i]*.006)
				v.append(.01+xs[i]*.003+ys[i]*.005)
			var actual: PackedFloat64Array = network.forces(q,v,p,mass)
			var effective: Dictionary = network.effective(p,mass)
			check(absf(effective.heave_k-kh) < .01 and absf(effective.pitch_k-kp) < .01 and absf(effective.roll_k-kr) < .1,"Derived rates retain accepted modal tune")
			check(effective.bars.x >= 0 and effective.bars.y >= 0,"Supported balance requires only passive bars")
			for i in range(4):
				var share: float = balance if i < 2 else 1-balance
				var expected: float = w[i]*(kh*.004+ch*.01)+w[i]*xs[i]/(a*b)*(kp*.002+cp*.003)+share/(2*ys[i])*(kr*.006+cr*.005)
				worst_match = maxf(worst_match,absf(actual[i]-expected))
	check(worst_match < .01,"Planar forces match v6 including damping")
	p.front_roll_stiffness_fraction = .5
	var before: Dictionary = network.effective(p,700).duplicate(true)
	p.front_roll_stiffness_fraction = .65
	var after: Dictionary = network.effective(p,700)
	check(before.corner_k == after.corner_k and before.corner_c == after.corner_c,"Roll balance never retunes corner springs or dampers")
	check(after.bars.x > before.bars.x and after.bars.y < before.bars.y,"Front balance adds front bar and removes rear bar")
	p.front_roll_stiffness_fraction = .5
	# Equal/opposite travel on just the front axle cannot push the rear axle.
	var front_twist: PackedFloat64Array = network.forces(PackedFloat64Array([.01,-.01,0,0]),zeros,p,700)
	check(absf(front_twist[2])+absf(front_twist[3]) < .00001,"Anti-roll bar responds locally to its axle")
	# Verify spring energy reciprocity and nonnegative elastic/damping work for
	# arbitrary warped road inputs, not only the three rigid body modes.
	var matrix: Array[PackedFloat64Array] = []
	for column in range(4):
		var unit := zeros.duplicate()
		unit[column] = 1
		matrix.append(network.forces(unit,zeros,p,700))
	for i in range(4):
		for j in range(4): check(absf(matrix[i][j]-matrix[j][i]) < .001,"Spring network is reciprocal")
	for sample in range(64):
		var q := PackedFloat64Array()
		for i in range(4): q.append(sin(sample*1.37+i*2.19)*.02)
		var spring: PackedFloat64Array = network.forces(q,zeros,p,700)
		var damper: PackedFloat64Array = network.forces(zeros,q,p,700)
		var energy := 0.0
		var dissipation := 0.0
		for i in range(4):
			energy += q[i]*spring[i]
			dissipation += q[i]*damper[i]
		check(energy >= 0 and dissipation >= 0,"Springs store energy and dampers dissipate it")
	# A motion-ratio change must alter wheel stiffness quadratically and modal
	# rates must follow it, rather than a hidden target stiffness overriding it.
	network.motion_ratios[0] *= .5
	network.invalidate()
	var changed: Dictionary = network.effective(p,700)
	check(absf(changed.corner_k[0]-before.corner_k[0]*.25) < .0001,"Wheel rate follows squared motion ratio")
	check(changed.heave_k < before.heave_k and changed.pitch_k < before.pitch_k and changed.roll_k < before.roll_k,"Physical spring change reaches derived body rates")
	p.front_roll_stiffness_fraction = .999
	var limited: Dictionary = network.effective(p,700)
	check(limited.bars.y >= 0 and limited.front_roll_fraction < .999,"Impossible balance respects passive corner-spring floor")
	var invalid := ConfigFile.new()
	invalid.load("res://content/vehicles/open_wheel/physics/indy_suspension.cfg")
	invalid.set_value("wheel_rates","motion_ratios",[.8,-.8,.8,.8])
	check(not network.configure(invalid),"Reject invalid motion ratio")
	print("SPRING NETWORK planar_v6_max_force_error_n=",worst_match," reference=",before)
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("SUSPENSION RATES PASSED: modal matching, bar adjustment, local axle response, passive energy and motion-ratio sensitivity.")
	quit(0 if failures.is_empty() else 1)
