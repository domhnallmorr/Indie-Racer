extends "res://game/vehicle/body_suspension.gd"
## Sprung-body heave/roll/pitch with unilateral road contacts. No unsprung mass.
## Explicit corner wheel rates, axle heave springs and local anti-roll bars.
var rate_model = preload("res://game/vehicle/suspension_rates.gd").new()
var wheel_travel_enabled := false
var sampled := false
var initialized := false
var ride_height_m := .16
var heave_stiffness_n_m := 400000.0
var pitch_stiffness_scale := 1.0
var roll_stiffness_scale := 1.0
var bump_travel_m := .08
var rebound_travel_m := .08
var bump_stop_stiffness_n_m := 1000000.0
var heave_velocity_mps := 0.0
var heave_delta_m := 0.0
var sample_time_s := 0.0
var road_roll_rate := 0.0
var road_pitch_rate := 0.0
var gaps := PackedFloat64Array([0.0,0.0,0.0,0.0])
var road_velocity := PackedFloat64Array([0.0,0.0,0.0,0.0])
var road_present := PackedByteArray([0,0,0,0])
var compression := PackedFloat64Array([0.0,0.0,0.0,0.0])
var compression_rate := PackedFloat64Array([0.0,0.0,0.0,0.0])
var loads := PackedFloat64Array([0.0,0.0,0.0,0.0])
var bump_stop_loads := PackedFloat64Array([0.0,0.0,0.0,0.0])
var contact := PackedByteArray([0,0,0,0])

func reset() -> void:
	super.reset()
	sampled = false
	initialized = false
	heave_velocity_mps = 0.0
	heave_delta_m = 0.0
	sample_time_s = 0.0
	road_roll_rate = 0.0
	road_pitch_rate = 0.0
	compression.fill(0.0)
	compression_rate.fill(0.0)
	loads.fill(0.0)
	bump_stop_loads.fill(0.0)
	contact.fill(0)

func configure_indy(path: String) -> bool:
	if not super.configure_indy(path):
		return false
	var cfg := ConfigFile.new()
	cfg.load(path)
	for key in ["ride_height_m","heave_stiffness_n_m","pitch_stiffness_scale","roll_stiffness_scale","bump_travel_m","rebound_travel_m","bump_stop_stiffness_n_m"]:
		var value = cfg.get_value("travel",key,null)
		if not (value is float or value is int) or not is_finite(float(value)) or value <= 0:
			enabled = false
			return false
		set(key,float(value))
	if bump_travel_m >= ride_height_m:
		enabled = false
		return false
	if not rate_model.configure(cfg):
		enabled = false
		return false
	wheel_travel_enabled = true
	profile_id = "indy_icr2_setup_suspension_v9"
	return true

func travel_active() -> bool:
	return enabled and wheel_travel_enabled and sampled

func begin_frame(corner_gaps: PackedFloat64Array, corner_velocity: PackedFloat64Array, present: PackedByteArray) -> void:
	gaps = corner_gaps.duplicate()
	road_velocity = corner_velocity.duplicate()
	road_present = present.duplicate()
	heave_delta_m = 0.0
	sample_time_s = 0.0
	sampled = true

func has_support() -> bool:
	for i in range(4):
		if road_present[i] and gaps[i] <= ride_height_m+rebound_travel_m:
			return true
	return false

func advance_travel(dt: float, mass: float, p: Dictionary, normal_gravity: float,
		support_accel: float, front_aero: float, rear_aero: float,
		roll_input: float, pitch_input: float) -> void:
	var f: float = p.front_weight_fraction
	var a: float = p.wheelbase_m*(1.0-f)
	var b: float = p.wheelbase_m*f
	var xs := PackedFloat64Array([a,a,-b,-b])
	var ys := PackedFloat64Array([p.front_track_m*.5,-p.front_track_m*.5,p.rear_track_m*.5,-p.rear_track_m*.5])
	var weights := PackedFloat64Array([f*.5,f*.5,(1.0-f)*.5,(1.0-f)*.5])
	var ir: float = roll_inertia_kgm2*roll_stiffness_scale*mass/p.mass_kg
	var ip: float = pitch_inertia_kgm2*mass/p.mass_kg
	var reachable := PackedByteArray([0,0,0,0])
	for i in range(4):
		var road_compression: float = ride_height_m-gaps[i]+road_velocity[i]*sample_time_s-heave_delta_m-xs[i]*pitch-ys[i]*roll
		reachable[i] = int(road_present[i] and road_compression >= -rebound_travel_m)
		# Once the wheel reaches its droop stop, lower or missing terrain cannot
		# stretch the spring/anti-roll network further. Feeding that unreachable
		# height into the coupled springs creates large forces at the other wheels.
		compression[i] = road_compression if reachable[i] else -rebound_travel_m
		# Changing road coordinates rotates both the gap and relative body angle.
		# Those frame-rate terms cancel in physical spring travel. Road-point
		# velocity already carries the bump input; adding frame rate again
		# creates a second damper impulse and disturbs axle balance.
		compression_rate[i] = road_velocity[i]-heave_velocity_mps-xs[i]*pitch_rate-ys[i]*roll_rate if reachable[i] else 0.0
	var elastic := rate_model.forces(compression,compression_rate,p,mass)
	var total := 0.0
	var roll_support := 0.0
	var pitch_support := 0.0
	for i in range(4):
		var spring: float = mass*normal_gravity*weights[i]+elastic[i]
		bump_stop_loads[i] = bump_stop_stiffness_n_m*maxf(0.0,compression[i]-bump_travel_m)
		# A wheel beyond droop or with no road cannot exert force. A damper
		# cannot pull the road upwards; all delivered normal loads are unilateral.
		contact[i] = int(reachable[i] and spring+bump_stop_loads[i] > 0)
		loads[i] = maxf(0.0,spring+bump_stop_loads[i]) if contact[i] else 0.0
		if not contact[i]: bump_stop_loads[i] = 0.0
		total += loads[i]
		roll_support += loads[i]*ys[i]
		pitch_support += loads[i]*xs[i]
	heave_velocity_mps += (total-mass*support_accel-front_aero-rear_aero)/mass*dt
	heave_delta_m += heave_velocity_mps*dt
	roll_rate += (roll_input+roll_support)/ir*dt
	# Aero axle loading is an external pitch moment, so the spring reaction
	# reproduces authored front/rear downforce distribution at equilibrium.
	pitch_rate += (pitch_input+pitch_support-front_aero*a+rear_aero*b)/ip*dt
	roll += roll_rate*dt
	pitch += pitch_rate*dt
	roll_reaction_nm = -roll_support
	pitch_reaction_nm = -pitch_support+front_aero*a-rear_aero*b
	sample_time_s += dt

func metadata() -> Dictionary:
	var result := super.metadata()
	result.merge({"wheel_travel_enabled":wheel_travel_enabled,"ride_height_m":ride_height_m,
		"heave_stiffness_n_m":rate_model.cached.get("heave_k",0.0),"bump_travel_m":bump_travel_m,
		"travel_pitch_stiffness_nm_rad":rate_model.cached.get("pitch_k",0.0),
		"travel_roll_stiffness_nm_rad":rate_model.cached.get("roll_k",0.0),
		"travel_roll_inertia_kgm2":roll_inertia_kgm2*roll_stiffness_scale,
		"rebound_travel_m":rebound_travel_m,"bump_stop_stiffness_n_m":bump_stop_stiffness_n_m,
		"unsprung_mass_modelled":false,"road_aligned_collision_backstop":enabled and wheel_travel_enabled})
	result.merge({"road_frame_sampling":"four_contact_height_fit","parent_yaw_transport":true,
		"damper_frame_rotation_counted":false,"banking_load_model":"road_normal_motion",
		"spring_network":rate_model.metadata(),"travel_rate_source":"wheel_springs_and_heave_elements"})
	return result
