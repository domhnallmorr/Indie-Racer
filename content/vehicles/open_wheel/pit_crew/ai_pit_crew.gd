extends "res://content/vehicles/open_wheel/pit_crew/pit_marker.gd"
## Cosmetic animation in stall coordinates, driven by the assigned AI car.

const GUIDE_STANDBY := Vector3(-1.6, 0, -1.35)
const COMPACT_GUIDE_STANDBY := Vector3(-0.75, 0, 0.7)
const FUEL_STANDBY := Vector3(-3.65, 0, 0.1) - GUIDE_OFFSET
const FUEL_WORK := Vector3(-1.65, 0, 0.1) - GUIDE_OFFSET
const FUELER_HEIGHT := 1.15
const FUEL_MOVE_SECONDS := 0.6
const TYRE_MOVE_SECONDS := 1.5
const RELEASE_CLEAR_SECONDS := 0.15

var driver
var compact_stall := false
var guide_signal_position: Vector3
var fueler: Sprite3D
var wheel_positions: Array[Vector3] = []

func _ready() -> void:
	super._ready()
	guide_signal_position = guide.position
	fueler = _add_figure("Fueler", CHANGER_REGIONS[0], FUELER_HEIGHT, FUEL_STANDBY)
	for changer in tyre_changers:
		wheel_positions.append(changer.position)
	_update_crew()

func _process(delta: float) -> void:
	_update_crew()
	super._process(delta)

func _update_crew() -> void:
	var state = driver.car.player_state
	var active: bool = not driver.car.get_meta("retired", false)
	var servicing: bool = active and state.pit_stall_state == state.StallState.SERVICING
	var elapsed: float = state.service_duration_seconds - state.service_remaining if servicing else 0.0
	var remaining: float = state.service_remaining if servicing else 0.0
	var guide_amount := 0.0
	if active and driver.mode == driver.Mode.PIT_ENTRY:
		var offset: Vector3 = driver.car.global_position - driver.pit_box_pose.origin
		guide_amount = 1.0 - smoothstep(8.0, 25.0, Vector2(offset.x, offset.z).length())
	elif active and wave_remaining > 0.0:
		guide_amount = smoothstep(0.0, WAVE_SECONDS, wave_remaining)
	elif servicing:
		guide_amount = maxf(1.0 - smoothstep(0.0, 0.5, elapsed),
			smoothstep(0.0, 0.45, elapsed) * (1.0 - smoothstep(0.0, 0.6, remaining)))
	var guide_standby := COMPACT_GUIDE_STANDBY if compact_stall else GUIDE_STANDBY
	guide.position = guide_signal_position + guide_standby * (1.0 - guide_amount)

	var fuel_amount := 0.0
	if servicing and state.service_target_fuel > state.service_initial_fuel:
		fuel_amount = smoothstep(0.0, FUEL_MOVE_SECONDS, minf(elapsed, remaining - RELEASE_CLEAR_SECONDS))
	var fuel_bob := sin(elapsed * 8.0) * 0.04 * fuel_amount
	fueler.position = FUEL_STANDBY.lerp(FUEL_WORK, fuel_amount) + Vector3.UP * (FUELER_HEIGHT * 0.5 + fuel_bob)

	var tyre_amount := 0.0
	if servicing and state.service_change_tyres:
		var tyre_remaining := minf(remaining - RELEASE_CLEAR_SECONDS, state.TYRE_SERVICE_SECONDS - elapsed)
		tyre_amount = smoothstep(0.0, TYRE_MOVE_SECONDS, minf(elapsed, tyre_remaining))
	for i in range(tyre_changers.size()):
		var wheel := wheel_positions[i] + GUIDE_OFFSET
		var foot := wheel
		if wheel.x > 0.0:
			# Reach the lane-side wheels around the nose or tail of the car.
			var end_z := signf(wheel.z) * (3.15 if compact_stall else 3.6)
			var standby := Vector3(-3.6, wheel.y, end_z)
			var corner := Vector3(wheel.x, wheel.y, end_z)
			foot = standby.lerp(corner, minf(tyre_amount / 0.7, 1.0))
			foot = foot.lerp(wheel, maxf((tyre_amount - 0.7) / 0.3, 0.0))
		else:
			foot.x = lerpf(-3.6, wheel.x, tyre_amount)
		foot.y += sin(elapsed * 23.0 + i) * 0.05 * tyre_amount
		tyre_changers[i].position = foot - GUIDE_OFFSET

func _update_facing() -> void:
	super._update_facing()
	var camera := get_viewport().get_camera_3d()
	if camera != null and fueler != null:
		var toward_car := camera.global_basis.x.dot(to_global(-GUIDE_OFFSET) - fueler.global_position) > 0.0
		fueler.flip_h = not toward_car
