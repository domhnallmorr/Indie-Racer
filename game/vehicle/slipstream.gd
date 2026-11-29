@static_unload
extends RefCounted
## First-pass tow tuning; distances are between vehicle origins, in metres.
const GROUP := &"slipstream_cars"
const MAX_DRAG_REDUCTION := 0.09
const WAKE_LENGTH_M := 75.0
const BUILD_TIME_S := 0.35
const RELEASE_TIME_S := 0.25
const MAX_FRONT_DOWNFORCE_LOSS := 0.20
const MAX_REAR_DOWNFORCE_LOSS := 0.10
# Reference AI: modest corner-speed cost, not a downforce percentage.
const DEFAULT_AI_MAX_DIRTY_AIR_SPEED_LOSS := 0.03
const NativeAi = preload("res://game/ai/native_ai.gd")
const DirtyAirWake = preload("res://game/vehicle/dirty_air_wake.gd")
# Reusable scratch buffers; sampling is synchronous on the main thread.
static var native_leaders := PackedVector3Array()
static var native_speeds := PackedFloat64Array()

static func strength(follower: Transform3D, follower_speed: float, leader: Transform3D, leader_speed: float, dirty_air := false) -> float:
	NativeAi.initialize()
	if NativeAi.slipstream_kernel == null: return 0.0
	return NativeAi.slipstream_kernel.sample_slipstream(follower.origin,follower.basis.z,follower_speed,PackedVector3Array([leader.origin,leader.basis.x,leader.basis.y,leader.basis.z]),PackedFloat64Array([leader_speed]),1,dirty_air)

static func eligible(car) -> bool:
	return car.physics_ready and car.slipstream_enabled and car.collision_layer != 0 and not car.get_meta("retired",false) and not car.get_meta("pit_ghost",false) and car.player_state != null and not car.player_state.is_in_pit_lane and not car.player_state.is_in_pit_speed_zone

static func sample(car, dirty_air := false) -> float:
	if not NativeAi.initialized: NativeAi.initialize()
	if NativeAi.slipstream_kernel == null:
		return 0.0
	var result := sample_native(car,dirty_air)
	if NativeAi.verify:
		var expected: float = NativeAi.verification_reference.sample(car,dirty_air,load("res://game/vehicle/slipstream.gd"))
		NativeAi.check_slipstream(result,expected)
	return result

static func sample_native(car, dirty_air := false) -> float:
	if not eligible(car) or car.slipstream_forward_speed() <= 20.0:
		return 0.0
	var follower: Transform3D = car.global_transform
	var follower_speed: float = car.slipstream_forward_speed()
	var field: Array[Node] = car.get_tree().get_nodes_in_group(GROUP)
	if native_speeds.size() != field.size():
		native_speeds.resize(field.size())
		native_leaders.resize(field.size()*4)
	var count := 0
	for other in field:
		if other == car or other.track != car.track: continue
		if follower.origin.distance_squared_to(other.global_position) > WAKE_LENGTH_M*WAKE_LENGTH_M: continue
		if not eligible(other): continue
		var pose: Transform3D = other.global_transform
		if dirty_air:
			DirtyAirWake.record(other)
			pose = DirtyAirWake.source_pose(other,follower.origin)
		native_leaders[count*4] = pose.origin
		native_leaders[count*4+1] = pose.basis.x
		native_leaders[count*4+2] = pose.basis.y
		native_leaders[count*4+3] = pose.basis.z
		native_speeds[count] = other.slipstream_forward_speed()
		count += 1
	if count == 0: return 0.0
	return NativeAi.slipstream_kernel.sample_slipstream(follower.origin,follower.basis.z,follower_speed,native_leaders,native_speeds,count,dirty_air)
