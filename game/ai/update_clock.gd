@static_unload
extends RefCounted
## AI work uses elapsed simulation time, independently of the player's physics rate.
## 30 Hz is an explicit evaluation setting; normal play remains at 60 Hz.
static var rate_hz := 30 if "--ai-hz=30" in OS.get_cmdline_user_args() else (120 if "--ai-hz=120" in OS.get_cmdline_user_args() else 60)
var pending := 0.0
var phase := 0.0

static func physics_hz() -> int:
	return mini(rate_hz,Engine.physics_ticks_per_second)

func advance(delta: float) -> float:
	pending += delta
	phase += delta
	var interval := 1.0/rate_hz
	if phase+1e-9 < interval: return 0.0
	phase = maxf(0.0,phase-interval)
	if phase >= interval: phase = fposmod(phase,interval)
	var step := pending
	pending = 0.0
	return step
