@static_unload
extends RefCounted
## Native per-source trail; dirty air still follows the actual driven path.
const HISTORY := &"dirty_air_path_history"
const NativeAi = preload("res://game/ai/native_ai.gd")

static func reset(car) -> void:
	if car.has_meta(HISTORY): car.remove_meta(HISTORY)
	if NativeAi.verify: load("res://tools/fixtures/dirty_air_wake_reference.gd").reset(car)

static func record(car) -> void:
	if not NativeAi.initialized: NativeAi.initialize()
	var trail = car.get_meta(HISTORY) if car.has_meta(HISTORY) else null
	if trail == null:
		trail = ClassDB.instantiate("IndyDirtyAirTrail")
		car.set_meta(HISTORY,trail)
	# A pause is not a gap in the source car's recent trajectory.
	var frame := Engine.get_physics_frames() - int(car.track.get_meta(&"paused_frames", 0))
	trail.record(car.global_transform,frame,float(Engine.physics_ticks_per_second),car.slipstream_forward_speed(),car.track.get_instance_id())
	if NativeAi.verify: load("res://tools/fixtures/dirty_air_wake_reference.gd").record(car, frame)

static func source_pose(car, follower: Vector3) -> Transform3D:
	var trail = car.get_meta(HISTORY) if car.has_meta(HISTORY) else null
	if trail == null: return car.global_transform
	var result: Transform3D = trail.source_pose(car.global_transform,follower)
	if NativeAi.verify:
		var expected: Transform3D = load("res://tools/fixtures/dirty_air_wake_reference.gd").source_pose(car,follower)
		NativeAi.check_dirty_air_path(result,expected)
	return result

static func sample_count(car) -> int:
	var trail = car.get_meta(HISTORY) if car.has_meta(HISTORY) else null
	return 0 if trail == null else trail.sample_count()
