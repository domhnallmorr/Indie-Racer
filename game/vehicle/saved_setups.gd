extends RefCounted
## Named, complete player setups, scoped to the track session file.
const PATH := "user://saved_car_setups.cfg"
const Gearing = preload("res://game/vehicle/gearing_setup.gd")
const Rates = preload("res://game/vehicle/suspension_rates.gd")

static func capture(car: Node) -> Dictionary:
	var p: Dictionary = car.sim.p
	var suspension = car.sim.suspension
	var rates = suspension.rate_model
	return {"version":1, "body_package":p.body_package,
		"front_wing_deg":p.front_wing_deg, "rear_wing_deg":p.rear_wing_deg,
		"final_drive":p.final_drive, "forward_ratios":Array(p.forward_ratios),
		"front_roll_stiffness_fraction":p.front_roll_stiffness_fraction,
		"dynamic_roll_pitch":suspension.enabled, "wheel_travel":suspension.wheel_travel_enabled,
		"bump_damping_scale":rates.bump_damping_scale, "rebound_damping_scale":rates.rebound_damping_scale,
		"bar_scales_front_rear":Array(rates.bar_scales),
		"bar_reference_front_fraction":rates.bar_reference_front_fraction,
		"shock_settings_fl_fr_rl_rr":Array(rates.shock_settings),
		"camber_deg_fl_fr_rl_rr":Array(rates.camber_deg),
		"fuel_gal":car.player_state.selected_fuel_gal}

static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= low and value <= high

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.get("version") != 1: return false
	if data.get("body_package") not in ["speedway","road"]: return false
	for key in ["front_wing_deg","rear_wing_deg"]:
		if not _number(data.get(key),3,18): return false
	for key in ["front_roll_stiffness_fraction","bar_reference_front_fraction"]:
		if not _number(data.get(key),.35,.65): return false
	for key in ["dynamic_roll_pitch","wheel_travel"]:
		if not data.get(key) is bool: return false
	return Gearing.valid(data.get("final_drive"),data.get("forward_ratios")) \
		and Rates.valid_damping_scale(data.get("bump_damping_scale")) \
		and Rates.valid_damping_scale(data.get("rebound_damping_scale")) \
		and Rates.valid_bar_settings(data.get("bar_scales_front_rear")) \
		and Rates.valid_values(data.get("shock_settings_fl_fr_rl_rr"),4,0,100) \
		and Rates.valid_values(data.get("camber_deg_fl_fr_rl_rr"),4,-5,5) \
		and _number(data.get("fuel_gal"),0,35)

static func names(track: String) -> PackedStringArray:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK or not cfg.has_section(track): return []
	var result := cfg.get_section_keys(track)
	result.sort()
	return result

static func read(track: String, title: String) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK: return {}
	var data = cfg.get_value(track,title,{})
	return data if valid(data) else {}

static func save(track: String, title: String, data: Dictionary) -> Error:
	title = title.strip_edges()
	if track.is_empty() or title.is_empty() or title.length() > 64 or not valid(data): return ERR_INVALID_PARAMETER
	var cfg := ConfigFile.new()
	var error := cfg.load(PATH)
	if error != OK and error != ERR_FILE_NOT_FOUND: return error
	cfg.set_value(track,title,data)
	return cfg.save(PATH)

static func apply(car: Node, data: Dictionary) -> Error:
	# Validate everything before changing any part of the car.
	if not valid(data): return ERR_INVALID_DATA
	var p: Dictionary = car.sim.p
	preload("res://game/vehicle/aero_model.gd").apply(p,data.body_package,data.front_wing_deg,data.rear_wing_deg)
	p.final_drive = float(data.final_drive)
	p.forward_ratios = data.forward_ratios.duplicate()
	p.front_roll_stiffness_fraction = float(data.front_roll_stiffness_fraction)
	var suspension = car.sim.suspension
	suspension.enabled = true if car.human_controlled else data.dynamic_roll_pitch
	suspension.wheel_travel_enabled = true if car.human_controlled else data.wheel_travel
	suspension.rate_model.set_damping_scales(data.bump_damping_scale,data.rebound_damping_scale)
	suspension.rate_model.set_icr2_setup(data.bar_scales_front_rear,data.shock_settings_fl_fr_rl_rr,data.camber_deg_fl_fr_rl_rr,data.bar_reference_front_fraction)
	suspension.rate_model.effective(p,car.sim.vehicle_mass_kg)
	var state = car.player_state
	state.selected_fuel_gal = clampf(data.fuel_gal,minf(state.FUEL_STEP_GAL,state.fuel_capacity_gal),state.fuel_capacity_gal)
	state.fuel_gal = state.selected_fuel_gal
	state.fuel_changed.emit()
	car.sim.reset()
	car._update_support_mode()
	return OK

static func load_in_pits(car: Node, track: String, title: String) -> Error:
	if not car.can_adjust_aero(): return ERR_UNAVAILABLE
	var data := read(track,title)
	if data.is_empty(): return ERR_INVALID_DATA
	# Preserve the existing per-track autosave behavior after loading a snapshot.
	var groups := {
		"user://aero_setups.cfg":["body_package","front_wing_deg","rear_wing_deg"],
		"user://gearing_setups.cfg":["final_drive","forward_ratios"],
		"user://mechanical_setups.cfg":["front_roll_stiffness_fraction","dynamic_roll_pitch","wheel_travel",
			"bump_damping_scale","rebound_damping_scale","bar_scales_front_rear","bar_reference_front_fraction",
			"shock_settings_fl_fr_rl_rr","camber_deg_fl_fr_rl_rr"]}
	var configs: Dictionary = {}
	var backups: Dictionary = {}
	for path in groups:
		var cfg := ConfigFile.new()
		var error := cfg.load(path)
		if error != OK and error != ERR_FILE_NOT_FOUND: return error
		backups[path] = cfg.encode_to_text()
		for key in groups[path]: cfg.set_value(track,key,data[key])
		configs[path] = cfg
	var written: Array = []
	for path in configs:
		var error: Error = configs[path].save(path)
		if error != OK:
			for previous in written:
				var backup := ConfigFile.new()
				backup.parse(backups[previous])
				backup.save(previous)
			return error
		written.append(path)
	return apply(car,data)
