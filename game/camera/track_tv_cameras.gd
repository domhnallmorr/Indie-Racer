extends RefCounted
## Project a car onto the sampled TRK so the source SCR cut distances line up.
const TRACK_UNIT_M := 0.3048 / 6000.0
const WALL_FOV := 56.0
const WALL_CUT_AFTER_M := 18.0

var sets: Array
var lap_length_m: float
var wall_set_index := -1
var _points := PackedVector2Array()
var _distances := PackedFloat64Array()


func _init(banking_file: String, lap_length: float, camera_sets: Array, road_rows: Array = []) -> void:
	sets = camera_sets.duplicate()
	lap_length_m = lap_length
	if banking_file.is_empty():
		# These builders sample the closed TRK ring at uniform stations.
		for i in range(road_rows.size()):
			var row: Array = road_rows[i]
			var outer: Array = row[0]
			var inner: Array = row[-1]
			_points.append(Vector2((outer[0]+inner[0])*.5, (outer[2]+inner[2])*.5))
			_distances.append(lap_length_m*i/(road_rows.size()-1))
		return
	var banking: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(banking_file))
	for sample in banking.samples:
		var outer: Array = sample.outer
		var inner: Array = sample.inner
		_points.append(Vector2((outer[0]+inner[0])*.5, (outer[2]+inner[2])*.5))
		_distances.append(sample.distance_m)
	_points.append(_points[0])
	_distances.append(lap_length_m)


func add_wall_set(geometry: Dictionary, mount_stations: Array[float]) -> void:
	var rows: Array
	for strip in geometry.strips:
		if strip.name == "OuterWall":
			rows = strip.rows
			break
	var shots := []
	for i in range(mount_stations.size()):
		# Hold the current camera through the pass, then cut to the next mount.
		var cut := (mount_stations[i]+WALL_CUT_AFTER_M)/TRACK_UNIT_M
		var next_mount := mount_stations[(i+1)%mount_stations.size()]
		shots.append([cut, _wall_mount(rows, next_mount)])
	wall_set_index = sets.size()
	sets.append(shots)


func _wall_mount(rows: Array, station: float) -> Vector3:
	var index := _distances.bsearch(station)-1
	var fraction := inverse_lerp(_distances[index], _distances[index+1], station)
	# Attach at the concrete's top inside lip. The lens sits on a short
	# bracket on the track side of the catch fence.
	var a: Array = rows[index][2]
	var b: Array = rows[index+1][2]
	var outside: Array = rows[index][3]
	var outward := Vector3(outside[0]-a[0], 0.0, outside[2]-a[2]).normalized()
	var lip := Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]), fraction)
	return lip + Vector3.UP*.35 - outward*.22


func lap_distance(local_position: Vector3) -> float:
	var position := Vector2(local_position.x, local_position.z)
	var nearest := INF
	var distance := 0.0
	for i in range(_points.size()-1):
		var start := _points[i]
		var end := _points[i+1]
		var on_track := Geometry2D.get_closest_point_to_segment(position, start, end)
		var gap := position.distance_squared_to(on_track)
		if gap < nearest:
			nearest = gap
			var segment_length := start.distance_to(end)
			var fraction := start.distance_to(on_track)/segment_length if segment_length > 0.0 else 0.0
			distance = lerpf(_distances[i], _distances[i+1], fraction)
	return fposmod(distance, lap_length_m)


func shot_index(set_index: int, distance: float) -> int:
	var shots: Array = sets[set_index]
	for i in range(shots.size()-1, -1, -1):
		if distance >= cut_distance(set_index, i):
			return i
	return shots.size()-1


func cut_distance(set_index: int, shot: int) -> float:
	return float(sets[set_index][shot][0])*TRACK_UNIT_M
