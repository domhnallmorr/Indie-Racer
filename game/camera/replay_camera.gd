extends "res://game/camera/track_inspection.gd"
## Share track-authored TV shots and mounts, but keep the live director's
## subject, camera cuts and onboard instruments completely separate.
const CarTrace = preload("res://game/race/replay_car.gd")
enum View { TV, CHASE, TCAM, NOSE, REAR }
const LABELS := ["Trackside TV", "Chase", "T-cam", "Nose", "Rear"]
var track: Node3D

func _ready() -> void:
	# Only the replay playhead drives this camera.
	process_mode = Node.PROCESS_MODE_DISABLED
	far = 3000.0
	track = get_parent().get_node("MileOval")
	_onboard_instruments = OnboardInstruments.new()
	add_child(_onboard_instruments)
	_onboard_instruments.install(get_parent().player)

func release_subject() -> void:
	_onboard_instruments.update_view(null, 0.0)

func frame_car(trace: CarTrace, view: int, cut: bool) -> void:
	var interior := view == View.TCAM and not trace.entry.is_empty()
	cull_mask = EXTERIOR_MASK | OnboardInstruments.EXTERIOR_DASH_LAYER
	if interior:
		cull_mask |= OnboardInstruments.INSTRUMENT_LAYER
		if trace.car.human_controlled:
			cull_mask &= ~OnboardInstruments.EXTERIOR_DASH_LAYER
	_onboard_instruments.update_view(trace.car if interior else null, 0.0, trace.steer)
	var pose := trace.pose
	near = .025 if view >= View.TCAM else .5
	match view:
		View.TV:
			fov = 42.0
			_frame_tv(track, trace.car, pose, absf(trace.speed), cut)
		View.CHASE:
			fov = 52.0
			global_position = pose * Vector3(0, 2.0, 7.3)
			look_at(pose * Vector3(0, .35, -4.0), pose.basis.y)
		_:
			fov = TCAM_FOV if view == View.TCAM else 75.0
			var mount := Transform3D(Basis.IDENTITY, ONBOARD_MOUNTS[view - View.TCAM])
			if view == View.TCAM:
				mount.basis = Basis(Vector3.RIGHT, deg_to_rad(TCAM_PITCH))
				if trace.entry.is_empty():
					# Clear the pace car roof and roof lights.
					mount.origin = Vector3(0, 1.85, -.6)
					mount.basis = Basis(Vector3.RIGHT, deg_to_rad(-12.0))
				_onboard_instruments.transform = mount.affine_inverse()
			elif view == View.REAR:
				mount.basis = Basis(Vector3.UP, PI)
			global_transform = pose * mount
