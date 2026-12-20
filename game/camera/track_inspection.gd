extends Camera3D
## Exterior/TV/onboard cameras. PgUp: mounts; PgDn: chase; Left: TV.
const TrackTvCameras = preload("res://game/camera/track_tv_cameras.gd")
const OnboardInstruments = preload("res://game/camera/player_onboard_instruments.gd")
const TV_CAMERA_POSITIONS := [
	# Straightaway shots look out from the infield across the racing surface.
	Vector3(65, 11, 85),
	# Elevated turn shots clear the 12 m sponsor boards, including oblique views.
	Vector3(255, 40, 154),
	Vector3(354, 40, 25),
	Vector3(150, 11, -95),
	Vector3(-150, 11, -95),
	Vector3(-354, 40, -25),
	Vector3(-255, 40, 154),
	Vector3(-70, 11, 85),
]
const TV_SWITCH_ADVANTAGE_M := 45.0
const TV_WALL_SET_CHANCE := 0.10
const TV_SET_LAP_FRACTION := 0.39
const TV_MIN_SHOT_M := 70.0

var target := Vector3(51.79594, 0.45, 129)
var distance := 7.0
var yaw := 0.8
var pitch := 0.35
var follow_player := true
var followed_ai := -1
var tv_mode := false
var tv_camera_index := -1
var tv_set_index := -1
var _tv_next_set := -1
var _tv_subject: Node3D
var _tv_previous_distance := 0.0
var _tv_set_distance := 0.0
var _tv_random := RandomNumberGenerator.new()
var onboard_mode := false
var onboard_index := -1
var _onboard_instruments: OnboardInstruments
# Car-local mounts: roll hoop, nose, rear crash structure (car forward is -Z).
const ONBOARD_MOUNTS := [Vector3(0,1.21,.37),Vector3(0,.4,-2.4),Vector3(0,.4,2.65)]
const TCAM_FOV := 55.0
const TCAM_PITCH := -22.5
const EXTERIOR_MASK := 19
var _vibration_phase := 0.0

func _process(delta: float) -> void:
	_update_instrument_visibility(delta)
	if not current:
		return
	if onboard_mode:
		_update_onboard_camera(delta)
	elif tv_mode:
		_update_tv_camera()
	elif follow_player:
		focus_player()

func _ready() -> void:
	near = .5
	doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	_onboard_instruments = OnboardInstruments.new()
	add_child(_onboard_instruments)
	_onboard_instruments.install(get_parent().get_node("DisplayCar"))
	_update_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and current and not tv_mode and not onboard_mode and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw -= event.relative.x * 0.005
		pitch = clampf(pitch + event.relative.y * 0.005, 0.08, 1.55)
		_update_camera()
		return
	if event is InputEventMouseButton and current and not tv_mode and not onboard_mode and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(2.0, distance * 0.88)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(1600.0, distance / 0.88)
		_update_camera()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.keycode if event.keycode != 0 else event.physical_keycode
	# Cockpit seat controls take precedence over exterior camera shortcuts.
	var cockpit = get_parent().player.get_node("Cockpit")
	if cockpit.active and key in [KEY_2, KEY_4, KEY_6, KEY_8]:
		return
	if event.physical_keycode in [KEY_KP_ADD,KEY_KP_SUBTRACT]:
		key = event.physical_keycode
	var activates_exterior: bool = key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_6, KEY_7, KEY_LEFT, KEY_PAGEUP, KEY_PAGEDOWN, KEY_KP_ADD, KEY_KP_SUBTRACT]
	var director: Node = get_parent().race_director
	if director != null and (activates_exterior or key in [KEY_5, KEY_RIGHT]):
		director.set_enabled(false)
	if activates_exterior:
		var preserve_onboard: bool = current and onboard_mode and key in [KEY_KP_ADD, KEY_KP_SUBTRACT]
		make_current()
		if not preserve_onboard:
			onboard_mode = false
			near = .5
	if not current:
		return
	if key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_6, KEY_7, KEY_PAGEDOWN]:
		fov = 75.0
	match key:
		KEY_1:
			tv_mode = false
			follow_player = false
			target = Vector3.ZERO
			distance = 850.0
			yaw = 0.35
			pitch = 0.9
			var circuit := get_parent().get_node("MileOval")
			if circuit.get("overview_distance") != null:
				distance = circuit.overview_distance
		KEY_2:
			tv_mode = false
			follow_player = false
			target = Vector3(30, 0, 100)
			distance = 170.0
			yaw = 0.0
			pitch = 0.7
			var circuit := get_parent().get_node("MileOval")
			if circuit.get("pit_focus") != null:
				target = circuit.to_global(circuit.pit_focus)
		KEY_3:
			tv_mode = false
			follow_player = false
			target = Vector3(322, 0, 0)
			distance = 90.0
			yaw = -1.57
			pitch = 0.25
			var circuit := get_parent().get_node("MileOval")
			if circuit.get("bank_focus") != null:
				target = circuit.to_global(circuit.bank_focus)
		KEY_4, KEY_PAGEDOWN:
			tv_mode = false
			if key == KEY_4 and not get_parent().spectator_mode:
				followed_ai = -1
			follow_player = true
			distance = 7.0
			yaw = 0.8
			pitch = 0.35
			focus_player()
		KEY_6, KEY_7:
			tv_mode = false
			var count: int = get_parent().ai_cars.size()
			if count == 0:
				return
			if followed_ai < 0:
				followed_ai = 0 if key == KEY_6 else mini(1,count-1)
			else:
				followed_ai = posmod(followed_ai+(-1 if key == KEY_6 else 1),count)
			follow_player = true
			distance = 12.0
			pitch = .45
			focus_player()
		KEY_PAGEUP:
			tv_mode = false
			follow_player = false
			onboard_mode = true
			onboard_index = posmod(onboard_index+1,ONBOARD_MOUNTS.size())
			near = .025
			fov = TCAM_FOV if onboard_index == 0 else 75.0
		KEY_LEFT:
			_activate_tv()
		KEY_KP_ADD, KEY_KP_SUBTRACT:
			_cycle_tv_subject(1 if key == KEY_KP_ADD else -1)
	_update_camera()

func _update_camera() -> void:
	_update_instrument_visibility()
	if onboard_mode:
		_update_onboard_camera()
		return
	if tv_mode:
		_update_tv_camera()
		return
	var previous_position := global_position
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	var up := Vector3.UP
	if follow_player:
		var pose := _subject_render_pose(followed_subject())
		offset = pose.basis * offset
		up = pose.basis.y
	global_position = target + offset
	look_at(target,up)
	_reset_doppler_after_cut(previous_position)

func _update_onboard_camera(delta := 0.0) -> void:
	var previous_position := global_position
	var subject := followed_subject()
	var pose := _subject_render_pose(subject)
	var visual := subject.get_node("Visual") as Node3D
	var mount := Transform3D(Basis.IDENTITY,ONBOARD_MOUNTS[onboard_index])
	if onboard_index == 0:
		# Sub-degree roll-hoop vibration. Stay still on the grid and let
		# suspension travel and banking come through the visual transform.
		var speed := clampf(absf(subject.speed_mps) / 100.0, 0.0, 1.0)
		_vibration_phase = fmod(_vibration_phase + delta * TAU * (6.0 + 5.0 * speed), TAU * 10)
		var amplitude := speed * (.09 if subject.get("surface_name") == "grass" else .035)
		var vibration := amplitude * (sin(_vibration_phase) + .4 * sin(1.7 * _vibration_phase))
		mount.basis = Basis(Vector3.RIGHT,deg_to_rad(TCAM_PITCH + vibration))
		_onboard_instruments.transform = mount.affine_inverse()
	elif onboard_index == 2:
		mount.basis = Basis(Vector3.UP,PI)
	global_transform = pose * visual.transform * mount
	_reset_doppler_after_cut(previous_position)

func tcam_active() -> bool:
	return current and onboard_mode and onboard_index == 0

func _update_instrument_visibility(delta := 0.0) -> void:
	var subject := followed_subject() if tcam_active() else null
	var mask := EXTERIOR_MASK
	if subject != null:
		mask |= OnboardInstruments.INSTRUMENT_LAYER
	if subject == null or not subject.human_controlled:
		mask |= OnboardInstruments.EXTERIOR_DASH_LAYER
	cull_mask = mask
	_onboard_instruments.update_view(subject, delta)

func _reset_doppler_after_cut(previous_position: Vector3) -> void:
	# A view cut is not listener motion; discard its impossible velocity.
	if global_position.distance_to(previous_position) > 25.0:
		doppler_tracking = Camera3D.DOPPLER_TRACKING_DISABLED
		doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP

func followed_subject() -> Node3D:
	if followed_ai >= 0 and followed_ai < get_parent().ai_cars.size():
		return get_parent().ai_cars[followed_ai]
	if get_parent().spectator_mode and not get_parent().ai_cars.is_empty():
		return get_parent().ai_cars[0]
	return get_parent().get_node("DisplayCar")

func show_subject(subject: Node3D, mount: int = -1) -> void:
	var keep_set := current and tv_mode
	followed_ai = get_parent().ai_cars.find(subject)
	get_parent().get_node("DisplayCar/Cockpit").deactivate()
	make_current()
	if mount < 0:
		_activate_tv(keep_set)
	else:
		tv_mode = false
		follow_player = false
		onboard_mode = true
		onboard_index = clampi(mount, 0, ONBOARD_MOUNTS.size() - 1)
		near = .025
		fov = TCAM_FOV if onboard_index == 0 else 75.0
		_update_camera()

func focus_player() -> void:
	var subject := followed_subject()
	target = _subject_render_pose(subject) * Vector3(0, .45, 0)
	_update_camera()

func _subject_render_pose(subject: Node3D) -> Transform3D:
	var smoothing := subject.get_node_or_null("AIMotionSmoothing")
	return smoothing.render_pose() if smoothing != null else subject.global_transform

func _activate_tv(keep_set := false) -> void:
	onboard_mode = false
	near = .5
	tv_mode = true
	follow_player = false
	tv_camera_index = -1
	if not keep_set:
		tv_set_index = -1
	fov = 42.0
	_update_tv_camera(true)

func _cycle_tv_subject(direction: int) -> void:
	var ordered := _tv_ordered_cars()
	if ordered.is_empty():
		return
	var current_subject := followed_subject()
	var index := ordered.find(current_subject)
	if index < 0:
		index = 0 if direction < 0 else -1
	var selected: Node3D = ordered[posmod(index+direction,ordered.size())]
	followed_ai = get_parent().ai_cars.find(selected)
	if onboard_mode:
		_update_onboard_camera()
	else:
		_activate_tv(tv_mode)

func _tv_ordered_cars() -> Array:
	var parent := get_parent()
	var ordered: Array = parent.field_cars().duplicate()
	# Include pit-lane and stalled cars; completed laps do not affect cycling.
	if parent.race_control != null:
		var offsets: Dictionary = {}
		for car in ordered:
			offsets[car] = parent.race_control.position_of(car)
		ordered.sort_custom(func(a, b):
			if not is_equal_approx(offsets[a],offsets[b]):
				return offsets[a] < offsets[b]
			return a.get_instance_id() < b.get_instance_id())
	return ordered

func _ordered_cars() -> Array:
	var parent := get_parent()
	if parent.lap_timing != null:
		var ordered: Array = []
		for entry in parent.lap_timing.track_order():
			ordered.append(entry.car)
		return ordered
	return parent.field_cars()

func followed_position() -> int:
	var index := _ordered_cars().find(followed_subject())
	return index + 1 if index >= 0 else 0

func _update_tv_camera(force_switch := false) -> void:
	var subject := followed_subject()
	if not is_instance_valid(subject):
		return
	var track: Node3D = get_parent().get_node("MileOval")
	var subject_pose := _subject_render_pose(subject)
	var speed: float = absf(float(subject.get("speed_mps"))) if subject.get("speed_mps") != null else 0.0
	_frame_tv(track, subject, subject_pose, speed, force_switch)

func _frame_tv(track: Node3D, subject: Node3D, subject_pose: Transform3D, speed: float, force_switch: bool) -> void:
	var local_subject := track.to_local(subject_pose.origin)
	var broadcast := track.get("tv_cameras") as TrackTvCameras
	var eye: Vector3
	var lead_seconds := .12
	var framing_lift := 0.0
	if broadcast != null:
		eye = _broadcast_eye(broadcast, subject, local_subject, force_switch)
		lead_seconds = 0.0 if tv_set_index == broadcast.wall_set_index else .06
		var shot: Array = broadcast.sets[tv_set_index][tv_camera_index]
		if shot.size() > 3:
			framing_lift = shot[3]
	else:
		eye = _nearest_tv_eye(track, local_subject, force_switch)
	var previous_position := global_position
	global_position = track.to_global(eye)
	var lead := -subject_pose.basis.z * clampf(speed*lead_seconds,0.0,12.0)
	target = subject_pose.origin + lead + Vector3.UP*.7
	look_at(target + Vector3.UP*framing_lift)
	_reset_doppler_after_cut(previous_position)

func _pick_tv_set(broadcast: TrackTvCameras, previous_set := -1) -> int:
	var wall_set := broadcast.wall_set_index
	if wall_set >= 0 and previous_set != wall_set and _tv_random.randf() < TV_WALL_SET_CHANCE:
		return wall_set
	var choices: Array[int] = []
	for i in range(broadcast.sets.size()):
		if i != wall_set and i != previous_set:
			choices.append(i)
	if choices.is_empty():
		return maxi(previous_set, 0)
	return choices[_tv_random.randi_range(0, choices.size()-1)]

func _at_tv_set_cut(broadcast: TrackTvCameras, at: float, advance: float) -> bool:
	var lap := broadcast.lap_length_m
	if tv_set_index == broadcast.wall_set_index:
		# Let the wall camera finish the pass before switching away.
		var cut := broadcast.cut_distance(tv_set_index, broadcast.shot_index(tv_set_index, at))
		var incoming_shot := broadcast.shot_index(_tv_next_set, cut)
		var next_shot: int = (incoming_shot+1)%broadcast.sets[_tv_next_set].size()
		var until_next := fposmod(broadcast.cut_distance(_tv_next_set, next_shot)-cut, lap)
		return fposmod(at-cut, lap) < advance and until_next >= TV_MIN_SHOT_M
	var cut := broadcast.cut_distance(_tv_next_set, broadcast.shot_index(_tv_next_set, at))
	var outgoing_cut := broadcast.cut_distance(tv_set_index, tv_camera_index)
	return fposmod(at-cut, lap) < advance and fposmod(cut-outgoing_cut, lap) >= TV_MIN_SHOT_M

func _broadcast_eye(broadcast: TrackTvCameras, subject: Node3D, local_subject: Vector3, force_switch: bool) -> Vector3:
	var at := broadcast.lap_distance(local_subject)
	if tv_set_index < 0:
		tv_set_index = _pick_tv_set(broadcast)
	if force_switch or subject != _tv_subject:
		_tv_next_set = -1
		_tv_set_distance = 0.0
	elif at != _tv_previous_distance:
		# Ignore jumps and backwards motion when deciding to change broadcast sets.
		var advance := fposmod(at-_tv_previous_distance, broadcast.lap_length_m)
		if advance < 100.0:
			_tv_set_distance += advance
			if _tv_next_set < 0 and _tv_set_distance >= broadcast.lap_length_m*TV_SET_LAP_FRACTION:
				_tv_next_set = _pick_tv_set(broadcast, tv_set_index)
			if _tv_next_set >= 0 and _at_tv_set_cut(broadcast, at, advance):
				tv_set_index = _tv_next_set
				_tv_next_set = -1
				_tv_set_distance = 0.0
	_tv_subject = subject
	_tv_previous_distance = at
	tv_camera_index = broadcast.shot_index(tv_set_index, at)
	var shot: Array = broadcast.sets[tv_set_index][tv_camera_index]
	var eye: Vector3 = shot[1]
	if tv_set_index == broadcast.wall_set_index:
		fov = broadcast.WALL_FOV
	else:
		fov = clampf(rad_to_deg(2.0*atan(float(shot[2])/(2.0*maxf(eye.distance_to(local_subject), 1.0)))), 6.0, 62.0)
	return eye

func _nearest_tv_eye(track: Node3D, local_subject: Vector3, force_switch: bool) -> Vector3:
	var positions: Array[Vector3] = []
	if track.get("camera_positions") != null:
		for p in track.camera_positions:
			positions.append(Vector3(p[0],p[1],p[2]))
	else:
		positions.assign(TV_CAMERA_POSITIONS)
	var best_index := 0
	var best_distance := INF
	for i in range(positions.size()):
		var candidate_distance := Vector2(positions[i].x-local_subject.x,positions[i].z-local_subject.z).length()
		if candidate_distance < best_distance:
			best_distance = candidate_distance
			best_index = i
	if not force_switch and tv_camera_index >= 0:
		var active: Vector3 = positions[tv_camera_index]
		var active_distance := Vector2(active.x-local_subject.x,active.z-local_subject.z).length()
		if active_distance <= best_distance + TV_SWITCH_ADVANTAGE_M:
			best_index = tv_camera_index
	tv_camera_index = best_index
	return positions[tv_camera_index]
