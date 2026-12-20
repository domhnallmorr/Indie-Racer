extends "res://game/vehicle/basic_car.gd"
## Reference-trajectory AI movement. No bicycle/tyre integration.
var human_controlled := false
var physics_components: Dictionary = {}
var parameters = preload("res://game/vehicle/physics_config.gd").new()
var physics_ready := false
var acceleration_limit := 8.0
var wind_world_mps := Vector3.ZERO
var reference_steering_angle := 0.0
# Smoothed full-throttle envelope (km/h, m/s²), rather than a gearbox model.
# Texas player telemetry anchors the midrange; allow for shifts and traffic
# braking rather than copying individual pedal-limited samples. The positive
# tail lets the authored race.lp pace remain the ultimate speed target.
const ACCELERATION_CURVE := [Vector2(0,8), Vector2(100,8), Vector2(160,7),
	Vector2(200,6), Vector2(240,5), Vector2(280,4), Vector2(320,2.7),
	Vector2(360,1.2), Vector2(400,.4)]
var braking_limit := 18.0
# Atlanta full-throttle telemetry anchors the shared fifth/sixth gear taper.
const DEFAULT_ACCELERATION_SCALE := 0.68
const DEFAULT_ACCELERATION_START_KPH := 240.0
const DEFAULT_ACCELERATION_END_KPH := 330.0
var high_speed_acceleration_scale := DEFAULT_ACCELERATION_SCALE
var acceleration_start_kph := DEFAULT_ACCELERATION_START_KPH
var acceleration_end_kph := DEFAULT_ACCELERATION_END_KPH
var straight_trait := 0.0
const Slipstream = preload("res://game/vehicle/slipstream.gd")
var slipstream_sampler = preload("res://game/vehicle/slipstream_sampler.gd").new()
@export var slipstream_enabled := true
var slipstream_target := 0.0
var slipstream_strength := 0.0
var slipstream_drag_reduction := 0.0
var slipstream_speed_fraction := 0.0
const ai_draft_scale := 1.5
@export var dirty_air_enabled := true
var ai_max_dirty_air_speed_loss := Slipstream.DEFAULT_AI_MAX_DIRTY_AIR_SPEED_LOSS
var dirty_air_target := 0.0
var dirty_air_strength := 0.0

const RoadLookup = preload("res://game/vehicle/indy_road_lookup.gd")
var road_lookup: RoadLookup
var road_lookup_active := false
var road_lookup_normal := Vector3.UP
var road_lookup_fast_ticks := 0
var road_lookup_fallback_ticks := 0
var road_lookup_contacts := PackedVector3Array()
var road_lookup_requested := false
var road_lookup_last_position := Vector3(INF,INF,INF)
var road_lookup_last_support := Vector4(INF,0,1,0)
var swept_movement_requested := false
var swept_movement_active := false
var swept_movement_ticks := 0
var swept_movement_queries := 0
var swept_movement_limit_ticks := 0
var swept_contact_count := 0

func _ready() -> void:
	super._ready()
	physics_ready = parameters.load_components(physics_components)
	add_to_group(Slipstream.GROUP)
	floor_constant_speed = false
	road_lookup_requested = RoadLookup.enabled()
	swept_movement_requested = RoadLookup.swept_movement_enabled()

func slipstream_forward_speed() -> float:
	return speed_mps

func tailwind_mps() -> float:
	if wind_world_mps.is_zero_approx():
		return 0.0
	var forward := -global_basis.z
	forward.y = 0.0
	return wind_world_mps.dot(forward.normalized())

func dirty_air_speed_loss() -> float:
	return dirty_air_strength*ai_max_dirty_air_speed_loss if dirty_air_enabled else 0.0

func update_slipstream(delta: float) -> void:
	update_zone_state()
	slipstream_sampler.update(self,delta,dirty_air_enabled)
	dirty_air_target = slipstream_sampler.dirty_air_target
	var dirty_response := Slipstream.BUILD_TIME_S if dirty_air_target > dirty_air_strength else Slipstream.RELEASE_TIME_S
	dirty_air_strength = lerpf(dirty_air_strength,dirty_air_target,1.0-exp(-delta/dirty_response))
	slipstream_target = slipstream_sampler.target
	var response := Slipstream.BUILD_TIME_S if slipstream_target > slipstream_strength else Slipstream.RELEASE_TIME_S
	slipstream_strength = lerpf(slipstream_strength,slipstream_target,1.0-exp(-delta/response))
	slipstream_drag_reduction = slipstream_strength*Slipstream.MAX_DRAG_REDUCTION*ai_draft_scale
	# Reference AI has no force integration. Approximate the power-limited speed
	# gain (drag power scales with speed cubed), building and coasting over 4 s.
	var equilibrium := pow(1.0-slipstream_drag_reduction,-1.0/3.0)-1.0
	slipstream_speed_fraction = lerpf(slipstream_speed_fraction,equilibrium,1.0-exp(-delta/4.0))

func _physics_process(_delta: float) -> void:
	pass # The route driver owns movement.

func configure_straight_performance(profile: Dictionary, identity: String, throttle_rating: float) -> bool:
	for key in ["high_speed_acceleration_scale","acceleration_variation","acceleration_start_kph","acceleration_end_kph"]:
		var value = profile.get(key,0.0)
		if not (value is float or value is int) or not is_finite(value): return false
	var scale := float(profile.get("high_speed_acceleration_scale",DEFAULT_ACCELERATION_SCALE))
	var spread := float(profile.get("acceleration_variation",0.0))
	if not is_finite(scale) or scale <= 0 or scale > 2 or not is_finite(spread) or spread < 0 or spread > .3:
		return false
	var start := float(profile.get("acceleration_start_kph",DEFAULT_ACCELERATION_START_KPH))
	var end := float(profile.get("acceleration_end_kph",DEFAULT_ACCELERATION_END_KPH))
	if start < 0 or end <= start: return false
	acceleration_start_kph = start
	acceleration_end_kph = end
	# The identity draw is stable across weekends; sampled throttle adds a small
	# weekend variation. A weaker cornering driver can still be quick here.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(identity+":straight_performance")
	straight_trait = .65*clampf((throttle_rating-90.0)/10.0,-1,1)+.35*rng.randf_range(-1,1)
	high_speed_acceleration_scale = scale*(1.0+spread*straight_trait)
	return true

func available_acceleration(at_speed_mps: float, wake_drag_reduction: float = -1.0) -> float:
	var kph := maxf(0.0,at_speed_mps)*3.6
	var acceleration: float = ACCELERATION_CURVE[-1].y
	for i in range(1,ACCELERATION_CURVE.size()):
		var lower: Vector2 = ACCELERATION_CURVE[i-1]
		var upper: Vector2 = ACCELERATION_CURVE[i]
		if kph <= upper.x:
			acceleration = lerpf(lower.y,upper.y,clampf((kph-lower.x)/(upper.x-lower.x),0,1))
			break
	acceleration *= lerpf(1.0,high_speed_acceleration_scale,smoothstep(acceleration_start_kph,acceleration_end_kph,kph))
	# The calibrated acceleration curve includes still-air drag. Apply only
	# the change in drag from atmospheric wind and the shared wake.
	var values: Dictionary = parameters.values
	var drag_area := float(values.get("drag_area_m2",.8))
	var density := float(values.get("air_density_kg_m3",1.225))
	var mass := maxf(1,float(values.get("mass_kg",700.0))+player_state.fuel_mass_kg())
	var wake := slipstream_drag_reduction if wake_drag_reduction < 0.0 else wake_drag_reduction
	var still_air_drag := at_speed_mps*at_speed_mps
	# Recover the propulsive part of the curve before applying the power cut.
	var power_loss: float = 1.0-player_state.fuel_power_scale()
	acceleration -= power_loss*(acceleration+.5*density*drag_area*still_air_drag/mass)
	var drag_saved := still_air_drag*wake
	var tailwind := tailwind_mps()
	if not is_zero_approx(tailwind):
		var air_speed := at_speed_mps-tailwind
		drag_saved += (still_air_drag-air_speed*absf(air_speed))*(1.0-wake)
	acceleration += .5*density*drag_area*drag_saved/mass
	return minf(acceleration_limit,acceleration)

func visual_steering_angle() -> float:
	return reference_steering_angle

func reference_step(delta: float, target_speed: float, curvature: float) -> void:
	update_zone_state()
	if player_state.is_in_pit_speed_zone:
		target_speed = minf(target_speed, track_data.speed_limit_kph/3.6)
	target_speed = maxf(0.0,target_speed)
	if target_speed > 0.0 and target_speed >= speed_mps:
		speed_mps = clampf(speed_mps+available_acceleration(speed_mps)*delta,0.0,target_speed)
	else:
		speed_mps = move_toward(speed_mps,target_speed,braking_limit*delta)
	# A simple kinematic envelope, including the banked oval's high-speed demand.
	var yaw_limit := minf(1.6,65.0/maxf(speed_mps,1.0))
	var yaw_rate := clampf(curvature*speed_mps,-yaw_limit,yaw_limit)
	reference_steering_angle = atan(yaw_rate / maxf(speed_mps, 0.1) * wheelbase_m)
	rotate_y(yaw_rate*delta)
	var normal := road_support_normal() if has_road_support() else Vector3.UP
	var forward := (-global_basis.z).slide(normal).normalized()
	# This kinematic controller follows the road; it has no jump model.
	# Mesh-edge sliding can leave a large upward velocity behind. Do not carry
	# that solver impulse into a ballistic flight after losing floor support.
	# Grounded motion still follows the bank normal; downward falls are retained.
	var fall := minf(velocity.y,0.0)-9.81*delta
	contact_drift = contact_drift.move_toward(Vector3.ZERO,4.0*delta)
	velocity = forward*speed_mps+contact_drift
	if not has_road_support():
		velocity.y = fall
	var previous := global_position
	var hit_static_wall := _move_with_car_contacts(delta)
	var travelled := (global_position-previous)/maxf(delta,.0001)
	if not swept_movement_active and not hit_static_wall and not car_contact_this_step and get_slide_collision_count() > 0 and travelled.length() < absf(speed_mps)*.5:
		speed_mps = maxf(0,travelled.dot(forward))
		contact_drift = Vector3.ZERO
	update_zone_state()
	if player_state.is_in_pit_speed_zone:
		speed_mps = minf(speed_mps,track_data.speed_limit_kph/3.6)
	player_state.speed_mps = speed_mps
	player_state.consume_distance(Vector2(travelled.x,travelled.z).length()*delta)
	_update_visual_grounding(delta)

func _contact_mass_kg() -> float:
	return parameters.values.mass_kg+player_state.fuel_mass_kg()

func has_road_support() -> bool:
	return road_lookup_active or super.has_road_support()

func road_support_normal() -> Vector3:
	return road_lookup_normal if road_lookup_active else super.road_support_normal()

func _suspension_owns_support() -> bool:
	return road_lookup_active

func _bind_road_lookup() -> void:
	if road_lookup != null or not road_lookup_requested or track == null: return
	# Only Indianapolis provides this optional support table.
	if not track.has_meta("ai_road_lookup"): return
	road_lookup = track.get_meta("ai_road_lookup")
	if road_lookup == null: return
	var body: CollisionShape3D = get_node("CollisionShape3D")
	if not body.shape is BoxShape3D:
		road_lookup = null
		return
	var half: Vector3 = body.shape.size*.5
	for x in [-half.x,half.x]:
		for z in [-half.z,half.z]:
			road_lookup_contacts.append(body.transform*Vector3(x,-half.y,z))

func _lookup_support(at: Vector3) -> Vector4:
	var height := -INF
	var normal := Vector3.UP
	var body_basis := global_basis
	for contact in road_lookup_contacts:
		var offset := body_basis*contact
		var value := road_lookup.sample_world(at+offset)
		if not is_finite(value.x): return Vector4(INF,0,1,0)
		var bottom := value.x-offset.y
		if bottom > height:
			height = bottom
			normal = Vector3(value.y,value.z,value.w)
	return Vector4(height+.001,normal.x,normal.y,normal.z)

func _release_road_lookup() -> void:
	road_lookup_active = false
	if road_lookup != null and road_lookup.road in get_collision_exceptions():
		remove_collision_exception_with(road_lookup.road)

func _move_with_car_contacts(delta: float) -> bool:
	swept_movement_active = false
	swept_contact_count = 0
	_bind_road_lookup()
	if road_lookup == null: return super._move_with_car_contacts(delta)
	road_lookup.sync_transform()
	var permitted: bool = not player_state.is_in_pit_lane and not get_meta("pit_ghost",false) and contact_drift.length_squared() < 25.0 and global_basis.y.dot(Vector3.UP) > .9999
	var support := Vector4(INF,0,1,0)
	if permitted:
		support = road_lookup_last_support if road_lookup_active and global_position.distance_squared_to(road_lookup_last_position) < .0000000001 else _lookup_support(global_position)
	var motion := Vector3(velocity.x,0,velocity.z)*delta
	var destination := _lookup_support(global_position+motion) if is_finite(support.x) else Vector4(INF,0,1,0)
	# Begin table support only after landing, or within the physical margin.
	var capture_height := .25 if road_lookup_active or is_on_floor() else .02
	if not is_finite(destination.x) or absf(global_position.y-support.x) > capture_height or absf(destination.x-support.x) > max_surface_step_m:
		_release_road_lookup()
		road_lookup_fallback_ticks += 1
		return super._move_with_car_contacts(delta)
	road_lookup_active = true
	road_lookup_normal = Vector3(support.y,support.z,support.w)
	if not road_lookup.road in get_collision_exceptions(): add_collision_exception_with(road_lookup.road)
	var snap := floor_snap_length
	floor_snap_length = 0.0
	velocity.y = (destination.x-global_position.y)/maxf(delta,.0001)
	var expected_position := global_position+motion
	# Retain the shared swept wall/car detection and horizontal impulse model.
	var wall := _move_supported_sweeps(delta) if swept_movement_requested else super._move_with_car_contacts(delta)
	floor_snap_length = snap
	var actual := destination
	if Vector2(global_position.x-expected_position.x,global_position.z-expected_position.z).length_squared() > .000001:
		actual = _lookup_support(global_position)
	if is_finite(actual.x):
		global_position.y = actual.x
		road_lookup_normal = Vector3(actual.y,actual.z,actual.w)
		velocity.y = 0.0
		road_lookup_last_position = global_position
		road_lookup_last_support = actual
		road_lookup_fast_ticks += 1
	else:
		_release_road_lookup()
		road_lookup_fallback_ticks += 1
		# A wall/car can displace the body beyond the predicted road footprint.
		# Reacquire physical support immediately without repeating horizontal motion.
		velocity.y = minf(velocity.y,0.0)
		apply_floor_snap()
	return wall

func _move_supported_sweeps(delta: float) -> bool:
	# The table owns the road support; sweep only against the remaining solid
	# bodies. Retain CharacterBody identity so existing player contacts and pit
	# exceptions work, but bypass its general-purpose slide/floor solver here.
	swept_movement_active = true
	swept_movement_ticks += 1
	car_contact_this_step = false
	wall_impact_this_step = {}
	var remaining_seconds := delta
	var movement_velocity := velocity
	var wall := false
	for iteration in range(4):
		var motion := movement_velocity*remaining_seconds
		if motion.length_squared() < .0000000001: return wall
		var incoming := velocity
		var collision := move_and_collide(motion,false,safe_margin,false,8)
		swept_movement_queries += 1
		if collision == null: return wall
		swept_contact_count += collision.get_collision_count()
		wall = _resolve_car_contacts(incoming,collision) or wall
		remaining_seconds *= clampf(collision.get_remainder().dot(motion)/motion.length_squared(),0.0,1.0)
		# Preserve the resolved racing speed, but do not spend this tick's
		# remainder advancing into an opponent that has not moved yet.
		movement_velocity = velocity
		for hit in range(collision.get_collision_count()):
			var normal := collision.get_normal(hit)
			var into := movement_velocity.dot(normal)
			if into < 0.0: movement_velocity -= normal*into
		if remaining_seconds < .000001 or movement_velocity.length_squared() < .00000001: return wall
		if iteration == 3: swept_movement_limit_ticks += 1
	return wall

func movement_contact_count() -> int:
	return swept_contact_count if swept_movement_active else get_slide_collision_count()

func _visual_support_points(contacts: PackedVector3Array) -> PackedVector3Array:
	if not road_lookup_active: return super._visual_support_points(contacts)
	var points := PackedVector3Array()
	var world_pose := global_transform
	var local_pose := world_pose.affine_inverse()
	for contact in contacts:
		var at := world_pose*contact
		var value := road_lookup.sample_world(at)
		if not is_finite(value.x): return super._visual_support_points(contacts)
		points.append(local_pose*Vector3(at.x,value.x,at.z))
	return points

func reset_dynamics() -> void:
	Slipstream.DirtyAirWake.reset(self)
	slipstream_sampler.reset()
	_release_road_lookup()
	swept_movement_active = false
	swept_contact_count = 0
	_reset_wall_contacts()
	_reset_visual_grounding()
	speed_mps = 0
	reference_steering_angle = 0.0
	slipstream_target = 0.0
	slipstream_strength = 0.0
	slipstream_drag_reduction = 0.0
	slipstream_speed_fraction = 0.0
	dirty_air_target = 0.0
	dirty_air_strength = 0.0
	velocity = Vector3.ZERO
	contact_drift = Vector3.ZERO
	contact_partners.clear()
