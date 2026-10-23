extends "res://game/ai/icr2_driver.gd"
var speed_calls := 0
var steering_calls := 0

func _drive_step(delta: float) -> void:
	_advance_traffic(delta)
	traffic_cache_valid = true
	_update_driving_plan(Vector3.ZERO,delta)

func _planned_speed() -> float:
	speed_calls += 1
	return 70.0

func _pit_exit_speed() -> float:
	return _planned_speed()

func _sample_steering_curvature(_position: Vector3) -> float:
	steering_calls += 1
	return .01
