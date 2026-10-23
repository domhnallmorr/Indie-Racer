extends Node
## Present the 60 Hz AI at the player's current physics time. Only the mesh
## wrapper moves: collision bodies, grounding, timing and planning stay untouched.
## The camera is not render-interpolated, so adding a fractional render tick here
## would itself create relative jitter. Predict only the driver's pending time.
var vehicle: Node3D
var driver: Node
var visual: Node3D
var presentation: Node3D
var before := Transform3D.IDENTITY
var previous := Transform3D.IDENTITY
var current := Transform3D.IDENTITY
var step_seconds := 0.0
var valid_motion := false

func configure(car: Node3D, route_driver: Node) -> void:
	vehicle = car
	driver = route_driver
	visual = car.get_node("Visual")
	presentation = Node3D.new()
	presentation.name = "SmoothedMotion"
	var children := visual.get_children()
	visual.add_child(presentation)
	for child in children:
		if child is Node3D:
			child.reparent(presentation, false)
	reset()

func reset() -> void:
	valid_motion = false
	step_seconds = 0.0
	current = vehicle.global_transform
	previous = current
	presentation.transform = Transform3D.IDENTITY

func begin_step() -> void:
	before = vehicle.global_transform
	# No presentation offset may leak into queries performed during simulation.
	presentation.transform = Transform3D.IDENTITY

func end_step(delta: float) -> void:
	var after := vehicle.global_transform
	var continuous := before.is_equal_approx(current)
	previous = before
	current = after
	step_seconds = delta
	# Grid/pit placement and recovery must snap, never draw a trail across track.
	var distance_limit := maxf(5.0, absf(float(vehicle.get("speed_mps")))*delta*2.0+1.0)
	valid_motion = continuous and delta > 0.0 and before.origin.distance_to(after.origin) <= distance_limit
	valid_motion = valid_motion and before.basis.get_rotation_quaternion().angle_to(after.basis.get_rotation_quaternion()) < PI*.25

func presented_pose(pending_seconds: float) -> Transform3D:
	if not valid_motion or step_seconds <= 0.0:
		return current
	# Never predict more than one AI interval, even during a stall or pause.
	var weight := clampf(pending_seconds/step_seconds, 0.0, 1.0)
	var pose := current
	pose.origin += (current.origin-previous.origin)*weight
	var rotation := previous.basis.get_rotation_quaternion().slerp(current.basis.get_rotation_quaternion(), 1.0+weight)
	pose.basis = Basis(rotation).scaled(current.basis.get_scale())
	return pose

func render_pose() -> Transform3D:
	# Cameras can query this before our render callback without relying on order.
	if not vehicle.global_transform.is_equal_approx(current):
		return vehicle.global_transform
	return presented_pose(driver.update_clock.pending)

func _process(_delta: float) -> void:
	if vehicle == null or driver == null: return
	if not vehicle.global_transform.is_equal_approx(current):
		reset()
		return
	if not valid_motion or driver.update_clock.pending <= 1e-9:
		presentation.transform = Transform3D.IDENTITY
		return
	var pose := render_pose()
	# Keep Visual's local road tilt/height available to the grounding code, while
	# applying the same chassis correction to batches, wheels and tyre lettering.
	presentation.transform = visual.global_transform.affine_inverse()*pose*visual.transform
