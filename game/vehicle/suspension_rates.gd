extends RefCounted
## Linear spring network. Motion ratio = spring movement / wheel movement.
## Axle heave springs act on axle mean travel; bars act on axle difference.
var spring_rates := PackedFloat64Array()
var motion_ratios := PackedFloat64Array()
var damper_rates := PackedFloat64Array()
var axle_heave_rates := PackedFloat64Array()
var axle_heave_damping := PackedFloat64Array()
var central_heave_rate := 0.0
var central_heave_damping := 0.0
var bar_rates := PackedFloat64Array()
var bar_damping := PackedFloat64Array()
var bump_damping_scale := 1.0
var rebound_damping_scale := 1.0
var independent_bars := false
var bar_reference_front_fraction := .5
var bar_scales := PackedFloat64Array([1.0,1.0])
const BAR_SETUP_MIN := .5
const BAR_SETUP_MAX := 1.5
const BAR_SETUP_STEP := .05
const BAR_ADJUSTMENT_GAIN := .5
var reference_shocks := PackedFloat64Array([85.0,70.0,75.0,65.0])
var shock_settings := reference_shocks.duplicate()
var camber_deg := PackedFloat64Array([0.0,0.0,0.0,0.0])
# Provisional static contact-patch model, not decoded ICR2 coefficients.
const CAMBER_TARGET_DEG := 2.0
const CAMBER_SLIP_SCALE_RAD := PI/60.0
const CAMBER_LOSS_PER_DEG2 := .006
var cached: Dictionary = {}
var cached_mass := -1.0
var cached_balance := -1.0
var cached_geometry := Vector4.ZERO
var cached_reference_mass := -1.0

func configure(cfg: ConfigFile) -> bool:
	for entry in [["spring_rates_n_m",4],["motion_ratios",4],["damper_rates_ns_m",4],
			["axle_heave_rates_n_m",2],["axle_heave_damping_ns_m",2],
			["bar_rates_nm_rad",2],["bar_damping_nms_rad",2]]:
		var values = cfg.get_value("wheel_rates",entry[0],null)
		if not (values is Array) or values.size() != entry[1]: return false
		for value in values:
			if not (value is float or value is int) or not is_finite(float(value)) or value < 0: return false
			if entry[0] in ["spring_rates_n_m","motion_ratios"] and value == 0: return false
		set({"spring_rates_n_m":"spring_rates","motion_ratios":"motion_ratios",
			"damper_rates_ns_m":"damper_rates","axle_heave_rates_n_m":"axle_heave_rates",
			"axle_heave_damping_ns_m":"axle_heave_damping","bar_rates_nm_rad":"bar_rates",
			"bar_damping_nms_rad":"bar_damping"}[entry[0]],PackedFloat64Array(values))
	for key in ["central_heave_rate","central_heave_damping"]:
		var value = cfg.get_value("wheel_rates",key,null)
		if not (value is float or value is int) or not is_finite(float(value)) or value < 0: return false
		set(key,float(value))
	var bump = cfg.get_value("wheel_rates","bump_damping_scale",1.0)
	var rebound = cfg.get_value("wheel_rates","rebound_damping_scale",1.0)
	if not valid_damping_scale(bump) or not valid_damping_scale(rebound): return false
	set_damping_scales(float(bump),float(rebound))
	reference_shocks = PackedFloat64Array()
	for corner in ["fl","fr","rl","rr"]:
		reference_shocks.append(float(cfg.get_value("icr2",corner+"_shock",50.0)))
	shock_settings = reference_shocks.duplicate()
	camber_deg.fill(0.0)
	bar_scales.fill(1.0)
	independent_bars = false
	bar_reference_front_fraction = .5
	invalidate()
	return true

static func valid_values(values: Variant, count: int, low: float, high: float) -> bool:
	if not (values is Array or values is PackedFloat64Array) or values.size() != count: return false
	for value in values:
		if not (value is float or value is int) or not is_finite(float(value)) or value < low or value > high: return false
	return true

static func valid_icr2_setup(bars: Variant, shocks: Variant, cambers: Variant) -> bool:
	return valid_values(bars,2,0,2) and valid_values(shocks,4,0,100) and valid_values(cambers,4,-5,5)

static func normalize_saved_bars(values: Variant) -> PackedFloat64Array:
	# Migrate the previous 0-200% and 1% saves onto the new adjuster positions.
	if not valid_values(values,2,0,2): return PackedFloat64Array([1.0,1.0])
	var result := PackedFloat64Array()
	for value in values:
		result.append(clampf(snappedf(float(value),BAR_SETUP_STEP),BAR_SETUP_MIN,BAR_SETUP_MAX))
	return result

static func valid_bar_settings(values: Variant) -> bool:
	if not valid_values(values,2,BAR_SETUP_MIN,BAR_SETUP_MAX): return false
	for value in values:
		if not is_equal_approx(float(value),snappedf(float(value),BAR_SETUP_STEP)): return false
	return true

func set_icr2_setup(bars: Variant, shocks: Variant, cambers: Variant, reference_front: float = -1.0) -> bool:
	if not valid_icr2_setup(bars,shocks,cambers): return false
	if reference_front != -1.0 and (not is_finite(reference_front) or reference_front < .35 or reference_front > .65): return false
	if reference_front != -1.0: bar_reference_front_fraction = reference_front
	bar_scales = PackedFloat64Array(bars)
	shock_settings = PackedFloat64Array(shocks)
	camber_deg = PackedFloat64Array(cambers)
	independent_bars = true
	invalidate()
	return true

func shock_scale(index: int) -> float:
	# Recovered dimensionless shock mapping, normalized at each accepted corner.
	# Applying it to both K and C is our compact compliance model, not a claim
	# that the executable exposes independently measured spring/damper rates.
	return (2047.0+floor(shock_settings[index]*2048.0/100.0))/(2047.0+floor(reference_shocks[index]*2048.0/100.0))

func camber_grip_scale(index: int, slip_angle: float) -> float:
	if camber_deg[index] == 0.0: return 1.0
	# Positive camber tilts the wheel top outward. Convert to leftward lean.
	# Slip angle is positive for a tyre requesting rightward lateral force.
	var lean: float = camber_deg[index]*(1.0 if index%2 == 0 else -1.0)
	var target := -CAMBER_TARGET_DEG*tanh(slip_angle/CAMBER_SLIP_SCALE_RAD)
	# Normalized so zero setup camber exactly preserves the existing tyre curve.
	# A directional benefit competes with the quadratic excessive-tilt penalty.
	return clampf(1.0+CAMBER_LOSS_PER_DEG2*(2.0*target*lean-lean*lean),.75,1.03)

static func valid_damping_scale(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= .25 and value <= 2.0

func set_damping_scales(bump: float, rebound: float) -> bool:
	if not valid_damping_scale(bump) or not valid_damping_scale(rebound): return false
	bump_damping_scale = bump
	rebound_damping_scale = rebound
	return true

func damper_force(coefficient: float, compression_speed: float) -> float:
	# Positive spring travel velocity is compression; negative is extension.
	# The force is continuous through zero and always dissipates energy.
	return coefficient*compression_speed*(bump_damping_scale if compression_speed >= 0 else rebound_damping_scale)

func invalidate() -> void:
	cached.clear()

func effective(p: Dictionary, mass: float) -> Dictionary:
	var geometry := Vector4(p.wheelbase_m,p.front_weight_fraction,p.front_track_m,p.rear_track_m)
	if not cached.is_empty() and mass == cached_mass and p.front_roll_stiffness_fraction == cached_balance and geometry == cached_geometry and p.mass_kg == cached_reference_mass:
		return cached
	var k := PackedFloat64Array()
	var c := PackedFloat64Array()
	var damping_scale := sqrt(mass/p.mass_kg)
	for i in range(4):
		k.append(spring_rates[i]*motion_ratios[i]*motion_ratios[i])
		c.append(damper_rates[i]*motion_ratios[i]*motion_ratios[i]*damping_scale)
	var tracks := Vector2(p.front_track_m,p.rear_track_m)
	var corner_roll := Vector2((k[0]+k[1])*tracks.x*tracks.x*.25,(k[2]+k[3])*tracks.y*tracks.y*.25)
	var corner_roll_c := Vector2((c[0]+c[1])*tracks.x*tracks.x*.25,(c[2]+c[3])*tracks.y*tracks.y*.25)
	var total_roll := corner_roll.x+corner_roll.y+bar_rates[0]+bar_rates[1]
	var total_roll_c := corner_roll_c.x+corner_roll_c.y+(bar_damping[0]+bar_damping[1])*damping_scale
	# The existing balance control requests TOTAL axle roll stiffness. Only bars
	# change. Passive bars cannot subtract the roll stiffness of corner springs.
	var reference_fraction: float = bar_reference_front_fraction if independent_bars else p.front_roll_stiffness_fraction
	var front_roll := clampf(total_roll*reference_fraction,corner_roll.x,total_roll-corner_roll.y)
	var fraction := front_roll/total_roll
	var front_roll_c := clampf(total_roll_c*fraction,corner_roll_c.x,total_roll_c-corner_roll_c.y)
	var bars := Vector2(front_roll-corner_roll.x,total_roll-front_roll-corner_roll.y)
	var bar_c := Vector2(front_roll_c-corner_roll_c.x,total_roll_c-front_roll_c-corner_roll_c.y)
	if independent_bars:
		# The old roll split defines the reference tune only. It uses the nominal
		# corner rates above, so a shock adjustment cannot quietly retune a bar.
		# Halve adjustment sensitivity around the unchanged 100% reference.
		var physical_scales := Vector2(1.0+(bar_scales[0]-1.0)*BAR_ADJUSTMENT_GAIN,1.0+(bar_scales[1]-1.0)*BAR_ADJUSTMENT_GAIN)
		bars *= physical_scales
		# Existing dissipative roll channels follow sqrt(actual K).
		bar_c *= Vector2(sqrt(physical_scales.x),sqrt(physical_scales.y))
		for i in range(4):
			k[i] *= shock_scale(i)
			c[i] *= shock_scale(i)
		front_roll = (k[0]+k[1])*tracks.x*tracks.x*.25+bars.x
		total_roll = front_roll+(k[2]+k[3])*tracks.y*tracks.y*.25+bars.y
		fraction = front_roll/total_roll
	var a: float = p.wheelbase_m*(1-p.front_weight_fraction)
	var b: float = p.wheelbase_m*p.front_weight_fraction
	var centre_x: float = p.front_weight_fraction*a-(1-p.front_weight_fraction)*b
	cached = {"corner_k":k,"corner_c":c,"bars":bars,"bar_c":bar_c,
		"axle_c":Vector2(axle_heave_damping[0],axle_heave_damping[1])*damping_scale,
		"central_c":central_heave_damping*damping_scale,
		"heave_k":k[0]+k[1]+k[2]+k[3]+axle_heave_rates[0]+axle_heave_rates[1]+central_heave_rate,
		"pitch_k":(k[0]+k[1]+axle_heave_rates[0])*a*a+(k[2]+k[3]+axle_heave_rates[1])*b*b+central_heave_rate*centre_x*centre_x,
		"roll_k":total_roll,"front_roll_fraction":fraction}
	cached_mass = mass
	cached_balance = p.front_roll_stiffness_fraction
	cached_geometry = geometry
	cached_reference_mass = p.mass_kg
	return cached

func forces(travel: PackedFloat64Array, speed: PackedFloat64Array, p: Dictionary, mass: float) -> PackedFloat64Array:
	var rates := effective(p,mass)
	var mean_front := .5*(travel[0]+travel[1])
	var mean_rear := .5*(travel[2]+travel[3])
	var speed_front := .5*(speed[0]+speed[1])
	var speed_rear := .5*(speed[2]+speed[3])
	var f: float = p.front_weight_fraction
	var centre: float = central_heave_rate*(f*mean_front+(1-f)*mean_rear)+damper_force(rates.central_c,f*speed_front+(1-f)*speed_rear)
	var result := PackedFloat64Array()
	for i in range(4):
		var axle: int = i >> 1
		var track: float = p.front_track_m if axle == 0 else p.rear_track_m
		var left := axle*2
		var bar: float = (rates.bars[axle]*(travel[left]-travel[left+1])+rates.bar_c[axle]*(speed[left]-speed[left+1]))/(track*track)
		var axle_force: float = axle_heave_rates[axle]*(mean_front if axle == 0 else mean_rear)+damper_force(rates.axle_c[axle],speed_front if axle == 0 else speed_rear)
		result.append(rates.corner_k[i]*travel[i]+damper_force(rates.corner_c[i],speed[i])+axle_force*.5+centre*(f if axle == 0 else 1-f)*.5+bar*(1 if i%2 == 0 else -1))
	return result

func metadata() -> Dictionary:
	var derived := cached.duplicate(true)
	for key in derived:
		if derived[key] is Vector2:
			derived[key] = [derived[key].x,derived[key].y]
	return {"spring_rates_n_m_fl_fr_rl_rr":spring_rates,"motion_ratios_fl_fr_rl_rr":motion_ratios,
		"damper_rates_ns_m_fl_fr_rl_rr":damper_rates,"axle_heave_rates_n_m":axle_heave_rates,
		"axle_heave_damping_ns_m":axle_heave_damping,"central_heave_rate_n_m":central_heave_rate,
		"central_heave_damping_ns_m":central_heave_damping,"reference_bar_rates_nm_rad":bar_rates,
		"reference_bar_damping_nms_rad":bar_damping,"effective_rates":derived,
		"motion_ratio_definition":"spring_travel_over_wheel_travel","damper_mass_compensation":true,
		"bump_damping_scale":bump_damping_scale,"rebound_damping_scale":rebound_damping_scale,
		"damper_curve":"directional_linear","bar_damping_directional":false,
		"independent_bars":independent_bars,"bar_scales_front_rear":bar_scales,
		"bar_adjustment_gain":BAR_ADJUSTMENT_GAIN,
		"bar_reference_front_fraction":bar_reference_front_fraction,
		"shock_settings_fl_fr_rl_rr":shock_settings,"reference_shocks_fl_fr_rl_rr":reference_shocks,
		"camber_deg_fl_fr_rl_rr":camber_deg,"camber_model":"static_directional_grip_v1",
		"camber_target_deg":CAMBER_TARGET_DEG,"camber_slip_scale_rad":CAMBER_SLIP_SCALE_RAD,
		"camber_loss_per_deg2":CAMBER_LOSS_PER_DEG2,"icr2_camber_equation_verified":false}
