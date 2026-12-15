extends RefCounted
## Strict loading: missing/nonphysical values stop player physics rather than use silent defaults.
var values: Dictionary = {}
var errors: Array[String] = []
const ASSIST_STRENGTHS = ["assistance_strength","steering_assistance","stability_assistance","traction_control","anti_lock_brakes"]
# Older components use their original torque and aerodynamic loads.
const OPTIONAL_DEFAULTS := {"full_throttle_multiplier":1.0,"downforce_multiplier":1.0}
const NUMERIC = {
	"assists": ["assistance_strength","steering_assistance","stability_assistance","traction_control","anti_lock_brakes","steering_response_s","corner_grip_fraction","yaw_stability_rate_s","sideslip_damping_rate_s","traction_slip_limit","braking_slip_limit"],
	"chassis": ["mass_kg","fuel_capacity_gal","fuel_density_kg_l","fuel_range_laps","fuel_reference_lap_m","wheelbase_m","front_weight_fraction","cg_height_m","front_track_m","rear_track_m","front_roll_stiffness_fraction","roll_transfer_response_s","yaw_inertia_kgm2","brake_force_n","front_brake_bias","steering_lock_deg","high_speed_lock_deg","steering_reduction_speed_mps","steering_rate_deg_s","surface_step_m"],
	"tires": ["front_radius_m","rear_radius_m","front_cornering_stiffness_n_rad","rear_cornering_stiffness_n_rad","longitudinal_stiffness_n","reference_load_n","load_stiffness_exponent","friction_coefficient","sliding_grip_fraction","post_peak_falloff","rear_lateral_falloff_scale","grass_grip_multiplier","rolling_resistance","front_axle_inertia_kgm2","rear_axle_inertia_kgm2","slip_reference_speed_mps"],
	"engine": ["idle_rpm","redline_rpm","inertia_kgm2","throttle_rate_s","throttle_release_rate_s","idle_control_gain","idle_control_max_nm","full_throttle_multiplier"],
	"gearbox": ["reverse_ratio","final_drive","efficiency","shift_time_s","automatic_upshift_rpm","automatic_downshift_rpm","launch_rpm","clutch_capacity_nm","clutch_stiffness_nm_s","clutch_engagement_rate_s","direction_change_max_mps","reverse_limit_kph"],
	"aero": ["air_density_kg_m3","front_wing_deg","rear_wing_deg","coefficient_area_scale","downforce_multiplier"]
}

func load_directory(directory: String) -> bool:
	var files := {}
	for section in NUMERIC:
		files[section] = directory.path_join(section+".cfg")
	return load_components(files)

func load_components(files: Dictionary) -> bool:
	values.clear()
	errors.clear()
	for section in NUMERIC:
		var config := ConfigFile.new()
		var path: String = files.get(section, "")
		if config.load(path) != OK:
			errors.append("Cannot read "+path)
			continue
		if config.get_value("meta","schema_version",0) != 1:
			errors.append("Unsupported schema in "+path)
		for key in NUMERIC[section]:
			var value = config.get_value(section,key,OPTIONAL_DEFAULTS.get(key))
			if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0:
				errors.append("Invalid/missing "+section+"."+key)
			else:
				values[key] = float(value)
		if section == "engine":
			values["torque_curve"] = config.get_value(section,"torque_curve",[])
		if section == "gearbox":
			values["forward_ratios"] = config.get_value(section,"forward_ratios",[])
		if section == "aero":
			values["body_package"] = config.get_value(section,"body_package","")
			if values.body_package not in ["road","speedway"]:
				errors.append("Aero body_package must be road or speedway")
	if not errors.is_empty():
		return false
	for key in ["front_wing_deg","rear_wing_deg"]:
		if values[key] < 3.0 or values[key] > 18.0:
			errors.append(key+" must be between 3 and 18 degrees")
	preload("res://game/vehicle/aero_model.gd").apply(values,values.body_package,values.front_wing_deg,values.rear_wing_deg)
	for key in values:
		if values[key] is float and values[key] == 0 and key not in ASSIST_STRENGTHS and key not in ["cg_height_m","front_roll_stiffness_fraction","surface_step_m","drag_area_m2","downforce_area_m2","rolling_resistance"]:
			errors.append(key+" must be positive")
	for key in ["front_weight_fraction","front_brake_bias","front_downforce_fraction","efficiency"]:
		if values[key] <= 0 or values[key] >= 1:
			errors.append(key+" must be between 0 and 1")
	for key in ASSIST_STRENGTHS:
		if values[key] > 1:
			errors.append(key+" must be between 0 and 1")
	if values.front_roll_stiffness_fraction > 1:
		errors.append("Roll stiffness fraction must be <=1")
	if values.sliding_grip_fraction > 1:
		errors.append("sliding_grip_fraction must be <=1")
	if values.corner_grip_fraction > 1 or values.traction_slip_limit >= 1 or values.braking_slip_limit >= 1:
		errors.append("Assistance strength/grip fraction must be <=1; slip limits must be <1")
	var ratios = values.forward_ratios
	if not ratios is Array or ratios.size() != 6:
		errors.append("Exactly six forward ratios required")
	else:
		var previous := INF
		for ratio in ratios:
			if not (ratio is float or ratio is int) or not is_finite(float(ratio)) or ratio <= 0 or ratio >= previous:
				errors.append("Ratios must be positive, finite and decreasing")
				break
			previous = ratio
	var curve = values.torque_curve
	if not curve is Array or curve.size() < 2:
		errors.append("Torque curve requires at least two rows")
	else:
		var previous := -1.0
		for row in curve:
			if not row is Vector3 or not row.is_finite() or row.x <= previous or row.y > 0 or row.z < 0:
				errors.append("Torque rows require increasing RPM, nonpositive coast, nonnegative full torque")
				break
			previous = row.x
		if curve[0] is Vector3 and curve[-1] is Vector3 and (curve[0].x > values.idle_rpm or curve[-1].x < values.redline_rpm):
			errors.append("Torque curve must cover idle through redline")
	if not (values.idle_rpm < values.launch_rpm and values.launch_rpm < values.automatic_downshift_rpm and values.automatic_downshift_rpm < values.automatic_upshift_rpm and values.automatic_upshift_rpm < values.redline_rpm):
		errors.append("RPM thresholds must increase: idle, launch, downshift, upshift, redline")
	if values.surface_step_m > .2 or values.high_speed_lock_deg > values.steering_lock_deg or values.steering_lock_deg >= 60:
		errors.append("Invalid step height or steering limits")
	# Prepare the effective curve once, before the model interpolates throttle.
	if errors.is_empty():
		for i in range(curve.size()):
			curve[i].z *= values.full_throttle_multiplier
	return errors.is_empty()
