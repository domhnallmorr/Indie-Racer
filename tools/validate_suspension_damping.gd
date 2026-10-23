extends SceneTree
const Travel = preload("res://game/vehicle/travel_suspension.gd")
const Config = preload("res://game/vehicle/physics_config.gd")
var failures: Array[String] = []
var p: Dictionary

func check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)

func bump_case(bump: float, rebound: float, hz: int) -> Dictionary:
	var body = Travel.new()
	body.configure_indy("res://content/vehicles/open_wheel/physics/indy_suspension.cfg")
	body.rate_model.set_damping_scales(bump,rebound)
	var height := .16
	var peak_load := 0.0
	var peak_speed := 0.0
	var dt := 1.0/hz
	for frame in range(6*hz):
		var t := frame*dt
		var road := 0.0
		var road_speed := 0.0
		if t >= 1 and t < 1.2:
			road = .015*(1-cos(TAU*(t-1)/.2))
			road_speed = .015*TAU/.2*sin(TAU*(t-1)/.2)
		body.begin_frame(PackedFloat64Array([height-road,height,height,height]),PackedFloat64Array([road_speed,0,0,0]),PackedByteArray([1,1,1,1]))
		var steps := int(ceil(dt/.0005))
		for step in range(steps):
			body.advance_travel(dt/steps,800,p,9.81,9.81,0,0,0,0)
			for load_n in body.loads: check(is_finite(load_n) and load_n >= 0,"Split damping retains finite unilateral loads")
			peak_load = maxf(peak_load,body.loads[0])
			peak_speed = maxf(peak_speed,absf(body.heave_velocity_mps))
		height += body.heave_delta_m
	check(absf(height-.16) < .0001 and absf(body.heave_velocity_mps) < .001 and absf(body.roll) < .0001 and absf(body.pitch) < .0001,"Directional bump response settles to baseline stance")
	return {"peak_load":peak_load,"peak_speed":peak_speed}

func _initialize() -> void:
	var cfg = Config.new()
	cfg.load_directory("res://content/vehicles/open_wheel/physics")
	p = cfg.values
	var body = Travel.new()
	body.configure_indy("res://content/vehicles/open_wheel/physics/indy_suspension.cfg")
	var network = body.rate_model
	check(network.bump_damping_scale == 1 and network.rebound_damping_scale == 1,"Defaults preserve v7")
	var zeros := PackedFloat64Array([0,0,0,0])
	var up := PackedFloat64Array([.1,.1,.1,.1])
	var down := PackedFloat64Array([-.1,-.1,-.1,-.1])
	var base_up: PackedFloat64Array = network.forces(zeros,up,p,800)
	var base_down: PackedFloat64Array = network.forces(zeros,down,p,800)
	var deformation := PackedFloat64Array([.02,.01,-.01,.005])
	var spring: PackedFloat64Array = network.forces(deformation,zeros,p,800)
	network.set_damping_scales(.5,1.5)
	var split_up: PackedFloat64Array = network.forces(zeros,up,p,800)
	var split_down: PackedFloat64Array = network.forces(zeros,down,p,800)
	for i in range(4):
		check(absf(split_up[i]-base_up[i]*.5) < .001,"Compression uses bump setting")
		check(absf(split_down[i]-base_down[i]*1.5) < .001,"Extension uses rebound setting")
	check(network.forces(deformation,zeros,p,800) == spring,"Damping cannot change static spring force")
	network.set_damping_scales(.5,.75)
	check(network.forces(zeros,up,p,800) == split_up,"Rebound adjustment leaves pure compression unchanged")
	network.set_damping_scales(1.25,1.5)
	check(network.forces(zeros,down,p,800) == split_down,"Bump adjustment leaves pure extension unchanged")
	# Arbitrary mixed velocities include axle twist and opposing front/rear
	# motion. Dampers must still dissipate energy and preserve L/R symmetry.
	for scales in [Vector2(.25,2),Vector2(2,.25)]:
		network.set_damping_scales(scales.x,scales.y)
		for sample in range(64):
			var speed := PackedFloat64Array()
			for i in range(4): speed.append(sin(sample*1.73+i*1.17)*.3)
			var force: PackedFloat64Array = network.forces(zeros,speed,p,800)
			var power := 0.0
			for i in range(4): power += force[i]*speed[i]
			check(power >= 0,"Mixed bump/rebound always dissipates energy")
			var mirrored: PackedFloat64Array = network.forces(zeros,PackedFloat64Array([speed[1],speed[0],speed[3],speed[2]]),p,800)
			for i in range(4): check(absf(force[i]-mirrored[i^1]) < .001,"Damping tuning preserves left/right symmetry")
		check(absf(network.damper_force(10000,.00000001))+absf(network.damper_force(10000,-.00000001)) < .001,"Force is continuous through zero speed")
	check(not network.set_damping_scales(NAN,1) and not network.set_damping_scales(.1,1) and not network.set_damping_scales(1,3),"Invalid tuning rejected")
	var baseline := bump_case(1,1,120)
	var tuned := bump_case(.75,1.25,120)
	var fast := bump_case(.75,1.25,240)
	check(absf(tuned.peak_load-baseline.peak_load) > 10,"Directional tuning changes physical bump response")
	check(absf(tuned.peak_load-fast.peak_load)/fast.peak_load < .08,"Directional damping retains 120/240 Hz convergence")
	for extremes in [Vector2(.25,2),Vector2(2,.25)]: bump_case(extremes.x,extremes.y,120)
	print("DAMPING baseline=",baseline," tuned_120=",tuned," tuned_240=",fast)
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("SUSPENSION DAMPING PASSED: independent directions, static balance, passive power, symmetry, settling and convergence.")
	quit(0 if failures.is_empty() else 1)
