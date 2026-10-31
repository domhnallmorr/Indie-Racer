@static_unload
extends RefCounted
## Hold the wake target between searches; car/model smoothing stays at physics rate.
const Tow = preload("res://game/vehicle/slipstream.gd")
# Full-rate control for performance comparisons, not the normal-play default.
static var sample_hz := 120.0 if "--slipstream-hz=120" in OS.get_cmdline_user_args() else 10.0
var target := 0.0
var dirty_air_target := 0.0
var sample_count := 0
var _remaining := 0.0
var _initialized := false
var _phase := -1.0

func update(car, delta: float, dirty_air := false) -> void:
	_remaining -= delta
	# Follower exclusions take effect immediately, without scanning opponents.
	if not Tow.eligible(car) or car.slipstream_forward_speed() <= 20.0:
		Tow.DirtyAirWake.reset(car)
		target = 0.0
		dirty_air_target = 0.0
		_initialized = false
		return
	# Record source geometry even when this car is not itself receiving dirty air.
	# Searches remain at 10 Hz; these bounded path samples follow real movement.
	Tow.DirtyAirWake.record(car)
	if not dirty_air: dirty_air_target = 0.0
	if _initialized and _remaining > 1e-9: return
	target = Tow.sample(car)
	dirty_air_target = Tow.sample(car,true) if dirty_air else 0.0
	sample_count += 1
	var interval := 1.0/sample_hz
	if not _initialized:
		# First target is immediate; subsequent searches are spread across cars.
		# Stable names keep the schedule identical in Rust/GDScript comparisons.
		if _phase < 0.0: _phase = float(posmod(hash(str(car.name)),12)+1)/12.0
		_remaining = interval*_phase
		_initialized = true
	else:
		_remaining += interval
		# A long step needs one current query, never a burst of stale catch-up queries.
		if _remaining <= 1e-9: _remaining = interval

func reset() -> void:
	target = 0.0
	dirty_air_target = 0.0
	sample_count = 0
	_remaining = 0.0
	_initialized = false
