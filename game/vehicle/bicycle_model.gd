extends RefCounted
## Dynamic single-track model. Body axes: u forward, v left, yaw positive left.
## Forces are integrated on the road plane. Collision/vertical support is external.
var p: Dictionary
var front_wing_integrity := 1.0
var suspension = preload("res://game/vehicle/travel_suspension.gd").new()
var vehicle_mass_kg := 0.0
var vehicle_yaw_inertia_kgm2 := 0.0
var u := 0.0
var v := 0.0
var yaw_rate := 0.0
var steer := 0.0
# Calibrated wheel input already describes an angle; only digital input needs slew.
var direct_steering := false
# Rear differential clutch coupling. Lock factors scale half the absolute
# input torque; preload adds a bounded friction torque between the rear wheels.
var rear_diff_drive_lock := .30
var rear_diff_coast_lock := .10
var rear_diff_preload_nm := 20.0
const MAX_REAR_DIFF_PRELOAD_NM := 200.0
var rear_left_omega := 0.0
var rear_right_omega := 0.0
var _independent_rear_active := false
var rear_diff_capacity_nm := 0.0
var rear_diff_drive_phase := false
var rear_coupling_torque_nm := 0.0
var rear_coupling_dissipation_j := 0.0
var front_left_omega := 0.0
var front_right_omega := 0.0
var _independent_front_active := false
var integration_steps := 0
var clutch_torque_min_nm := 0.0
var clutch_torque_max_nm := 0.0
var engine_opening := 0.0
# Effective input range for telemetry; no grip/yaw-dependent steering gain.
var assisted_steering_lock_deg := 0.0
var front_omega := 0.0
var rear_omega := 0.0
var engine_omega := 0.0
var engine_running := true
var throttle := 0.0
var gear := 1
var automatic := true
var shift_remaining := 0.0
var automatic_rev_match := false
var clutch := 0.0
var acceleration := 0.0
# Contact-force equivalent acceleration drives pitch load transfer. Aero drag
# and gravity act at the CG and must not be treated as contact-patch braking.
var load_transfer_acceleration := 0.0
var load_transfer_n := 0.0
var front_slip_angle := 0.0
var rear_slip_angle := 0.0
var front_slip_ratio := 0.0
var rear_slip_ratio := 0.0
var front_usage := 0.0
var rear_usage := 0.0
var front_load := 0.0
var rear_load := 0.0
# Load-resolved tyres, ordered FL, FR, RL, RR. Axle slips below are summaries.
# Effective wear metres accumulated over every integration substep.
# Slip work / static wheel load converts dissipated energy to equivalent metres.
const TYRE_SCRUB_WEAR_SCALE := 0.5
# Combined-slip demand is 1.0 at peak grip. Only post-peak scrub is amplified.
const TYRE_SLIDE_WEAR_GAIN := 8.0
const TYRE_SLIDE_WEAR_MAX := 9.0
# Most rolling wear is distance-based; load transfer adds a smaller contribution.
const TYRE_ROLLING_LOAD_SENSITIVITY := 0.25
var wheel_wear_distances := PackedFloat64Array([0.0,0.0,0.0,0.0])
var wheel_grip_scales := PackedFloat64Array([1.0,1.0,1.0,1.0])
var wheel_loads := PackedFloat64Array([0.0,0.0,0.0,0.0])
var wheel_peaks := PackedFloat64Array([0.0,0.0,0.0,0.0])
var wheel_usage := PackedFloat64Array([0.0,0.0,0.0,0.0])
var wheel_demand := PackedFloat64Array([0.0,0.0,0.0,0.0])
var wheel_camber_grip := PackedFloat64Array([1.0,1.0,1.0,1.0])
var wheel_slip_ratios := PackedFloat64Array([0.0,0.0,0.0,0.0])
var wheel_slip_angles := PackedFloat64Array([0.0,0.0,0.0,0.0])
var wheel_forces := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
var rear_track_yaw_moment_nm := 0.0
var rear_left_yaw_moment_nm := 0.0
var rear_right_yaw_moment_nm := 0.0
var lateral_contact_acceleration := 0.0
var front_lateral_transfer_n := 0.0
var rear_lateral_transfer_n := 0.0
var drag_n := 0.0
const Slipstream = preload("res://game/vehicle/slipstream.gd")
var slipstream_target := 0.0
var slipstream_strength := 0.0
var slipstream_drag_reduction := 0.0
var fuel_power_scale := 1.0
var dirty_air_target := 0.0
var dirty_air_strength := 0.0
var downforce_n := 0.0
var front_downforce_n := 0.0
var rear_downforce_n := 0.0
var airspeed_mps := 0.0
# Road-plane wind components, forward/left. Zero means still air.
var wind_body_mps := Vector2.ZERO
var wind_drag_only := false
# Normal components of world-up rotation of each road-plane basis vector.
# Set by the player from the contact normal; zero on a flat road.
var turn_normal_factors := Vector2.ZERO
var road_normal_acceleration := 0.0
var banking_load_n := 0.0
var heading_change := 0.0
const RPM_TO_RAD := TAU/60.0
const AUTO_REV_MATCH_RESPONSE_S := .04
const INTEGRATION_SCHEME := "bounded_euler_v1"
const MAX_INTEGRATION_STEP_S := .0005
# Provisional ICR2 static-weight normalization from the recorded Indy run.
# Apply to actual per-wheel load, never the doubled axle stiffness reference.
const TYRE_NATIVE_LOAD_UNITS_PER_N := .469078
const TYRE_ZERO_LOAD_EFFICIENCY := 64554.0
# Retain the provisional polynomial below this native load. Above it, continue
# peak force with its tangent power law: increasing force, decreasing mu, C1 join.
# Extrapolating the polynomial instead made absolute force fall, then rise again
# at its efficiency floor. The recovered binary is not an SI tyre calibration.
const TYRE_LOAD_CURVE_MODEL := "icr2_load_monotone_continuation_v2"
const TYRE_LOAD_TRANSITION_NATIVE := 4000.0
const TYRE_LOAD_TRANSITION_EFFICIENCY := 44890.0
const TYRE_HIGH_LOAD_EXPONENT := 17362.0/TYRE_LOAD_TRANSITION_EFFICIENCY

func tyre_load_curve_metadata() -> Dictionary:
	return {"model":TYRE_LOAD_CURVE_MODEL,"native_load_units_per_n":TYRE_NATIVE_LOAD_UNITS_PER_N,
		"front_load_factor":1.1,"zero_load_efficiency":TYRE_ZERO_LOAD_EFFICIENCY,
		"linear_coefficient":2.95,"quadratic_coefficient":.0004915,
		"transition_native_load":TYRE_LOAD_TRANSITION_NATIVE,"high_load_force_exponent":TYRE_HIGH_LOAD_EXPONENT,
		"normalization":"matched_static_weight_indy_recording","si_conversion_verified":false,
		"high_load_continuation":"value_and_slope_matched_power_law","measured_tyre_fit":false}

func configure(parameters: Dictionary) -> void:
	p = parameters
	vehicle_mass_kg = p.mass_kg
	vehicle_yaw_inertia_kgm2 = p.yaw_inertia_kgm2
	reset()

func set_vehicle_mass(total_mass_kg: float) -> void:
	vehicle_mass_kg = maxf(0.001,total_mass_kg)
	# Fuel is carried near the car's centre, so retain the authored inertia shape
	# while allowing the whole car to become easier to rotate as it burns off.
	vehicle_yaw_inertia_kgm2 = p.yaw_inertia_kgm2*vehicle_mass_kg/p.mass_kg

func reset() -> void:
	suspension.reset()
	u = 0
	v = 0
	yaw_rate = 0
	steer = 0
	direct_steering = false
	integration_steps = 0
	clutch_torque_min_nm = 0.0
	clutch_torque_max_nm = 0.0
	engine_opening = 0.0
	assisted_steering_lock_deg = p.steering_lock_deg
	front_omega = 0
	front_left_omega = 0
	front_right_omega = 0
	_independent_front_active = false
	rear_omega = 0
	rear_left_omega = 0
	rear_right_omega = 0
	_independent_rear_active = false
	rear_diff_capacity_nm = 0
	rear_diff_drive_phase = false
	rear_coupling_torque_nm = 0
	rear_coupling_dissipation_j = 0
	engine_omega = p.idle_rpm*RPM_TO_RAD if engine_running else 0.0
	throttle = 0
	gear = 1
	shift_remaining = 0
	automatic_rev_match = false
	clutch = 0
	acceleration = 0
	load_transfer_acceleration = 0
	load_transfer_n = 0
	lateral_contact_acceleration = 0
	front_lateral_transfer_n = 0
	rear_lateral_transfer_n = 0
	front_load = 0
	rear_load = 0
	wheel_wear_distances.fill(0.0)
	wheel_grip_scales.fill(1.0)
	wheel_loads.fill(0.0)
	wheel_camber_grip.fill(1.0)
	wheel_peaks.fill(0.0)
	wheel_usage.fill(0.0)
	wheel_demand.fill(0.0)
	wheel_slip_ratios.fill(0.0)
	wheel_slip_angles.fill(0.0)
	wheel_forces.fill(Vector2.ZERO)
	rear_track_yaw_moment_nm = 0.0
	rear_left_yaw_moment_nm = 0.0
	rear_right_yaw_moment_nm = 0.0
	heading_change = 0
	front_usage = 0
	rear_usage = 0
	drag_n = 0.0
	slipstream_target = 0.0
	slipstream_strength = 0.0
	slipstream_drag_reduction = 0.0
	dirty_air_target = 0.0
	dirty_air_strength = 0.0
	downforce_n = 0.0
	front_downforce_n = 0.0
	rear_downforce_n = 0.0
	airspeed_mps = 0.0
	banking_load_n = 0.0
	turn_normal_factors = Vector2.ZERO
	road_normal_acceleration = 0.0

func rpm() -> float:
	return engine_omega/RPM_TO_RAD

func handling_model_id() -> String:
	return "wheel_contacts_rear_differential_v1"

func rear_differential_active() -> bool:
	return true

func set_rear_differential(drive_lock: float, coast_lock: float, preload_nm: float) -> bool:
	if not is_finite(drive_lock) or not is_finite(coast_lock) or not is_finite(preload_nm):
		return false
	if drive_lock < 0 or drive_lock > 1 or coast_lock < 0 or coast_lock > 1 or preload_nm < 0 or preload_nm > MAX_REAR_DIFF_PRELOAD_NM:
		return false
	rear_diff_drive_lock = drive_lock
	rear_diff_coast_lock = coast_lock
	rear_diff_preload_nm = preload_nm
	return true

func _couple_rear_wheels(dt: float, drive_torque: float) -> void:
	# Drive/coast follows mechanical power, including reverse and engine braking.
	# Near zero speed, body motion/selected direction identifies the powered side.
	var direction := rear_omega
	if absf(direction) < .001: direction = u if absf(u) > .001 else (-1.0 if gear < 0 else 1.0)
	rear_diff_drive_phase = drive_torque*direction > 0
	var lock := rear_diff_drive_lock if rear_diff_drive_phase else rear_diff_coast_lock
	rear_diff_capacity_nm = rear_diff_preload_nm+.5*absf(drive_torque)*lock
	if dt <= 0:
		rear_coupling_torque_nm = 0
		rear_omega = (rear_left_omega+rear_right_omega)*.5
		return
	var inertia: float = p.rear_axle_inertia_kgm2*.5
	var difference := rear_right_omega-rear_left_omega
	# Bound the impulse by exact equalisation. Never overshoot or add spin energy.
	rear_coupling_torque_nm = clampf(inertia*difference/(2.0*dt),-rear_diff_capacity_nm,rear_diff_capacity_nm)
	var mean := (rear_left_omega+rear_right_omega)*.5
	var remaining := difference-2.0*rear_coupling_torque_nm*dt/inertia
	rear_left_omega = mean-remaining*.5
	rear_right_omega = mean+remaining*.5
	rear_omega = mean
	rear_coupling_dissipation_j += maxf(0,inertia*.25*(difference*difference-remaining*remaining))

func set_engine_running(value: bool) -> void:
	engine_running = value
	automatic_rev_match = false
	engine_omega = p.idle_rpm*RPM_TO_RAD if value else 0.0
	throttle = 0.0
	clutch = 0.0

func ratio(for_gear: int = 99) -> float:
	if for_gear == 99:
		for_gear = gear
	if for_gear == 0:
		return 0
	return (-p.reverse_ratio if for_gear == -1 else p.forward_ratios[for_gear-1])*p.final_drive

func select_gear(requested: int) -> bool:
	if requested < -1 or requested > 6 or shift_remaining > 0 or requested == gear:
		return false
	if (requested == -1 or gear == -1) and Vector2(u,v).length() > p.direction_change_max_mps:
		return false
	var predicted: float = absf(rear_omega*ratio(requested))/RPM_TO_RAD
	if requested != 0 and predicted > p.redline_rpm:
		return false
	gear = requested
	shift_remaining = p.shift_time_s
	automatic_rev_match = false
	clutch = 0
	return true

func torque_at(at_rpm: float, opening: float) -> float:
	var curve: Array = p.torque_curve
	var row: Vector3 = curve[0]
	for i in range(1,curve.size()):
		if at_rpm <= curve[i].x:
			row = curve[i-1].lerp(curve[i],clampf((at_rpm-curve[i-1].x)/(curve[i].x-curve[i-1].x),0,1))
			return lerpf(row.y,row.z,opening)
	row = curve[-1]
	return lerpf(row.y,row.z,opening)

func advance(delta: float, gas: float, brake: float, steering_input: float,
		gravity_forward: float = 0, gravity_left: float = 0, normal_gravity: float = 9.81,
		grounded: bool = true, grip_scale: float = 1, speed_cap_mps: float = INF) -> void:
	heading_change = 0
	wheel_wear_distances.fill(0.0)
	rear_coupling_dissipation_j = 0
	if automatic and gear > 0 and shift_remaining == 0:
		# Engine revs can remain high while the clutch reconnects after a shift.
		# Require the current ratio's wheel-driven RPM too, or that rev flare
		# immediately triggers more shifts before the car has accelerated.
		var coupled_rpm: float = absf(rear_omega*ratio())/RPM_TO_RAD
		if rpm() > p.automatic_upshift_rpm and coupled_rpm > p.automatic_upshift_rpm and gear < 6 and absf(rear_slip_ratio) < .20:
			select_gear(gear+1)
		elif engine_running and gear > 1:
			# Shift cuts let the engine slow while the clutch is open. Those revs
			# must not trigger another downshift before the current gear reconnects.
			# Road speed also guards against a braking rear axle under-reading RPM.
			var road_rpm: float = absf(u)/p.rear_radius_m*absf(ratio())/RPM_TO_RAD
			var downshift_rpm: float = maxf(coupled_rpm,road_rpm)
			# Below idle the launch clutch may never fully engage; allow the box
			# to return to first as the car stops, still respecting shift_time_s.
			var reconnected: bool = clutch >= .99 or downshift_rpm < p.idle_rpm
			var next_rpm: float = downshift_rpm*absf(ratio(gear-1)/ratio())
			if reconnected and maxf(rpm(),downshift_rpm) < p.automatic_downshift_rpm and next_rpm < p.automatic_upshift_rpm:
				if select_gear(gear-1):
					automatic_rev_match = true
	# The clutch couples engine inertia to axle inertia through ratio squared.
	# At the default first-gear ratio the old ~1 ms Euler step was unstable.
	# Bound its dimensionless response below one, including custom gearing,
	# and retain a separate small-step ceiling for the tyre/axle dynamics.
	var clutch_rate: float = p.clutch_stiffness_nm_s*(1.0/p.inertia_kgm2+ratio()*ratio()*p.efficiency/p.rear_axle_inertia_kgm2)
	var step_limit: float = minf(MAX_INTEGRATION_STEP_S,.8/clutch_rate)
	integration_steps = maxi(1,int(ceil(delta/step_limit)))
	clutch_torque_min_nm = INF
	clutch_torque_max_nm = -INF
	var dt := delta/integration_steps
	for unused in range(integration_steps):
		_integrate(dt,gas,brake,steering_input,gravity_forward,gravity_left,normal_gravity,grounded,grip_scale,speed_cap_mps)

func steering_lock_at_speed(speed: float) -> float:
	# Optional accessibility mapping. With help off, normalized input maps to
	# physical lock at every speed. Wings, tyre grip, bank and yaw never enter it.
	var reduction := clampf(absf(speed)/p.steering_reduction_speed_mps,0,1)
	return lerpf(p.steering_lock_deg,p.high_speed_lock_deg,reduction*p.assistance_strength*p.steering_assistance)

func _integrate(dt: float, gas: float, brake: float, steering_input: float, gx: float, gy: float,
		gn: float, grounded: bool, grip_scale: float, cap: float) -> void:
	if not _independent_rear_active:
		# Seed the wheel states from carrier speed on the first integration step.
		rear_left_omega = rear_omega
		rear_right_omega = rear_omega
		_independent_rear_active = true
	rear_omega = (rear_left_omega+rear_right_omega)*.5
	var tow_target := clampf(slipstream_target,0.0,1.0)
	var tow_time := Slipstream.BUILD_TIME_S if tow_target > slipstream_strength else Slipstream.RELEASE_TIME_S
	slipstream_strength = lerpf(slipstream_strength,tow_target,1.0-exp(-dt/tow_time))
	slipstream_drag_reduction = slipstream_strength*Slipstream.MAX_DRAG_REDUCTION
	var wake_target := clampf(dirty_air_target,0.0,1.0)
	var wake_time := Slipstream.BUILD_TIME_S if wake_target > dirty_air_strength else Slipstream.RELEASE_TIME_S
	dirty_air_strength = lerpf(dirty_air_strength,wake_target,1.0-exp(-dt/wake_time))
	var speed := Vector2(u,v).length()
	var air_velocity := Vector2(u,v) if wind_drag_only else Vector2(u,v)-wind_body_mps
	airspeed_mps = air_velocity.length()
	var lock := steering_lock_at_speed(speed)
	var assist: float = p.assistance_strength if grounded else 0.0
	var stability: float = assist*p.stability_assistance
	var traction: float = assist*p.traction_control
	var abs_assist: float = assist*p.anti_lock_brakes
	# Steering input scaling must not jump when road contact briefly drops out.
	# Airborne cars still have no tyre forces or yaw/sideslip stability intervention.
	var steering_assist: float = p.assistance_strength*p.steering_assistance
	var air_pressure: float = .5*p.air_density_kg_m3*airspeed_mps*airspeed_mps
	var front_area: float = p.downforce_area_m2*p.front_downforce_fraction
	var rear_area: float = p.downforce_area_m2*(1.0-p.front_downforce_fraction)
	var front_wing_area := minf(front_area,p.front_wing_downforce_area_m2)
	if not wind_drag_only and airspeed_mps > 0.0:
		# ICR2 uses the forward cosine of apparent airflow, clipped at 90°.
		var forward_cosine := clampf(air_velocity.x/airspeed_mps,0.0,1.0)
		if forward_cosine < 1.0:
			var front_factor := pow(forward_cosine,3.0)
			var rear_factor := pow(forward_cosine,8.0)
			var underfloor_factor := pow(forward_cosine,32.0)
			# For older parameter dictionaries, recover the rear wing area
			# from the underfloor's two-thirds rear distribution.
			var rear_wing_area := clampf(float(p.get("rear_wing_downforce_area_m2",
				rear_area-2.0*(front_area-front_wing_area))),0.0,rear_area)
			front_area = (front_area-front_wing_area)*underfloor_factor+front_wing_area*front_factor
			rear_area = (rear_area-rear_wing_area)*underfloor_factor+rear_wing_area*rear_factor
			front_wing_area *= front_factor
	var drag_area: float = p.drag_area_m2
	if front_wing_integrity < 1.0:
		var loss := 1.0-front_wing_integrity
		front_area -= front_wing_area*loss
		drag_area -= p.front_wing_drag_area_m2*loss
	var front_aero_load: float = air_pressure*front_area*(1.0-dirty_air_strength*Slipstream.MAX_FRONT_DOWNFORCE_LOSS)
	var rear_aero_load: float = air_pressure*rear_area*(1.0-dirty_air_strength*Slipstream.MAX_REAR_DOWNFORCE_LOSS)
	var aero_load: float = front_aero_load+rear_aero_load
	# Turning the velocity around world up requires normal acceleration on a
	# banked road. For a level, constant-bank turn this is v²/R * sin(bank).
	# Use actual yaw, not requested steering, so steering alone cannot add load.
	var turn_normal_accel := yaw_rate*Vector2(u,v).dot(turn_normal_factors) if grounded else 0.0
	if suspension.travel_active():
		# Body yaw is not trajectory curvature during a spin. The sampled
		# world road normal supplies the moving-frame normal acceleration.
		turn_normal_accel = road_normal_acceleration if grounded else 0.0
	banking_load_n = vehicle_mass_kg*turn_normal_accel
	var support_accel := maxf(0.0,gn+turn_normal_accel)
	var tyre_lateral_accel: float = p.friction_coefficient*grip_scale*(support_accel+aero_load/vehicle_mass_kg)*p.corner_grip_fraction
	assisted_steering_lock_deg = lock
	var steering_rate: float = lerpf(p.steering_rate_deg_s,minf(p.steering_rate_deg_s,lock/p.steering_response_s),steering_assist)
	# Identical travel/rate in either direction, including countersteering.
	var target_steer := clampf(steering_input,-1,1)*deg_to_rad(lock)
	steer = target_steer if direct_steering else move_toward(steer,target_steer,deg_to_rad(steering_rate)*dt)
	var opening := clampf(gas,0,1) if engine_running else 0.0
	if is_finite(cap):
		opening *= clampf((cap-speed)/1.0,0,1)
	if rpm() >= p.redline_rpm or speed >= cap or (gear == -1 and speed >= p.reverse_limit_kph/3.6):
		opening = 0
	shift_remaining = maxf(0,shift_remaining-dt)
	if shift_remaining == 0:
		automatic_rev_match = false
	if shift_remaining > 0:
		opening = 0
	# A lift must reach the engine promptly while the driver countersteers.
	# Retain the opening ramp, but do not keep feeding a slide for another 0.3 s.
	var throttle_rate: float = p.get("throttle_release_rate_s",20.0) if opening < throttle else p.throttle_rate_s
	throttle = move_toward(throttle,opening,throttle_rate*dt)
	var ratio_value := ratio()
	var engagement: float = clampf((rpm()-p.idle_rpm)/(p.launch_rpm-p.idle_rpm),0,1)
	if absf(rear_omega*ratio_value) > p.idle_rpm*RPM_TO_RAD:
		engagement = 1
	if gear == 0 or shift_remaining > 0 or not engine_running:
		engagement = 0
	clutch = move_toward(clutch,engagement,p.clutch_engagement_rate_s*dt)
	var clutch_torque: float = clampf((engine_omega-rear_omega*ratio_value)*p.clutch_stiffness_nm_s,-p.clutch_capacity_nm*clutch,p.clutch_capacity_nm*clutch)
	clutch_torque_min_nm = minf(clutch_torque_min_nm,clutch_torque)
	clutch_torque_max_nm = maxf(clutch_torque_max_nm,clutch_torque)
	engine_opening = 0.0 if rpm() >= p.redline_rpm else throttle
	if automatic_rev_match and engine_running:
		# Blip only with the shift clutch open. Use available engine torque to
		# approach the new wheel-driven RPM, never teleport engine/axle speed or
		# remove the normal engine braking after the clutch reconnects.
		var target_omega: float = clampf(rear_omega*ratio_value,p.idle_rpm*RPM_TO_RAD,p.redline_rpm*RPM_TO_RAD)
		var closed_torque := torque_at(rpm(),0.0)
		var full_torque := torque_at(rpm(),1.0)
		var matching_torque: float = (target_omega-engine_omega)*p.inertia_kgm2/AUTO_REV_MATCH_RESPONSE_S
		var blip: float = clampf((matching_torque-closed_torque)/maxf(full_torque-closed_torque,.001),0.0,1.0)
		if rpm() < p.redline_rpm:
			engine_opening = maxf(engine_opening,blip)
	var engine_torque := torque_at(rpm(),engine_opening)
	if engine_torque > 0.0:
		engine_torque *= fuel_power_scale
	engine_torque += clampf((p.idle_rpm*RPM_TO_RAD-engine_omega)*p.idle_control_gain,0,p.idle_control_max_nm)
	engine_omega = maxf(p.idle_rpm*RPM_TO_RAD*.8,engine_omega+(engine_torque-clutch_torque)/p.inertia_kgm2*dt)
	var drive_torque: float = clutch_torque*ratio_value*p.efficiency
	if not engine_running:
		engine_omega = 0.0
		clutch = 0.0
		throttle = 0.0
		drive_torque = 0.0
	var b: float = p.wheelbase_m*p.front_weight_fraction
	var a: float = p.wheelbase_m-b
	downforce_n = aero_load if grounded else 0.0
	front_downforce_n = front_aero_load if grounded else 0.0
	rear_downforce_n = rear_aero_load if grounded else 0.0
	drag_n = air_pressure*drag_area*(1.0-slipstream_drag_reduction)
	var weight: float = vehicle_mass_kg*support_accel if grounded else 0.0
	var pitch_moment: float = suspension.pitch_reaction_nm if suspension.enabled else vehicle_mass_kg*load_transfer_acceleration*p.cg_height_m
	load_transfer_n = clampf(pitch_moment/p.wheelbase_m,-weight*.35,weight*.35) if grounded else 0.0
	front_load = maxf(0,weight*p.front_weight_fraction+front_downforce_n-load_transfer_n)
	rear_load = maxf(0,weight*(1-p.front_weight_fraction)+rear_downforce_n+load_transfer_n)
	if suspension.travel_active():
		suspension.advance_travel(dt,vehicle_mass_kg,p,gn,support_accel,front_aero_load,rear_aero_load,
			vehicle_mass_kg*lateral_contact_acceleration*p.cg_height_m,vehicle_mass_kg*load_transfer_acceleration*p.cg_height_m)
		wheel_loads = suspension.loads.duplicate()
		front_load = wheel_loads[0]+wheel_loads[1]
		rear_load = wheel_loads[2]+wheel_loads[3]
		load_transfer_n = suspension.pitch_reaction_nm/p.wheelbase_m
		front_lateral_transfer_n = (wheel_loads[1]-wheel_loads[0])*.5
		rear_lateral_transfer_n = (wheel_loads[3]-wheel_loads[2])*.5
	else:
		_update_wheel_loads()
	var front_lateral := v+a*yaw_rate
	var front_long := u*cos(steer)+front_lateral*sin(steer)
	var front_side := front_lateral*cos(steer)-u*sin(steer)
	front_slip_angle = atan2(front_side,maxf(absf(front_long),p.slip_reference_speed_mps))
	rear_slip_angle = atan2(v-b*yaw_rate,maxf(absf(u),p.slip_reference_speed_mps))
	front_slip_ratio = (front_omega*p.front_radius_m-front_long)/maxf(absf(front_long),p.slip_reference_speed_mps)
	rear_slip_ratio = (rear_omega*p.rear_radius_m-u)/maxf(absf(u),p.slip_reference_speed_mps)
	var front: Vector2
	var rear: Vector2
	rear_track_yaw_moment_nm = 0.0
	var track_yaw_moment := 0.0
	if not _independent_front_active:
		# Seed the front wheel states from mean speed after reset.
		front_left_omega = front_omega
		front_right_omega = front_omega
		_independent_front_active = true
	var front_wheel_forces := Vector2.ZERO
	var front_contact_speeds := Vector2.ZERO
	# Contact velocity = CG velocity + yaw cross wheel position. FL/RL are
	# left of the CG; FR/RR are right. Cache steering trig for all front tyres.
	var c := cos(steer)
	var s := sin(steer)
	var df: float = yaw_rate*p.front_track_m*.5
	var dr: float = yaw_rate*p.rear_track_m*.5
	var rear_side := v-b*yaw_rate
	var fl_long := front_long-df*c
	var fr_long := front_long+df*c
	var rl_long := u-dr
	var rr_long := u+dr
	var fl_reference: float = maxf(absf(fl_long),p.slip_reference_speed_mps)
	var fr_reference: float = maxf(absf(fr_long),p.slip_reference_speed_mps)
	var rl_reference: float = maxf(absf(rl_long),p.slip_reference_speed_mps)
	var rr_reference: float = maxf(absf(rr_long),p.slip_reference_speed_mps)
	var fl_spin: float = front_left_omega*p.front_radius_m
	var fr_spin: float = front_right_omega*p.front_radius_m
	var fl := _wheel_force(0,(fl_spin-fl_long)/fl_reference,atan2(front_side+df*s,fl_reference),p.front_cornering_stiffness_n_rad,grip_scale)
	var fr := _wheel_force(1,(fr_spin-fr_long)/fr_reference,atan2(front_side-df*s,fr_reference),p.front_cornering_stiffness_n_rad,grip_scale)
	front_wheel_forces = Vector2(fl.x,fr.x)
	front_contact_speeds = Vector2(fl_long,fr_long)
	var rl_spin: float = rear_left_omega*p.rear_radius_m
	var rr_spin: float = rear_right_omega*p.rear_radius_m
	var rl := _wheel_force(2,(rl_spin-rl_long)/rl_reference,atan2(rear_side,rl_reference),p.rear_cornering_stiffness_n_rad,grip_scale)
	var rr := _wheel_force(3,(rr_spin-rr_long)/rr_reference,atan2(rear_side,rr_reference),p.rear_cornering_stiffness_n_rad,grip_scale)
	_accumulate_tyre_wear(dt,Vector4(fl_long,fr_long,rl_long,rr_long),
		Vector4(front_side+df*s,front_side-df*s,rear_side,rear_side),
		Vector4(fl_spin,fr_spin,rl_spin,rr_spin))
	front = fl+fr
	rear = rl+rr
	rear_track_yaw_moment_nm = p.rear_track_m*.5*(rr.x-rl.x)
	# Sum -y*Fx in body coordinates alongside the axle x*Fy moments below.
	track_yaw_moment = p.front_track_m*.5*((fr.x-fl.x)*c-(fr.y-fl.y)*s)+p.rear_track_m*.5*(rr.x-rl.x)
	rear_left_yaw_moment_nm = -b*wheel_forces[2].y-(p.rear_track_m*.5*wheel_forces[2].x)
	rear_right_yaw_moment_nm = -b*wheel_forces[3].y+(p.rear_track_m*.5*wheel_forces[3].x)
	front_usage = front.length()/maxf(wheel_peaks[0]+wheel_peaks[1],.001)
	rear_usage = rear.length()/maxf(wheel_peaks[2]+wheel_peaks[3],.001)
	var front_brake: float = brake*p.brake_force_n*p.front_brake_bias*p.front_radius_m
	var rear_brake: float = brake*p.brake_force_n*(1-p.front_brake_bias)*p.rear_radius_m
	# Each free wheel carries half the authored axle inertia and brake torque.
	var wheel_inertia: float = p.front_axle_inertia_kgm2*.5
	front_left_omega = move_toward(front_left_omega-front_wheel_forces.x*p.front_radius_m/wheel_inertia*dt,0,front_brake*.5/wheel_inertia*dt)
	front_right_omega = move_toward(front_right_omega-front_wheel_forces.y*p.front_radius_m/wheel_inertia*dt,0,front_brake*.5/wheel_inertia*dt)
	front_omega = (front_left_omega+front_right_omega)*.5
	var inertia: float = p.rear_axle_inertia_kgm2*.5
	rear_left_omega = move_toward(rear_left_omega+(drive_torque*.5-wheel_forces[2].x*p.rear_radius_m)/inertia*dt,0,rear_brake*.5/inertia*dt)
	rear_right_omega = move_toward(rear_right_omega+(drive_torque*.5-wheel_forces[3].x*p.rear_radius_m)/inertia*dt,0,rear_brake*.5/inertia*dt)
	_couple_rear_wheels(dt,drive_torque)
	# Accessibility assists deliberately intervene beyond the physical tyre model.
	# Limit driven wheelspin and prevent braking lock-up; also work in reverse.
	if assist > 0:
		if traction > 0 and gas > 0 and gear != 0:
			var direction_sign := -1.0 if gear < 0 else 1.0
			var contact := Vector2(u-yaw_rate*p.rear_track_m*.5,u+yaw_rate*p.rear_track_m*.5)
			var left_allowed: float = (maxf(0,contact.x*direction_sign)+p.traction_slip_limit*maxf(absf(contact.x),p.slip_reference_speed_mps))/p.rear_radius_m
			var right_allowed: float = (maxf(0,contact.y*direction_sign)+p.traction_slip_limit*maxf(absf(contact.y),p.slip_reference_speed_mps))/p.rear_radius_m
			if rear_left_omega*direction_sign > left_allowed:
				rear_left_omega = lerpf(rear_left_omega,left_allowed*direction_sign,traction)
			if rear_right_omega*direction_sign > right_allowed:
				rear_right_omega = lerpf(rear_right_omega,right_allowed*direction_sign,traction)
		if abs_assist > 0 and brake > 0 and absf(u) > 1:
			var left_min: float = front_contact_speeds.x*(1-p.braking_slip_limit)/p.front_radius_m
			var right_min: float = front_contact_speeds.y*(1-p.braking_slip_limit)/p.front_radius_m
			if absf(front_left_omega) < absf(left_min):
				front_left_omega = lerpf(front_left_omega,left_min,abs_assist)
			if absf(front_right_omega) < absf(right_min):
				front_right_omega = lerpf(front_right_omega,right_min,abs_assist)
			front_omega = (front_left_omega+front_right_omega)*.5
			var rear_left_min: float = (u-yaw_rate*p.rear_track_m*.5)*(1-p.braking_slip_limit)/p.rear_radius_m
			var rear_right_min: float = (u+yaw_rate*p.rear_track_m*.5)*(1-p.braking_slip_limit)/p.rear_radius_m
			if absf(rear_left_omega) < absf(rear_left_min):
				rear_left_omega = lerpf(rear_left_omega,rear_left_min,abs_assist)
			if absf(rear_right_omega) < absf(rear_right_min):
				rear_right_omega = lerpf(rear_right_omega,rear_right_min,abs_assist)
	rear_omega = (rear_left_omega+rear_right_omega)*.5
	var front_x := front.x*cos(steer)-front.y*sin(steer)
	var front_y := front.x*sin(steer)+front.y*cos(steer)
	var rolling: float = p.rolling_resistance*(front_load+rear_load)
	var rolling_force := Vector2(u,v)/maxf(speed,.5)*rolling
	var resistance := air_velocity/maxf(airspeed_mps,.001)*drag_n+rolling_force
	if wind_drag_only and wind_body_mps.x != 0.0:
		var forward_air_speed := u-wind_body_mps.x
		var drag_factor: float = .5*p.air_density_kg_m3*drag_area*(1.0-slipstream_drag_reduction)
		resistance.x += drag_factor*(forward_air_speed*absf(forward_air_speed)-u*absf(u))
	var force_x := front_x+rear.x-resistance.x
	var force_y := front_y+rear.y-resistance.y
	var ax: float = force_x/vehicle_mass_kg+gx
	var old_u := u
	u += (ax+v*yaw_rate)*dt
	v += (force_y/vehicle_mass_kg+gy-old_u*yaw_rate)*dt
	yaw_rate += (a*front_y-b*rear.y+track_yaw_moment)/vehicle_yaw_inertia_kgm2*dt
	if stability > 0:
		var requested_yaw: float = u*tan(steer)/p.wheelbase_m
		var yaw_cap: float = tyre_lateral_accel/maxf(absf(u),3)
		var gravity_yaw: float = gy*signf(u)/maxf(absf(u),3)
		requested_yaw = clampf(requested_yaw,minf(0.0,gravity_yaw-yaw_cap),maxf(0.0,gravity_yaw+yaw_cap))
		yaw_rate = lerpf(yaw_rate,requested_yaw,minf(1,dt*p.yaw_stability_rate_s*stability))
		v *= exp(-dt*p.sideslip_damping_rate_s*stability)
		# Stop a saturated rear axle from building into an uncontrolled spin.
		var permitted_error: float = .08+absf(requested_yaw)*.2
		yaw_rate = lerpf(yaw_rate,clampf(yaw_rate,requested_yaw-permitted_error,requested_yaw+permitted_error),stability)
	heading_change += yaw_rate*dt
	acceleration = lerpf(acceleration,ax,minf(1,dt*12))
	# Pitch equilibrium with drag applied at CG: transfer = contact Fx * h / L.
	# Engine braking, service braking and rolling resistance still unload the rear;
	# deceleration from aerodynamic drag or a road gradient does not do so by itself.
	var contact_accel: float = (front_x+rear.x-rolling_force.x)/vehicle_mass_kg
	load_transfer_acceleration = contact_accel if suspension.enabled else lerpf(load_transfer_acceleration,contact_accel,minf(1,dt*12))
	# Tyre/contact force supplies roll moment about the road plane. Gravity and
	# CG-applied aero do not: bank gravity already reduces the tyre force needed.
	var lateral_contact: float = (front_y+rear.y-rolling_force.y)/vehicle_mass_kg
	lateral_contact_acceleration = (lateral_contact if suspension.enabled else lerpf(lateral_contact_acceleration,lateral_contact,1.0-exp(-dt/p.roll_transfer_response_s))) if grounded else 0.0
	if not suspension.travel_active():
		suspension.advance(dt,vehicle_mass_kg*lateral_contact*p.cg_height_m,vehicle_mass_kg*contact_accel*p.cg_height_m,vehicle_mass_kg/p.mass_kg,grounded)
	# Static low-speed settling avoids creep from the axle slip regularisation.
	if grounded and speed < .12 and gas == 0 and (brake > .05 or absf(gx)+absf(gy) < .05):
		u = 0
		v = 0
		yaw_rate = 0
		front_omega = 0
		front_left_omega = 0
		front_right_omega = 0
		rear_omega = 0
		rear_left_omega = 0
		rear_right_omega = 0
	var hard_cap: float = minf(cap,p.reverse_limit_kph/3.6) if gear == -1 else cap
	var planar_speed := Vector2(u,v).length()
	if planar_speed > hard_cap:
		u *= hard_cap/planar_speed
		v *= hard_cap/planar_speed

func _update_wheel_loads() -> void:
	# Positive leftward contact force transfers load to the right tyres.
	# Dynamic body reaction replaces the filtered moment in the Indy prototype.
	# Both paths retain axle-load clipping; neither solves wheel travel/rollover.
	var moment: float = suspension.roll_reaction_nm if suspension.enabled else vehicle_mass_kg*lateral_contact_acceleration*p.cg_height_m
	front_lateral_transfer_n = clampf(moment*p.front_roll_stiffness_fraction/p.front_track_m,-front_load*.5,front_load*.5)
	rear_lateral_transfer_n = clampf(moment*(1.0-p.front_roll_stiffness_fraction)/p.rear_track_m,-rear_load*.5,rear_load*.5)
	wheel_loads[0] = front_load*.5-front_lateral_transfer_n
	wheel_loads[1] = front_load*.5+front_lateral_transfer_n
	wheel_loads[2] = rear_load*.5-rear_lateral_transfer_n
	wheel_loads[3] = rear_load*.5+rear_lateral_transfer_n

func _peak_force(load_n: float, grip: float, index: int = 0) -> float:
	# This helper still returns an axle-reference force, halved by _wheel_force.
	# Smooth arithmetic avoids the original game's integer steps near wheel lift.
	var native_load: float = maxf(0,load_n)*.5*TYRE_NATIVE_LOAD_UNITS_PER_N
	if index < 2:
		native_load *= 1.1
	var efficiency: float
	if native_load <= TYRE_LOAD_TRANSITION_NATIVE:
		efficiency = TYRE_ZERO_LOAD_EFFICIENCY-2.95*native_load-.0004915*native_load*native_load
	else:
		efficiency = TYRE_LOAD_TRANSITION_EFFICIENCY*pow(native_load/TYRE_LOAD_TRANSITION_NATIVE,TYRE_HIGH_LOAD_EXPONENT-1.0)
	return maxf(0,load_n)*p.friction_coefficient*maxf(0,grip)*efficiency/TYRE_ZERO_LOAD_EFFICIENCY

func tyre_slide_wear_multiplier(demand: float) -> float:
	# Smooth onset at the peak; bounded so a large spin cannot overflow wear.
	var excess: float = clampf(demand-1.0,0.0,1.0)
	return minf(TYRE_SLIDE_WEAR_MAX,1.0+TYRE_SLIDE_WEAR_GAIN*excess*excess)

func _accumulate_tyre_wear(dt: float, longitudinal: Vector4, lateral: Vector4, spin: Vector4) -> void:
	var total_load: float = wheel_loads[0]+wheel_loads[1]+wheel_loads[2]+wheel_loads[3]
	for i in range(4):
		if wheel_loads[i] <= 0.0:
			continue
		# Static balance is neutral. Aero balance and load transfer still change wear.
		var wheel_share: float = .5*(p.front_weight_fraction if i < 2 else 1.0-p.front_weight_fraction)
		var load_ratio: float = wheel_loads[i]/maxf(total_load*wheel_share,.001)
		var rolling: float = Vector2(longitudinal[i],lateral[i]).length()*lerpf(1.0,load_ratio,TYRE_ROLLING_LOAD_SENSITIVITY)
		var work_rate: float = absf(wheel_forces[i].x*(spin[i]-longitudinal[i]))+absf(wheel_forces[i].y*lateral[i])
		var static_load: float = vehicle_mass_kg*9.81*wheel_share
		wheel_wear_distances[i] += dt*(rolling+TYRE_SCRUB_WEAR_SCALE*work_rate*tyre_slide_wear_multiplier(wheel_demand[i])/maxf(static_load,1.0))

func _wheel_force(index: int, slip: float, angle: float, axle_stiffness: float, grip: float) -> Vector2:
	wheel_camber_grip[index] = suspension.rate_model.camber_grip_scale(index,angle) if suspension.travel_active() else 1.0
	grip *= wheel_camber_grip[index]*wheel_grip_scales[index]
	# Twice the individual load uses the existing axle reference; half the force
	# preserves the original stiffness/force at equal loads when exponent = 1.
	var equivalent_load := 2.0*wheel_loads[index]
	var force := .5*_tyre(equivalent_load,slip,angle,axle_stiffness,grip,index)
	wheel_slip_ratios[index] = slip
	wheel_slip_angles[index] = angle
	wheel_forces[index] = force
	var peak := .5*_peak_force(equivalent_load,grip,index)
	wheel_peaks[index] = peak
	wheel_usage[index] = force.length()/maxf(peak,.001)
	var raw := .5*pow(equivalent_load/p.reference_load_n,p.load_stiffness_exponent)*Vector2(p.longitudinal_stiffness_n*slip,-axle_stiffness*angle)
	# 1.0 is the peak of the tyre curve; >1 still flags sliding when force falls.
	wheel_demand[index] = raw.length()/maxf(peak*PI/2.0,.001) if peak > 0 else 0.0
	return force

func front_roll_fraction() -> float:
	if suspension.travel_active():
		return suspension.rate_model.effective(p,vehicle_mass_kg).front_roll_fraction
	return p.front_roll_stiffness_fraction

func _tyre(load_n: float, slip: float, angle: float, stiffness: float, grip: float, index: int = 0) -> Vector2:
	if load_n <= 0 or grip <= 0:
		return Vector2.ZERO
	var load_scale: float = pow(load_n/p.reference_load_n,p.load_stiffness_exponent)
	var force := Vector2(p.longitudinal_stiffness_n*load_scale*slip,-stiffness*load_scale*angle)
	var demand := force.length()
	if demand < .000001:
		return Vector2.ZERO
	var peak := _peak_force(load_n,grip,index)
	var normalized := demand/peak
	# Preserve small-slip stiffness, with a smooth peak at normalized demand PI/2.
	# Both components share combined demand, so wheelspin/braking uses cornering grip.
	var magnitude := sin(minf(normalized,PI/2.0))
	if normalized > PI/2.0:
		var excess: float = (normalized-PI/2.0)/p.post_peak_falloff
		magnitude = p.sliding_grip_fraction+(1.0-p.sliding_grip_fraction)*exp(-excess*excess)
		if index >= 2:
			# Broaden rear lateral breakaway without retaining extra drive/brake
			# force. Both components still share the combined-slip demand/budget.
			# This is an empirical tyre calibration, not a measured compound fit.
			var lateral_excess: float = excess/p.get("rear_lateral_falloff_scale",2.0)
			var lateral_magnitude: float = p.sliding_grip_fraction+(1.0-p.sliding_grip_fraction)*exp(-lateral_excess*lateral_excess)
			return Vector2(force.x*magnitude,force.y*lateral_magnitude)/demand*peak
	return force/demand*(peak*magnitude)
