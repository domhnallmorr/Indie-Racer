extends SceneTree
const Travel = preload("res://game/vehicle/travel_suspension.gd")
const Model = preload("res://game/vehicle/bicycle_model.gd")
const Config = preload("res://game/vehicle/physics_config.gd")
const PROFILE = "res://content/vehicles/open_wheel/physics/indy_suspension.cfg"
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)

func _initialize() -> void:
	var cfg = Config.new()
	cfg.load_directory("res://content/vehicles/open_wheel/physics")
	var p: Dictionary = cfg.values
	var body = Travel.new()
	body.configure_indy(PROFILE)
	var rates = body.rate_model
	var shocks: Array = Array(rates.reference_shocks)
	var zeros := PackedFloat64Array([0,0,0,0])
	var q := PackedFloat64Array([.007,.002,-.003,.011])
	var v := PackedFloat64Array([.01,-.02,.03,.015])
	# A pre-existing roll balance must migrate without changing the force law.
	for share in [.35,.5,.65]:
		p.front_roll_stiffness_fraction = share
		rates.independent_bars = false
		rates.invalidate()
		var old_force: PackedFloat64Array = rates.forces(q,v,p,800)
		rates.set_icr2_setup([1,1],shocks,[0,0,0,0],share)
		var migrated: PackedFloat64Array = rates.forces(q,v,p,800)
		for i in range(4): check(absf(old_force[i]-migrated[i]) < .001,"Existing roll tune migrates exactly")
	p.front_roll_stiffness_fraction = .5
	rates.set_icr2_setup([1,1],shocks,[0,0,0,0],.5)
	var baseline: Dictionary = rates.effective(p,800).duplicate(true)
	var pure_heave: PackedFloat64Array = rates.forces(PackedFloat64Array([.01,.01,.01,.01]),zeros,p,800)
	rates.set_icr2_setup([1.5,1],shocks,[0,0,0,0])
	var front: Dictionary = rates.effective(p,800).duplicate(true)
	check(front.bars.x > baseline.bars.x and front.bars.y == baseline.bars.y and front.bar_c.y == baseline.bar_c.y,"Front bar adjustment leaves rear bar alone")
	check(is_equal_approx(front.bars.x,baseline.bars.x*1.25),"150% control gives 125% physical stiffness: half the previous increase")
	check(is_equal_approx(front.bar_c.x,baseline.bar_c.x*sqrt(1.25)),"Roll damping follows the reduced physical stiffness")
	check(front.front_roll_fraction > baseline.front_roll_fraction,"Stiffer front bar increases front roll share")
	check(front.corner_k == baseline.corner_k and front.corner_c == baseline.corner_c,"Bars do not retune wheel springs/dampers")
	rates.set_icr2_setup([1,1.5],shocks,[0,0,0,0])
	check(rates.effective(p,800).front_roll_fraction < baseline.front_roll_fraction,"Stiffer rear bar decreases front roll share")
	rates.set_icr2_setup([.5,.5],shocks,[0,0,0,0])
	var soft: Dictionary = rates.effective(p,800)
	check(soft.bars.is_equal_approx(baseline.bars*.75),"50% controls give 75% physical stiffness: half the previous reduction")
	check(soft.roll_k < baseline.roll_k and soft.heave_k == baseline.heave_k and soft.pitch_k == baseline.pitch_k,"Softening both bars reduces roll stiffness without changing heave/pitch")
	check(rates.forces(PackedFloat64Array([.01,.01,.01,.01]),zeros,p,800) == pure_heave,"Bars exert no force during equal-wheel heave")
	rates.set_icr2_setup([0,0],shocks,[0,0,0,0])
	var beyond_controls: Dictionary = rates.effective(p,800)
	check(beyond_controls.bars.is_equal_approx(baseline.bars*.5),"Raw solver settings also use half sensitivity around reference")
	var altered := shocks.duplicate()
	altered[0] = 0.0
	rates.set_icr2_setup([1,1],altered,[0,0,0,0])
	var softer: Dictionary = rates.effective(p,800)
	check(softer.corner_k[0] < baseline.corner_k[0] and softer.corner_c[0] < baseline.corner_c[0],"Softer shock reduces that corner's stiffness and damping")
	for i in range(1,4): check(softer.corner_k[i] == baseline.corner_k[i] and softer.corner_c[i] == baseline.corner_c[i],"Corner adjustment stays local")
	check(softer.bars == baseline.bars and softer.bar_c == baseline.bar_c,"Shock adjustment does not retune either bar")
	p.front_roll_stiffness_fraction = .65
	check(rates.effective(p,800).bars == softer.bars,"Legacy comparison balance cannot alter independent bars")
	p.front_roll_stiffness_fraction = .5
	check(not rates.set_icr2_setup([3,1],shocks,zeros) and not rates.set_icr2_setup([1,1],[0,1],zeros) and not rates.set_icr2_setup([1,1],shocks,[NAN,0,0,0]),"Reject malformed or out-of-range setup atomically")
	check(rates.shock_settings[0] == 0,"Rejected setup leaves accepted setup intact")
	# Exercise the actual tyre path, including the friction envelope diagnostics.
	var sim = Model.new()
	sim.configure(p.duplicate(true))
	sim.suspension.configure_indy(PROFILE)
	sim.suspension.begin_frame(PackedFloat64Array([.16,.16,.16,.16]),zeros,PackedByteArray([1,1,1,1]))
	var tyre_rates = sim.suspension.rate_model
	tyre_rates.set_icr2_setup([1,1],shocks,zeros)
	sim.wheel_loads.fill(4000)
	for i in range(4):
		for slip_angle in [-.1,0,.1]:
			var neutral: Vector2 = sim._wheel_force(i,.05,slip_angle,90000,1)
			check(neutral.is_equal_approx(.5*sim._tyre(8000,.05,slip_angle,90000,1,i)),"Zero camber exactly retains accepted tyre curve")
	tyre_rates.set_icr2_setup([1,1],shocks,[2,-2,2,-2])
	sim._wheel_force(1,0,-.08,90000,1)
	var helpful: float = sim.wheel_peaks[1]
	check(sim.wheel_camber_grip[1] > 1,"Right negative camber helps a left turn")
	sim._wheel_force(1,0,.08,90000,1)
	check(sim.wheel_peaks[1] < helpful and sim.wheel_camber_grip[1] < 1,"Same wheel camber hurts the opposite turn")
	check(tyre_rates.camber_grip_scale(0,-.08) == tyre_rates.camber_grip_scale(1,-.08),"Oval positive-left/negative-right camber leans both tyres into the turn")
	tyre_rates.set_icr2_setup([1,1],shocks,[-2,-2,-2,-2])
	check(tyre_rates.camber_grip_scale(0,.08) == tyre_rates.camber_grip_scale(1,-.08),"Equal negative cambers mirror across corner direction")
	check(tyre_rates.camber_grip_scale(0,0) < 1,"Camber trades straight-line contact-patch grip")
	for camber in [-5.0,0.0,5.0]:
		tyre_rates.set_icr2_setup([1,1],shocks,[camber,camber,camber,camber])
		for i in range(4):
			for angle in [-.5,0,.5]:
				var force: Vector2 = sim._wheel_force(i,.4,angle,90000,1)
				check(force.is_finite() and force.length() <= sim.wheel_peaks[i]+.001,"Camber preserves combined-slip force limit")
				check(sim.wheel_camber_grip[i] >= .75 and sim.wheel_camber_grip[i] <= 1.03,"Camber effect bounded")
	sim.wheel_loads.fill(0)
	check(sim._wheel_force(0,.1,.1,90000,1) == Vector2.ZERO,"Camber cannot generate force without contact load")
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("ICR2 SETUP PHYSICS PASSED: baseline migration, independent half-sensitivity bars, local shocks, camber signs and force limits.")
	quit(0 if failures.is_empty() else 1)
