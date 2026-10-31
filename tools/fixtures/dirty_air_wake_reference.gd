@static_unload
extends RefCounted
## Dirty air follows the source's actual recent trajectory, independently of tow.
## Bounded, distance-spaced history lives on the source and dies with it.
const HISTORY := &"dirty_air_path_history_reference"
const SAMPLE_DISTANCE_M := 1.5
const HISTORY_LENGTH_M := 90.0

static func reset(car) -> void:
	if car.has_meta(HISTORY): car.remove_meta(HISTORY)

static func record(car) -> void:
	var pose: Transform3D = car.global_transform
	var frame := Engine.get_physics_frames()
	var state: Dictionary = car.get_meta(HISTORY,{})
	if not state.is_empty():
		var seconds := float(frame-int(state.frame))/maxf(1,Engine.physics_ticks_per_second)
		# Never connect a teleport, session reset, long absence or track change.
		var maximum_step := maxf(10.0,car.slipstream_forward_speed()*maxf(0,seconds)*3.0+5.0)
		if seconds < 0 or seconds > .5 or state.track != car.track.get_instance_id() or pose.origin.distance_to(state.pose.origin) > maximum_step:
			state = {}
	if state.is_empty():
		state = {"points":[pose],"distances":[0.0],"pose":pose,"frame":frame,"track":car.track.get_instance_id()}
	else:
		var points: Array = state.points
		var distances: Array = state.distances
		var step: float = pose.origin.distance_to(points[-1].origin)
		if step >= SAMPLE_DISTANCE_M:
			points.append(pose)
			distances.append(float(distances[-1])+step)
			while points.size()>2 and float(distances[-1])-float(distances[1]) > HISTORY_LENGTH_M:
				points.pop_front()
				distances.pop_front()
		state.pose = pose
		state.frame = frame
	car.set_meta(HISTORY,state)

static func source_pose(car, follower: Vector3) -> Transform3D:
	# Express the curved trail in the existing native wake kernel's local frame:
	# longitudinal separation is distance travelled; lateral/height separation
	# and heading come from the trail at the follower, not the source's new heading.
	var current: Transform3D = car.global_transform
	var state: Dictionary = car.get_meta(HISTORY,{})
	if state.is_empty() or state.points.size()<2: return current
	var points: Array = state.points
	var distances: Array = state.distances
	var total: float = float(distances[-1])+current.origin.distance_to(points[-1].origin)
	var best := INF
	var result := current
	for i in range(points.size()):
		var a: Transform3D = points[i]
		var b: Transform3D = points[i+1] if i+1<points.size() else current
		var segment := b.origin-a.origin
		var length := segment.length()
		if length < .001: continue
		var forward := segment/length
		var fraction := clampf((follower-a.origin).dot(segment)/(length*length),0,1)
		var centre := a.origin+segment*fraction
		var error := follower.distance_squared_to(centre)
		if error >= best: continue
		best = error
		var right := forward.cross(a.basis.y).normalized()
		var up := right.cross(forward).normalized()
		var behind := total-(float(distances[i])+length*fraction)
		result = Transform3D(Basis(right,up,-forward),centre+forward*behind)
	return result

