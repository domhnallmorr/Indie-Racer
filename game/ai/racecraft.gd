extends RefCounted
## Two-wide planning in track coordinates. Does not modify vehicle physics.
var inner := PackedVector3Array()
var outer := PackedVector3Array()
var inside := PackedVector3Array()
var outside := PackedVector3Array()
var lane := 0.0
var target_lane := 0.0
var state := "clear"
var opponent: Node3D
var draft_leader: Node3D
var draft_line_seeking_enabled := false
var reconsider_inside_exit := true
var forecast_pass_commitment := false
var inside_return_blend_distance_m := 220.0
var tow_pull_out_anticipation_m := .5
var passing_wait_reason := ""
var planning_cache_active := false
var lane_clear_cache := {}
var lateral_cache := {}
var tow_run_car: Node3D
var tow_run_lane := NAN
const TOW_RUN_BUILD_TIMES := [.5,1.0,1.5,2.0,2.5]
const CLOSE_TOW_RUN_BUILD_TIMES := [.25,.5,1.0,1.5,2.0,2.5]
const Slipstream = preload("res://game/vehicle/slipstream.gd")
var committed_s := 0.0
var best_opponent_gap := INF
var no_progress_s := 0.0
var losing_attempt_s := 0.0
var stalled_attempt_s := 0.0
const PASS_SETTLE_S := 2.0
const STALLED_ATTEMPT_S := 3.0
const MIN_PROGRESS_MPS := .2
var cooldown_s := 0.0
var passes := 0
var attempts := 0
var aborted := 0
var nearby: Array[Dictionary] = []
var limiting_car: Node3D
var own := Vector2.ZERO
var enabled := false
var physical_corridor_width := false
var max_lane_offset_m := 0.0
var minimum_passing_separation_m := 0.0
var continuous_outside_lane := false
var quad_oval_turn_one := ""
var inside_clear_run_m := PackedFloat64Array()
var outside_clear_run_m := PackedFloat64Array()
var lane_change_blocked := false
var lane_clear_seconds := 0.0
var corner_id := ""
var corner_lane := 0.0
var corner_regions := PackedStringArray()
var next_corner_indices := PackedInt32Array()
var authored_corners := false
const LANE_RESUME_CLEAR_S := .35
const CORNER_LANE_SETTLE_S := .2
const QUEUE_REPLAN_S := 2.0
var queue_car: Node3D
var queue_seconds := 0.0
var edge_entry_speed_mps := INF
const TUNING_PATH := "res://content/racecraft.json"
const TUNING_DEFAULTS := {
	"draft_line_seeking_enabled": false,
	"reconsider_inside_exit": true,
	"forecast_pass_commitment": false,
	"inside_return_blend_distance_m": 220.0,
	"tow_pull_out_anticipation_m": 0.5,

	"passing_speed_factor": 1.0,
	"road_edge_speed_start_m": 7.0,
	"alongside_gap_m": 4.5,
	"room_status_rear_gap_m": 10.0,
	"nearby_room_gap_m": 20.0,
	"room_status_lateral_m": 1.5,
	"closing_speed_mps": 0.8,
	"passing_status_gap_m": 10.0,
	"passing_commit_min_gap_m": 25.0,
	"passing_commit_max_gap_m": 40.0,
	"passing_pull_out_max_gap_m": INF,
	"passing_tow_reserve_m": INF,
	"passing_clearance_m": 0.0,
	"drafting_follow_max_gap_m": 75.0,
	"passing_abandon_gap_m": 110.0,
	"passing_losing_min_gap_m": 20.0,
	"passing_losing_gap_growth_m": 8.0,
	"passing_losing_duration_s": 3.0,
	"passing_no_progress_s": 50.0,
	"rear_merge_bumper_margin_m": 2.0,
	"rear_merge_settle_s": 0.6,
	"lane_blend_distance_m": 30.0,
	"inside_pass_hold_s": 0.0,
	"green_launch_blend_distance_m": 0.0,
	"collision_guard_gap_m": 9.0,
	"collision_guard_gain": 1.4,
	"green_launch_guard_delay_s": 1.5,
	"green_launch_lane_hold_s": 1.5,
	"green_launch_acceleration_mps2": 5.0,
	"green_launch_acceleration_window_s": 5.0,
	"green_launch_row_delay_s": 0.1,
}
## Shared defaults are loaded from content/racecraft.json. A track can supply
## individual overrides through its ai/racecraft.json file.
var passing_speed_factor := 1.0
var road_edge_speed_start_m := 7.0
var alongside_gap_m := 4.5
var room_status_rear_gap_m := 10.0
var nearby_room_gap_m := 20.0
var room_status_lateral_m := 1.5
var closing_speed_mps := 0.8
var passing_status_gap_m := 10.0
var passing_commit_min_gap_m := 25.0
var passing_commit_max_gap_m := 40.0
var passing_pull_out_max_gap_m := INF
var passing_tow_reserve_m := INF
var passing_clearance_m := 0.0
var drafting_follow_max_gap_m := 75.0
var passing_abandon_gap_m := 110.0
var passing_losing_min_gap_m := 20.0
var passing_losing_gap_growth_m := 8.0
var passing_losing_duration_s := 3.0
var passing_no_progress_s := 50.0
var rear_merge_bumper_margin_m := 2.0
var rear_merge_settle_s := 0.6
var lane_blend_distance_m := 30.0
var inside_pass_hold_s := 0.0
var green_launch_blend_distance_m := 0.0
var collision_guard_gap_m := 9.0
var collision_guard_gain := 1.4
var green_launch_guard_delay_s := 1.5
var green_launch_guard_remaining_s := 0.0
var green_launch_lane_hold_s := 1.5
var green_launch_lane_hold_remaining_s := 0.0
var green_launch_lane := 0.0
var launch_lateral_m := 0.0
var launch_weight := 0.0
var stalemate_car: Node3D
var stalemate_seconds := 0.0
var yielding_car: Node3D
var yield_remaining_s := 0.0
var yield_cooldown_s := 0.0
var green_launch_acceleration_mps2 := 5.0
var green_launch_acceleration_window_s := 5.0
var green_launch_row_delay_s := 0.1
var green_launch_row_delay_remaining_s := 0.0
var green_launch_acceleration_remaining_s := 0.0
var green_launch_speed_cap_mps := INF
const PROJECTION_BLOCK_SIZE := 16
var projection_points := PackedVector2Array()
var projection_blocks: Array[Rect2] = []
var projection_cache: Dictionary = {}

func configure(data: Dictionary, race: PackedVector3Array, overrides: Dictionary = {}, corner_data: Dictionary = {}) -> void:
	enabled = false
	physical_corridor_width = bool(data.get("physical_corridor_width",false))
	max_lane_offset_m = 0.0
	minimum_passing_separation_m = maxf(0.0,float(data.get("minimum_passing_separation_m",0.0)))
	continuous_outside_lane = data.get("continuous_outside_lane",false) == true and minimum_passing_separation_m > 0.0
	_reset_corner_commitment()
	corner_regions.clear()
	next_corner_indices.clear()
	authored_corners = false
	projection_points.clear()
	projection_blocks.clear()
	# Detach on reconfiguration: this cache may be shared by drivers which
	# were configured with the same track geometry.
	projection_cache = {}
	_load_tuning(overrides)
	if data.get("schema_version") != 1 or data.get("units") != "metres":
		return
	var speed_factor = passing_speed_factor
	if not (speed_factor is float or speed_factor is int) or not is_finite(speed_factor) or speed_factor <= 0 or speed_factor > 1.08:
		return
	passing_speed_factor = speed_factor
	for key in ["reference_points", "inner", "outer", "inside", "outside"]:
		if not data.get(key) is Array or data[key].size() != race.size()+1:
			return
		for p in data[key]:
			if not p is Array or p.size() != 3:
				return
			for value in p:
				if not (value is float or value is int) or not is_finite(value):
					return
		if Vector3(data[key][0][0],data[key][0][1],data[key][0][2]).distance_to(Vector3(data[key][-1][0],data[key][-1][1],data[key][-1][2])) > .01:
			return
	for i in range(race.size()):
		var p: Array = data.reference_points[i]
		if race[i].distance_to(Vector3(p[0],p[1],p[2])) > .01:
			return
	inner = _points(data.inner, race.size())
	outer = _points(data.outer, race.size())
	inside = _points(data.inside, race.size())
	outside = _points(data.outside, race.size())
	for i in range(race.size()):
		var width := inner[i].distance_to(outer[i])
		if continuous_outside_lane:
			var outward := Vector2(outer[i].x-inner[i].x,outer[i].z-inner[i].z).normalized()
			var offset := outside[i]-race[i]
			continuous_outside_lane = Vector2(offset.x,offset.z).dot(outward) >= minimum_passing_separation_m
		if width < 10 or inside[i].distance_to(outside[i]) < 5:
			return
		if physical_corridor_width:
			for limit in [inner[i],outer[i],inside[i],outside[i]]:
				max_lane_offset_m = maxf(max_lane_offset_m,race[i].distance_to(limit))
		for point in [inside[i],outside[i],race[i]]:
			var nearest: Vector3 = Geometry3D.get_closest_point_to_segment(point,inner[i],outer[i])
			# A physical corridor may span banked road and a curved apron.
			# Its bounds constrain lateral position; the supported surface need
			# not lie on the straight 3D chord between its two edge heights.
			var error: float = Vector2(point.x-nearest.x,point.z-nearest.z).length() if physical_corridor_width else point.distance_to(nearest)
			if error > .05 or (physical_corridor_width and absf(point.y-nearest.y) > .5):
				return
		projection_points.append(Vector2(race[i].x,race[i].z))
	for first in range(0,race.size(),PROJECTION_BLOCK_SIZE):
		var bounds := Rect2(projection_points[first],Vector2.ZERO)
		for i in range(first,mini(first+PROJECTION_BLOCK_SIZE,race.size())):
			bounds = bounds.expand(projection_points[(i+1)%race.size()])
		projection_blocks.append(bounds)
	_configure_corner_regions(corner_data,race)
	quad_oval_turn_one = str(data.get("quad_oval_turn_one","")) if authored_corners else ""
	_cache_next_corners()
	_cache_passing_clearance(race)
	enabled = true

func _configure_corner_regions(data: Dictionary, race: PackedVector3Array) -> void:
	corner_regions.resize(race.size())
	corner_regions.fill("")
	if not data.is_empty() and _load_corner_regions(data,race):
		authored_corners = true
		return
	if not data.is_empty():
		push_warning("Invalid or stale corner regions; using curvature fallback")
	corner_regions.fill("")
	# Build a stable fallback from road centre, independent of the racing
	# groove's lateral movement. Hysteresis and 50 m of straight retain the
	# commitment across vertex noise. Two laps warm up regions crossing the seam.
	var bends := PackedFloat32Array()
	for i in range(race.size()):
		var a := (inner[posmod(i-12,race.size())]+outer[posmod(i-12,race.size())])*.5
		var b := (inner[i]+outer[i])*.5
		var c := (inner[(i+12)%race.size()]+outer[(i+12)%race.size()])*.5
		var before := Vector2(b.x-a.x,b.z-a.z)
		var after := Vector2(c.x-b.x,c.z-b.z)
		bends.append((after.normalized()-before.normalized()).length()/maxf((before.length()+after.length())*.5,.001))
	var active := false
	var clear_m := 0.0
	for step in range(race.size()*2):
		var i := step%race.size()
		if bends[i] > .0015:
			active = true
			clear_m = 0.0
		elif bends[i] < .0007:
			clear_m += race[i].distance_to(race[posmod(i-1,race.size())])
			if clear_m >= 50.0:
				active = false
		else:
			clear_m = 0.0
		corner_regions[i] = "curve" if active else ""

func _load_corner_regions(data: Dictionary, race: PackedVector3Array) -> bool:
	if data.get("schema_version") != 1 or data.get("units") != "metres" or data.get("reference_point_count") != race.size() or not data.get("regions") is Array or data.regions.is_empty():
		return false
	var names := {}
	for region in data.regions:
		if not region is Dictionary or not region.get("id") is String or region.id.is_empty() or names.has(region.id):
			return false
		names[region.id] = true
		for marker in ["entry","exit"]:
			var index_value = region.get(marker+"_index")
			var point = region.get(marker+"_point")
			if not (index_value is float or index_value is int) or not is_finite(index_value) or index_value != floorf(index_value) or index_value < 0 or index_value >= race.size():
				return false
			if not point is Array or point.size() != 3:
				return false
			for value in point:
				if not (value is float or value is int) or not is_finite(value):
					return false
			if race[int(index_value)].distance_to(Vector3(point[0],point[1],point[2])) > .01:
				return false
		var count := posmod(int(region.exit_index)-int(region.entry_index),race.size())
		if count == 0:
			return false
		for step in range(count):
			var i := (int(region.entry_index)+step)%race.size()
			if not corner_regions[i].is_empty():
				return false
			corner_regions[i] = region.id
	return true

func _cache_next_corners() -> void:
	# Cache the next protected sample, including regions across the lap seam.
	# New tactical choices then need one lookup rather than scanning the track.
	next_corner_indices.resize(corner_regions.size())
	var next := -1
	for step in range(corner_regions.size()*2-1,-1,-1):
		var i := step%corner_regions.size()
		if not corner_regions[i].is_empty():
			next = i
		next_corner_indices[i] = next

func _alongside_for_corner() -> bool:
	for other in nearby:
		if absf(other.gap) <= alongside_gap_m and absf(other.lateral-own.y) > room_status_lateral_m:
			return true
	return false

func is_quad_oval_approach(driver) -> bool:
	if quad_oval_turn_one.is_empty() or not corner_id.is_empty() or next_corner_indices.is_empty():
		return false
	var entry := next_corner_indices[driver.index]
	return entry >= 0 and corner_regions[entry] == quad_oval_turn_one

func _outside_corner_approach(driver) -> bool:
	# A verified full-width outside groove can carry a battle through the
	# turn. The lane change must still finish before the protected bend.
	if continuous_outside_lane:
		return false
	if next_corner_indices.is_empty():
		return false
	var entry := next_corner_indices[posmod(driver.index,next_corner_indices.size())]
	if entry < 0:
		return false
	# Both frontstretch bends have a continuous outside route. Require the
	# normal blend before turn-in, but let the forecast assess overlap into
	# Turn 1 instead of demanding a completed pass before the corner.
	if not quad_oval_turn_one.is_empty() and driver.groove_speed.forecast_ready:
		if is_quad_oval_approach(driver) or (corner_id == quad_oval_turn_one and is_instance_valid(opponent) and target_lane > 0.0):
			return false
	if not corner_id.is_empty():
		return true
	var distance := fposmod(driver.race_distances[entry]-own.x,driver.race_length_m)
	# Reassess an existing attack too, with enough room for a full return.
	var reserve: float = absf(lane)*lane_blend_distance_m+driver.car.speed_mps*(CORNER_LANE_SETTLE_S+1.0)
	return distance <= maxf(reserve,driver.car.speed_mps*6.0)

func _cache_passing_clearance(race: PackedVector3Array) -> void:
	# Distance to the next narrow section, including across the lap seam.
	# Geometry is static: avoid scanning hundreds of points per traffic tick.
	inside_clear_run_m.resize(race.size())
	outside_clear_run_m.resize(race.size())
	for side in [-1,1]:
		var points: PackedVector3Array = inside if side < 0 else outside
		var distances := PackedFloat64Array()
		distances.resize(race.size())
		var clear := 0.0
		for step in range(race.size()*2-1,-1,-1):
			var at := step%race.size()
			var separation := points[at]-race[at]
			clear = 0.0 if Vector2(separation.x,separation.z).length() < minimum_passing_separation_m else clear+race[at].distance_to(race[(at+1)%race.size()])
			if step < race.size(): distances[at] = clear
		if side < 0: inside_clear_run_m = distances
		else: outside_clear_run_m = distances

func passing_path_has_room(driver, candidate: float, wait_s: float = 0.0) -> bool:
	if minimum_passing_separation_m <= 0 or is_zero_approx(candidate):
		return true
	var speed := maxf(8.0,driver.car.speed_mps)
	var horizon := _blend_distance(candidate)+speed*(3.0+wait_s)
	if candidate < 0.0 and inside_pass_hold_s > 0.0:
		# Short inside runs must fit the move out, time to race, and a
		# return before the grooves meet. Once committed, only reserve the
		# remaining move and return. Keep the full outside approach buffer.
		var continuing := is_equal_approx(candidate,target_lane) and not is_zero_approx(lane)
		var move_m := absf(candidate-lane)*_blend_distance(candidate)
		var return_m := absf(candidate)*_return_blend_distance(candidate)
		var hold_s := CORNER_LANE_SETTLE_S if continuing else inside_pass_hold_s
		horizon = move_m+return_m+speed*(hold_s+wait_s)
	var distances: PackedFloat64Array = inside_clear_run_m if candidate < 0 else outside_clear_run_m
	return distances[driver.index] >= minf(horizon,driver.race_length_m)

func _lane_change_fits_before_corner(driver, candidate: float, wait_s: float = 0.0) -> bool:
	if not is_zero_approx(candidate) and not is_equal_approx(candidate,target_lane) and not passing_path_has_room(driver,candidate,wait_s):
		return false
	if candidate > 0.0 and _outside_corner_approach(driver) and not _alongside_for_corner():
		if not driver.has_method("profile_outside_approach_allowed") or not driver.profile_outside_approach_allowed(wait_s):
			return false
	# A gradual return can span a corner from either passing groove. The
	# swept-path/rear-clearance checks still decide whether the move is safe.
	if is_zero_approx(candidate) and maxf(absf(lane),absf(target_lane)) > 0.0 and not _alongside_for_corner():
		return true
	# Preserve an accepted destination, including blends delayed by traffic.
	# Launch release and physical collision/side-room protection remain separate.
	if is_equal_approx(candidate,target_lane) or launch_weight > 0.0 or green_launch_lane_hold_remaining_s > 0.0 or next_corner_indices.is_empty():
		return true
	var index := posmod(driver.index,next_corner_indices.size())
	var entry := next_corner_indices[index]
	if entry < 0:
		return true
	if not corner_regions[index].is_empty():
		return false
	var length: float = driver.race_length_m
	var to_entry := fposmod(driver.race_distances[entry]-driver.race_distances[index],length)
	# own.x is the current projected position, not the coarser path-index hint.
	var progress := fposmod(own.x-driver.race_distances[index]+length*.5,length)-length*.5
	var blend_m := absf(candidate-lane)*_blend_distance(candidate)
	var settle_m := maxf(8.0,driver.car.speed_mps)*CORNER_LANE_SETTLE_S
	return maxf(0.0,to_entry-progress) >= blend_m+settle_m+maxf(8.0,driver.car.speed_mps)*wait_s

func _blend_distance(candidate: float) -> float:
	# Broad inside-to-RACE gaps need a gentler return. Use this distance for
	# both movement and traffic forecasts, including returns through corners.
	return _return_blend_distance(lane) if is_zero_approx(candidate) else lane_blend_distance_m

func _return_blend_distance(from_lane: float) -> float:
	return maxf(lane_blend_distance_m,inside_return_blend_distance_m) if from_lane < 0.0 else lane_blend_distance_m

func _reset_corner_commitment() -> void:
	corner_id = ""
	corner_lane = 0.0

func _update_corner_commitment(driver) -> void:
	if launch_weight > 0.0 or green_launch_lane_hold_remaining_s > 0.0 or corner_regions.is_empty():
		_reset_corner_commitment()
		return
	var region := corner_regions[posmod(driver.index,corner_regions.size())]
	if region != corner_id:
		if reconsider_inside_exit and not corner_id.is_empty() and region.is_empty() and lane < -.5 and is_instance_valid(opponent) and committed_s > PASS_SETTLE_S and not _alongside_for_corner():
			var separation := gap(driver,coordinates(driver,opponent).x)
			# Short chutes cannot satisfy the continuously-straight stall timer.
			# Release a clearly separated, non-gaining attack at corner exit.
			if separation > 12.0 and driver.car.speed_mps-opponent.speed_mps <= MIN_PROGRESS_MPS and (separation > best_opponent_gap+2.0 or no_progress_s > 2.0):
				aborted += 1
				opponent = null
				best_opponent_gap = INF
				no_progress_s = 0.0
				losing_attempt_s = 0.0
				stalled_attempt_s = 0.0
				cooldown_s = maxf(cooldown_s,4.0)
		corner_id = region
		# Preserve the selected destination so an existing safe blend can finish.
		corner_lane = target_lane if not region.is_empty() else 0.0

func _load_tuning(overrides: Dictionary) -> void:
	var values: Dictionary = TUNING_DEFAULTS.duplicate()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	if parsed is Dictionary and parsed.get("schema_version") == 1 and parsed.get("units") == "metres_seconds" and parsed.get("tuning") is Dictionary:
		_merge_tuning(values,parsed.tuning,TUNING_PATH)
	else:
		push_warning("Invalid racecraft defaults; using built-in values")
	_merge_tuning(values,overrides,"track racecraft overrides")
	draft_line_seeking_enabled = values.draft_line_seeking_enabled
	reconsider_inside_exit = values.reconsider_inside_exit
	forecast_pass_commitment = values.forecast_pass_commitment
	inside_return_blend_distance_m = values.inside_return_blend_distance_m
	tow_pull_out_anticipation_m = values.tow_pull_out_anticipation_m
	passing_speed_factor = values.passing_speed_factor
	road_edge_speed_start_m = values.road_edge_speed_start_m
	alongside_gap_m = values.alongside_gap_m
	room_status_rear_gap_m = values.room_status_rear_gap_m
	nearby_room_gap_m = values.nearby_room_gap_m
	room_status_lateral_m = values.room_status_lateral_m
	closing_speed_mps = values.closing_speed_mps
	passing_status_gap_m = values.passing_status_gap_m
	passing_commit_min_gap_m = values.passing_commit_min_gap_m
	passing_commit_max_gap_m = values.passing_commit_max_gap_m
	passing_pull_out_max_gap_m = values.passing_pull_out_max_gap_m
	passing_clearance_m = values.passing_clearance_m
	drafting_follow_max_gap_m = values.drafting_follow_max_gap_m
	passing_abandon_gap_m = values.passing_abandon_gap_m
	passing_losing_min_gap_m = values.passing_losing_min_gap_m
	passing_losing_gap_growth_m = values.passing_losing_gap_growth_m
	passing_losing_duration_s = values.passing_losing_duration_s
	passing_no_progress_s = values.passing_no_progress_s
	rear_merge_bumper_margin_m = values.rear_merge_bumper_margin_m
	rear_merge_settle_s = values.rear_merge_settle_s
	lane_blend_distance_m = values.lane_blend_distance_m
	inside_pass_hold_s = values.inside_pass_hold_s
	green_launch_blend_distance_m = values.green_launch_blend_distance_m
	collision_guard_gap_m = values.collision_guard_gap_m
	passing_tow_reserve_m = minf(collision_guard_gap_m,maxf(alongside_gap_m+2.0,values.passing_tow_reserve_m))
	collision_guard_gain = values.collision_guard_gain
	green_launch_guard_delay_s = values.green_launch_guard_delay_s
	green_launch_lane_hold_s = values.green_launch_lane_hold_s
	green_launch_acceleration_mps2 = values.green_launch_acceleration_mps2
	green_launch_acceleration_window_s = values.green_launch_acceleration_window_s
	green_launch_row_delay_s = values.green_launch_row_delay_s
	if passing_commit_min_gap_m <= 20.0 or passing_commit_max_gap_m <= passing_commit_min_gap_m:
		push_warning("Racecraft pass-entry range must stay above the 20 m lane-crossing reserve; using defaults")
		passing_commit_min_gap_m = TUNING_DEFAULTS.passing_commit_min_gap_m
		passing_commit_max_gap_m = TUNING_DEFAULTS.passing_commit_max_gap_m

func _merge_tuning(values: Dictionary, incoming: Dictionary, source: String) -> void:
	for key in incoming:
		if not TUNING_DEFAULTS.has(key):
			push_warning("Unknown racecraft tuning key %s in %s" % [key,source])
			continue
		var value = incoming[key]
		if TUNING_DEFAULTS[key] is bool:
			if value is bool: values[key] = value
			else: push_warning("Invalid boolean racecraft tuning value for %s in %s" % [key,source])
			continue
		if not (value is float or value is int) or not is_finite(value) or value <= 0 or (key == "passing_speed_factor" and value > 1.08):
			push_warning("Invalid racecraft tuning value for %s in %s" % [key,source])
			continue
		values[key] = float(value)

func begin_green_launch(formation_lane: float, lateral_m: float = NAN, grid_row: int = 0, initial_speed_mps: float = 0.0) -> void:
	_reset_corner_commitment()
	_reset_queue()
	# Formation gaps are deliberately tight. Let the whole field take throttle
	# together in its existing row before converging on RACE. This avoids a
	# side-by-side pair steering into the same groove at the green flag.
	green_launch_guard_remaining_s = green_launch_guard_delay_s
	green_launch_lane_hold_remaining_s = green_launch_lane_hold_s
	green_launch_lane = clampf(formation_lane,-1.0,1.0)
	target_lane = green_launch_lane
	lane = green_launch_lane
	lane_change_blocked = false
	lane_clear_seconds = 0.0
	edge_entry_speed_mps = INF
	launch_weight = 1.0 if is_finite(lateral_m) else 0.0
	launch_lateral_m = lateral_m if is_finite(lateral_m) else 0.0
	# Keep each two-car row together, with a small cumulative release delay for
	# rows behind it. This creates natural field spread without slowing lap pace.
	green_launch_row_delay_remaining_s = maxf(0.0,float(grid_row)*green_launch_row_delay_s)
	green_launch_acceleration_remaining_s = green_launch_acceleration_window_s
	green_launch_speed_cap_mps = maxf(0.0,initial_speed_mps)

func current_lane_choice(driver) -> float:
	# Express position as a RACE-to-PASS blend for tactical bookkeeping. RACE
	# is not track centre, so subtract its lateral coordinate before dividing.
	# Launch steering itself uses the physical track-relative lane below.
	if not enabled:
		return 0.0
	var lateral := coordinates(driver,driver.car).y
	var base_lateral := lane_lateral(driver,0.0,0.0)
	var inside_lateral := lane_lateral(driver,-1.0,0.0)
	var outside_lateral := lane_lateral(driver,1.0,0.0)
	if lateral < base_lateral and inside_lateral < base_lateral-.001:
		return -clampf((base_lateral-lateral)/(base_lateral-inside_lateral),0.0,1.0)
	if lateral > base_lateral and outside_lateral > base_lateral+.001:
		return clampf((lateral-base_lateral)/(outside_lateral-base_lateral),0.0,1.0)
	return 0.0

func track_lane_point(driver, distance: float, lateral_m: float) -> Vector3:
	var at: float = fposmod(driver.race_distances[driver.index]+distance,driver.race_length_m)
	var low: Vector3 = driver._sample_path(inner,driver.race_distances,at)
	var high: Vector3 = driver._sample_path(outer,driver.race_distances,at)
	var half := lateral_half_width(low,high)
	return low.lerp(high,clampf((lateral_m+half)/(half*2.0),0.0,1.0))

func lateral_half_width(low: Vector3, high: Vector3) -> float:
	# Traffic, lane targets and side-room bounds all use horizontal metres
	# from the local midpoint, including on banked and variable-width ovals.
	return maxf(.001,Vector2(high.x-low.x,high.z-low.z).length()*.5)

func _lateral_metres(point: Vector3, low: Vector3, high: Vector3, half: float) -> float:
	var across := Vector2(high.x-low.x,high.z-low.z)
	return Vector2(point.x-low.x,point.z-low.z).dot(across)/(2.0*half)-half

func speed_factor() -> float:
	# Neutral by default: committing to a pass must not create extra pace.
	# Retain the tuning hook for explicit track overrides, not a simulated tow.
	var commitment := maxf(absf(lane),absf(target_lane)) if opponent != null else 0.0
	return lerpf(1.0,passing_speed_factor,commitment)

func traffic_target_name() -> String:
	var target := opponent if is_instance_valid(opponent) else draft_leader
	return str(target.name) if is_instance_valid(target) else ""

func _points(values: Array, count: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in range(count):
		result.append(Vector3(values[i][0],values[i][1],values[i][2]))
	return result

func coordinates(driver, vehicle: Node3D) -> Vector2:
	return _project_vehicle(driver,vehicle).result

func _project_vehicle(driver, vehicle: Node3D) -> Dictionary:
	var p: Vector3 = driver.car.track.to_local(vehicle.global_position)
	var other_driver = vehicle.get_node_or_null("Driver")
	var hint: int = other_driver.index if other_driver != null and other_driver.mode == 2 else -1
	var id := vehicle.get_instance_id()
	var cached: Dictionary = projection_cache.get(id,{})
	if not cached.is_empty() and cached.position == p and cached.hint == hint:
		return cached
	var point := Vector2(p.x,p.z)
	var best := INF
	var best_index := 0
	var best_t := 0.0
	var candidates := PackedInt32Array()
	if hint >= 0:
		for step in range(7):
			candidates.append(posmod(hint+step-3,projection_points.size()))
	else:
		# Seed an exact upper bound from the closest block, then exclude blocks
		# whose bounding rectangle cannot contain a better segment. No approximation.
		var nearest_block := 0
		var nearest_bound := INF
		for block in range(projection_blocks.size()):
			var distance := _block_distance_squared(point,projection_blocks[block])
			if distance < nearest_bound:
				nearest_bound = distance
				nearest_block = block
		var first := nearest_block*PROJECTION_BLOCK_SIZE
		var upper := INF
		for i in range(first,mini(first+PROJECTION_BLOCK_SIZE,projection_points.size())):
			upper = minf(upper,point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,projection_points[i],projection_points[(i+1)%projection_points.size()])))
		# Preserve ascending segment order, including ties at vertices and lap seam.
		for block in range(projection_blocks.size()):
			if _block_distance_squared(point,projection_blocks[block]) <= upper+.001:
				first = block*PROJECTION_BLOCK_SIZE
				for i in range(first,mini(first+PROJECTION_BLOCK_SIZE,projection_points.size())):
					candidates.append(i)
	for i in candidates:
		var a := projection_points[i]
		var b := projection_points[(i+1)%projection_points.size()]
		var t := clampf((point-a).dot(b-a)/maxf(a.distance_squared_to(b),.001),0,1)
		var error := point.distance_squared_to(a.lerp(b,t))
		if error < best:
			best = error
			best_index = i
			best_t = t
	var next := (best_index+1)%projection_points.size()
	var low := inner[best_index].lerp(inner[next],best_t)
	var high := outer[best_index].lerp(outer[next],best_t)
	var half := lateral_half_width(low,high)
	var result := Vector2(lerpf(driver.race_distances[best_index],driver.race_distances[best_index+1],best_t),_lateral_metres(p,low,high,half))
	# At most one exact-position result per observed vehicle. Bound removed cars too.
	if projection_cache.size() >= 128:
		projection_cache.clear()
	var projection := {"position":p,"hint":hint,"result":result,"half_width":half}
	projection_cache[id] = projection
	return projection

func _block_distance_squared(point: Vector2, bounds: Rect2) -> float:
	var closest := point.clamp(bounds.position,bounds.end)
	return point.distance_squared_to(closest)

func gap(driver, s: float) -> float:
	return fposmod(s-own.x+driver.race_length_m*.5,driver.race_length_m)-driver.race_length_m*.5

func update(driver, delta: float) -> void:
	passing_wait_reason = ""
	tow_run_car = null
	tow_run_lane = NAN
	var previous_draft_leader := draft_leader
	draft_leader = null
	if not enabled or driver.mode != 2:
		_reset_corner_commitment()
		_reset_queue()
		return
	committed_s += delta
	cooldown_s = maxf(0,cooldown_s-delta)
	green_launch_guard_remaining_s = maxf(0,green_launch_guard_remaining_s-delta)
	green_launch_lane_hold_remaining_s = maxf(0,green_launch_lane_hold_remaining_s-delta)
	if green_launch_row_delay_remaining_s > 0.0:
		green_launch_row_delay_remaining_s = maxf(0.0,green_launch_row_delay_remaining_s-delta)
	elif green_launch_acceleration_remaining_s > 0.0:
		green_launch_acceleration_remaining_s = maxf(0.0,green_launch_acceleration_remaining_s-delta)
		var launch_acceleration := green_launch_acceleration_mps2
		if driver.car.has_method("available_acceleration"):
			# Meet the speed-dependent envelope smoothly before the timer ends;
			# removing the launch cap must not produce a second acceleration surge.
			var available: float = driver.car.available_acceleration(green_launch_speed_cap_mps)
			var blend := smoothstep(0.0,green_launch_acceleration_window_s,
				green_launch_acceleration_window_s-green_launch_acceleration_remaining_s)
			launch_acceleration = lerpf(minf(launch_acceleration,available),available,blend)
		green_launch_speed_cap_mps += launch_acceleration*delta
	own = coordinates(driver,driver.car)
	nearby.clear()
	for vehicle in driver.rivals:
		if vehicle == driver.car or not is_instance_valid(vehicle) or vehicle.get_meta("pit_ghost",false):
			continue
		if vehicle.global_position.distance_squared_to(driver.car.global_position) > 340*340:
			continue
		var projection := _project_vehicle(driver,vehicle)
		var p: Vector2 = projection.result
		# Keep the existing detection range on narrow roads. On wide sections
		# allow a car half-width beyond the edge at the rival's position.
		if absf(p.y) > maxf(11.0,projection.half_width+1.0):
			continue
		var separation := gap(driver,p.x)
		nearby.append({"car":vehicle,"gap":separation,"lateral":p.y})
	_update_stalemate(driver,delta)
	if launch_weight > 0.0:
		if green_launch_lane_hold_remaining_s > 0.0:
			state = "holding_lane"
			return
		# Release the launch constraint on time, not on an empty neighbouring
		# lane. Normal planning and physical side-room protection take over.
		var launch_m := maxf(lane_blend_distance_m,green_launch_blend_distance_m)
		launch_weight = move_toward(launch_weight,0.0,maxf(8.0,driver.car.speed_mps)*delta/launch_m)
	planning_cache_active = true
	lane_clear_cache.clear()
	lateral_cache.clear()
	if driver.has_method("passing_lane_viable"): driver.groove_speed.begin_planning()
	_update_corner_commitment(driver)
	if is_instance_valid(opponent):
		var separation := gap(driver,coordinates(driver,opponent).x)
		# Once the pull-out settles, a straight-line attempt needs real progress.
		# Ignore corner braking, blends and overlap; never merge through traffic.
		if committed_s > PASS_SETTLE_S and is_equal_approx(lane,target_lane) and corner_id.is_empty() and separation > alongside_gap_m and not _alongside_for_corner() and driver.car.speed_mps-opponent.speed_mps <= MIN_PROGRESS_MPS:
			stalled_attempt_s += delta
		else:
			stalled_attempt_s = 0.0
		if best_opponent_gap == INF or separation < best_opponent_gap-.5:
			best_opponent_gap = separation
			no_progress_s = 0.0
			losing_attempt_s = 0.0
		else:
			no_progress_s += delta
		# Give the pull-out time to settle, then release a persistently losing
		# attack. Close battles and brief corner-to-corner gap changes keep their
		# commitment; returning to RACE still uses the normal clearance checks.
		if committed_s > PASS_SETTLE_S and is_equal_approx(lane,target_lane) and separation > passing_losing_min_gap_m and separation-best_opponent_gap >= passing_losing_gap_growth_m:
			losing_attempt_s += delta
		else:
			losing_attempt_s = 0.0
		if separation < 0 and committed_s > PASS_SETTLE_S and _rear_bumper_clearance(driver,opponent,separation,0.0) > rear_merge_bumper_margin_m:
			passes += 1
			opponent = null
			best_opponent_gap = INF
			no_progress_s = 0.0
			losing_attempt_s = 0.0
			cooldown_s = 2
		# Judge the attempt by sustained gap progress. Instantaneous speed is
		# misleading under corner braking and previously cancelled valid passes.
		# Nearby traffic must not preserve a target that has escaped. The lane
		# checks below independently prevent an unsafe return across a neighbour.
		elif stalled_attempt_s >= STALLED_ATTEMPT_S or losing_attempt_s >= passing_losing_duration_s or (committed_s > PASS_SETTLE_S and separation > passing_abandon_gap_m) or (no_progress_s > passing_no_progress_s and separation > 20):
			aborted += 1
			opponent = null
			best_opponent_gap = INF
			no_progress_s = 0.0
			losing_attempt_s = 0.0
			cooldown_s = 4
	else:
		opponent = null
		stalled_attempt_s = 0.0
		best_opponent_gap = INF
		no_progress_s = 0.0
		losing_attempt_s = 0.0
	var desired := target_lane if opponent != null else (green_launch_lane if green_launch_lane_hold_remaining_s > 0 else 0.0)
	if opponent != null:
		var opponent_gap := gap(driver,coordinates(driver,opponent).x)
		state = "passing_inside" if opponent_gap < passing_status_gap_m and desired < 0 else ("passing_outside" if opponent_gap < passing_status_gap_m and desired > 0 else "closing")
	else:
		state = "clear"
	# Hold the established groove against a committed attacker.  The previous
	# response moved the leading car to the opposite passing groove while the
	# attacker was still behind, which looked like an eager defensive pull to
	# the inside and surrendered the preferred line.  A pass lane is already
	# clear of RACE, so neither car needs an extra defensive lane swap.
	for other in nearby:
		var rival_driver = other.car.get_node_or_null("Driver")
		var closing_speed: float = other.car.speed_mps-driver.car.speed_mps
		var predicted_gap: float = other.gap+closing_speed
		var approaching: bool = other.gap < 0 and other.gap > -room_status_rear_gap_m and closing_speed > closing_speed_mps and predicted_gap > -alongside_gap_m and rival_driver != null and rival_driver.racecraft.opponent == driver.car
		if absf(other.gap) < nearby_room_gap_m or approaching:
			var side: float = other.lateral-own.y
			if approaching:
				side = rival_driver.racecraft.target_lane
			if absf(side) > room_status_lateral_m or approaching:
				# A car in PASS1/PASS2 has 7.5 m of lateral separation from RACE.
				# Keep RACE (or the lane already held). This makes the leader
				# predictable and makes the attacker earn the pass instead of
				# receiving a pre-emptive inside-line concession.
				# The tactical window is retained for the HUD, but it no longer
				# commands a defensive lane change before overlap.
				if opponent == null:
					state = "alongside" if absf(other.gap) < alongside_gap_m else "leaving_room"
	var draft_lane := _draft_follow_lane(driver,previous_draft_leader)
	if is_finite(draft_lane):
		desired = draft_lane
		if opponent != null:
			aborted += 1
			cooldown_s = maxf(cooldown_s,QUEUE_REPLAN_S)
		opponent = null
		best_opponent_gap = INF
		no_progress_s = 0.0
		losing_attempt_s = 0.0
		state = "drafting"
	# Immediate attacks need real closure. A sustained queue is checked below.
	if corner_id.is_empty() and opponent == null and state == "clear" and cooldown_s <= 0:
		var leader: Dictionary = {}
		for other in nearby:
			if other.gap > 0 and other.gap < passing_commit_max_gap_m and absf(other.lateral-own.y) < 5:
				if leader.is_empty() or other.gap < leader.gap:
					leader = other
		if not leader.is_empty():
			# Requested tow-assisted pace is not momentum already gained.
			var closing_speed: float = driver.car.speed_mps-leader.car.speed_mps
			if closing_speed > closing_speed_mps:
				var preferred := -1.0 if leader.lateral > 0 else 1.0
				var candidates := [preferred,-preferred]
				# A leader already off RACE does not require another passing groove.
				if absf(leader.lateral-lane_lateral(driver,0.0,leader.gap)) > 3.1:
					candidates.push_front(0.0)
				for side_choice in candidates:
					var candidate := passing_choice(driver,side_choice,leader.car,leader.gap)
					if not _lane_change_fits_before_corner(driver,candidate):
						continue
					if driver.has_method("passing_lane_viable") and not driver.passing_lane_viable(candidate,leader.car,leader.gap):
						continue
					if leader.gap <= passing_commit_min_gap_m and not _close_pull_out_clear(driver,candidate,lane_lateral(driver,candidate,0),leader):
						continue
					if lane_clear(driver,candidate,leader.car if candidate != 0.0 else null):
						desired = candidate
						begin_pass(leader.car,leader.gap)
						state = "passing_inside" if leader.gap < passing_status_gap_m and desired < 0 else ("passing_outside" if leader.gap < passing_status_gap_m and desired > 0 else "closing")
						break
	desired = _reconsider_queued_pass(driver,desired,delta)
	var profile_can_finish: bool = driver.has_method("profile_outside_approach_allowed") and driver.profile_outside_approach_allowed()
	if maxf(lane,maxf(target_lane,desired)) > 0.0 and _outside_corner_approach(driver) and not _alongside_for_corner() and not profile_can_finish:
		# Buddy/Buhl: a straight-line attempt must not become a solo high-line
		# corner just because it began outside the original pass preview window.
		if opponent != null:
			aborted += 1
		opponent = null
		draft_leader = null
		best_opponent_gap = INF
		no_progress_s = 0.0
		losing_attempt_s = 0.0
		cooldown_s = maxf(cooldown_s,4.0)
		desired = 0.0
		if not corner_id.is_empty() and lane_clear(driver,0.0):
			corner_lane = 0.0
		if state != "leaving_room":
			state = "returning"
	if not corner_id.is_empty():
		desired = corner_lane
		# Release an unused passing groove once the battle has ended. A return
		# may continue through a bend; final clearance and blending apply below.
		if opponent == null and draft_leader == null and launch_weight <= 0.0 and green_launch_lane_hold_remaining_s <= 0.0 and not _alongside_for_corner():
			desired = 0.0
		if state == "clear":
			state = "returning" if is_zero_approx(desired) and absf(lane) > .01 else "corner_hold"
	# Profile selection runs before the final clearance and lane blend.
	if driver.has_method("profile_planner_choice"):
		desired = driver.profile_planner_choice(desired,delta)
	# Release an attack before its path converges with RACE. An occupied
	# return still waits for the normal swept traffic checks; never snap across.
	if not is_zero_approx(desired) and not passing_path_has_room(driver,desired) and not _alongside_for_corner() and lane_clear(driver,0.0):
		desired = 0.0
		opponent = null
		draft_leader = null
		corner_lane = 0.0
		state = "returning"
	# Never cross through another car to return to the ideal line or change lanes.
	# Returns to RACE can span corners while retaining the full traffic checks.
	if desired != target_lane and (not _lane_change_fits_before_corner(driver,desired) or not lane_clear(driver,desired,opponent,draft_leader)):
		desired = target_lane
		state = "holding_lane"
	target_lane = desired
	# Stop immediately if the swept corridor becomes occupied. Resume only
	# after sustained clearance, rather than restarting at every threshold flicker.
	if not is_equal_approx(lane,target_lane) and not lane_clear(driver,target_lane,opponent,draft_leader):
		lane_change_blocked = true
		lane_clear_seconds = 0.0
	elif lane_change_blocked and not is_equal_approx(lane,target_lane):
		lane_clear_seconds += delta
		lane_change_blocked = lane_clear_seconds < LANE_RESUME_CLEAR_S
	else:
		lane_change_blocked = false
		lane_clear_seconds = 0.0
	if lane_change_blocked:
		state = "holding_lane"
	else:
		lane = move_toward(lane,target_lane,maxf(8,driver.car.speed_mps)*delta/_blend_distance(target_lane))
	if opponent == null and state == "clear" and absf(lane) > .01:
		state = "returning"
	if driver.has_method("profile_planner_applied"): driver.profile_planner_applied()
	if driver.has_method("passing_lane_viable"): driver.groove_speed.end_planning()
	planning_cache_active = false
	lane_clear_cache.clear()
	lateral_cache.clear()

func hold_attack(driver) -> bool:
	return opponent != null and (committed_s < PASS_SETTLE_S or not is_equal_approx(lane,target_lane)
		or driver.car.speed_mps-opponent.speed_mps > MIN_PROGRESS_MPS)

func _draft_follow_lane(driver, previous_leader: Node3D) -> float:
	if not corner_id.is_empty():
		return NAN
	# Stay in the wake on a straight (including the final part of its exit),
	# then pull out with enough time for the lane blend at the closing speed.
	# Do not interrupt overlap, a fresh attack, launch or an unfinished pull-out.
	if launch_weight > 0.0 or green_launch_lane_hold_remaining_s > 0.0 or not Slipstream.eligible(driver.car) or driver.car.speed_mps < 45.0:
		return NAN
	if hold_attack(driver) or (opponent != null and gap(driver,coordinates(driver,opponent).x) <= alongside_gap_m):
		return NAN
	if state in ["alongside","leaving_room"]:
		return NAN
	var leader: Dictionary = {}
	for other in nearby:
		if other.gap > alongside_gap_m and other.gap <= minf(drafting_follow_max_gap_m,Slipstream.WAKE_LENGTH_M):
			if leader.is_empty() or other.gap < leader.gap:
				leader = other
	if leader.is_empty() or not Slipstream.eligible(leader.car) or leader.car.speed_mps < 45.0:
		return NAN
	# Use a broad stencil so authored vertex noise does not break a tow.
	var straight := false
	for distance in [0.0,100.0]:
		var a: Vector3 = driver._ahead(distance-25.0)
		var b: Vector3 = driver._ahead(distance)
		var c: Vector3 = driver._ahead(distance+25.0)
		var curvature := ((c-b).normalized()-(b-a).normalized()).length()/25.0
		if curvature < .0015:
			straight = true
	if not straight:
		return NAN
	var leader_driver = leader.car.get_node_or_null("Driver")
	var follow_lane := 0.0
	if leader_driver != null:
		var leader_craft = leader_driver.racecraft
		if leader_craft.launch_weight > 0.0 or not is_equal_approx(leader_craft.lane,leader_craft.target_lane):
			return NAN
		follow_lane = leader_craft.lane
	else:
		var base := lane_lateral(driver,0.0,leader.gap)
		var side := -1.0 if leader.lateral < base else 1.0
		var span := lane_lateral(driver,side,leader.gap)-base
		if absf(span) < .01:
			return NAN
		follow_lane = side*clampf((leader.lateral-base)/span,0.0,1.0)
	# Trial switch: retain tow preparation in the current groove, but do not
	# change grooves just to enter the leader's wake.
	if not draft_line_seeking_enabled and not is_equal_approx(follow_lane,lane):
		return NAN
	var closing := maxf(0.0,driver.car.speed_mps-leader.car.speed_mps)
	var pull_out_s := lane_blend_distance_m/maxf(driver.car.speed_mps,8.0)+rear_merge_settle_s
	var pull_out_gap := collision_guard_gap_m+tow_pull_out_anticipation_m+closing*pull_out_s
	# Pull out before the stopping-distance guard consumes the measured
	# closing speed. Both calculations must use the same braking envelope.
	var braking_room: float = maxf(0.0,driver.car.speed_mps*driver.car.speed_mps-leader.car.speed_mps*leader.car.speed_mps)/(2.0*_traffic_braking(driver))
	pull_out_gap = maxf(pull_out_gap,collision_guard_gap_m+braking_room+closing*.25+tow_pull_out_anticipation_m)
	# Finish a safe tuck-in before reacting to the pace/tow change it creates.
	# Otherwise a rising requested speed can reverse the move halfway through.
	var finishing_follow: bool = previous_leader == leader.car and is_equal_approx(target_lane,follow_lane) and not is_equal_approx(lane,follow_lane)
	if leader.gap <= pull_out_gap and not finishing_follow:
		var can_attack := false
		if driver.has_method("passing_lane_viable"):
			for side_choice in [-1.0,1.0]:
				var candidate := passing_choice(driver,side_choice,leader.car,leader.gap)
				if _lane_change_fits_before_corner(driver,candidate) and driver.passing_lane_viable(candidate,leader.car,leader.gap) and lane_clear(driver,candidate,leader.car):
					can_attack = true
					break
		else:
			can_attack = true
		if can_attack:
			return NAN
		passing_wait_reason = "waiting_for_run"
		# Re-evaluate real tow acceleration before a pull-out. The speed guard
		# can use this forecast only while its escape lane remains clear.
		if _tow_run_conditions(driver,leader.car) and driver.has_method("tow_run_viable"):
			var clear_candidates: Array[float] = []
			for side_choice in [-1.0,1.0]:
				var candidate := passing_choice(driver,side_choice,leader.car,leader.gap)
				if lane_clear(driver,candidate,leader.car) and _close_pull_out_clear(driver,candidate,lane_lateral(driver,candidate,0),leader):
					clear_candidates.append(candidate)
			var hold_times := CLOSE_TOW_RUN_BUILD_TIMES if passing_tow_reserve_m < collision_guard_gap_m else TOW_RUN_BUILD_TIMES
			for hold_s in hold_times:
				for candidate in clear_candidates:
					if _lane_change_fits_before_corner(driver,candidate,hold_s) and driver.tow_run_viable(candidate,leader.car,leader.gap,hold_s):
						tow_run_car = leader.car
						tow_run_lane = candidate
						passing_wait_reason = "building_run"
						break
				if tow_run_car != null:
					break
	if not _lane_change_fits_before_corner(driver,follow_lane) or not lane_clear(driver,follow_lane,null,leader.car):
		return NAN
	draft_leader = leader.car
	return follow_lane

func _traffic_braking(driver) -> float:
	var reference_braking = driver.car.get("braking_limit")
	return maxf(.01,float(reference_braking)*.8) if reference_braking != null else 12.0

func pull_out_gap(driver, leader: Node3D, candidate: float) -> float:
	if passing_tow_reserve_m >= collision_guard_gap_m:
		return passing_pull_out_max_gap_m
	var closing := maxf(0.0,driver.car.speed_mps-leader.speed_mps)
	var blend_s := absf(candidate-lane)*_blend_distance(candidate)/maxf(8.0,driver.car.speed_mps)
	# Keep an anticipation window for an earned run, even if only a short
	# lateral move is needed. Traffic checks still use the actual blend.
	var momentum_room := passing_pull_out_max_gap_m+closing
	var blend_room := alongside_gap_m+2.0+closing*(blend_s+.25)
	var braking_room := passing_tow_reserve_m+closing*.25+closing*closing/(2.0*_traffic_braking(driver))
	return maxf(momentum_room,maxf(blend_room,braking_room)+tow_pull_out_anticipation_m)

func passing_choice(driver, side: float, leader: Node3D, separation: float) -> float:
	if passing_clearance_m <= 0.0 or is_zero_approx(side):
		return side
	var rival = leader.get_node_or_null("Driver")
	var leader_lane: float = rival.racecraft.target_lane if rival != null else 0.0
	var leader_offset := coordinates(driver,leader).y-lane_lateral(driver,leader_lane,separation)
	var fraction := .25
	# Use one stable fraction for the attack. Check the approaching road as
	# well as this station, where the usable width can be quite different.
	for distance in [0.0,separation,90.0,180.0,250.0]:
		var base := lane_lateral(driver,0.0,distance)
		var span := side*(lane_lateral(driver,side,distance)-base)
		if span <= .01:
			return side
		var leader_lateral := lane_lateral(driver,leader_lane,distance)+leader_offset
		fraction = maxf(fraction,(passing_clearance_m+side*(leader_lateral-base))/span)
	return side*minf(1.0,fraction)

func _tow_run_conditions(driver, leader: Node3D) -> bool:
	if not quad_oval_turn_one.is_empty() and not is_quad_oval_approach(driver):
		return false
	if not driver.has_method("tow_run_viable") or not driver.groove_speed.forecast_ready or not driver.groove_speed.attack_forecast_enabled or not driver.groove_speed.tow_run_enabled:
		return false
	if not driver.groove_speed.enabled and not is_finite(passing_pull_out_max_gap_m):
		return false
	if not corner_id.is_empty() or launch_weight > 0 or driver.car.speed_mps < 75 or leader.speed_mps < 75 or lane_change_blocked:
		return false
	if not Slipstream.eligible(driver.car) or not Slipstream.eligible(leader):
		return false
	var rival = leader.get_node_or_null("Driver")
	return rival != null and rival.has_method("tow_run_viable") and rival.racecraft.corner_id.is_empty() and rival.requested_speed >= leader.speed_mps-.25

func _tow_run_guard_allowed(driver, other: Dictionary) -> bool:
	if not _tow_run_conditions(driver,other.car):
		return false
	var candidate := tow_run_lane if tow_run_car == other.car else NAN
	var pulling_out: bool = opponent == other.car and committed_s < PASS_SETTLE_S and (
		not is_equal_approx(lane,target_lane) or (passing_clearance_m > 0.0 and not is_zero_approx(target_lane)))
	if pulling_out:
		# Preserve a fresh pull-out's momentum while separation develops.
		# The physical car can still be moving after a short blend ends.
		candidate = target_lane
	if not is_finite(candidate) or (is_equal_approx(candidate,lane) and not pulling_out):
		return false
	return _lane_change_fits_before_corner(driver,candidate) and lane_clear(driver,candidate,other.car) and _close_pull_out_clear(driver,candidate,lane_lateral(driver,candidate,0),other)

func _front_merge_clear(driver, other: Dictionary, candidate: float) -> bool:
	# Tucking behind a leader is safe only if the whole blend retains the
	# following reserve. Other cars still undergo the ordinary swept-path check.
	var blend_s := absf(candidate-lane)*_blend_distance(candidate)/maxf(driver.car.speed_mps,8.0)
	var closing := maxf(0.0,driver.car.speed_mps-other.car.speed_mps)
	return other.gap-closing*(blend_s+rear_merge_settle_s) > collision_guard_gap_m

func _reset_queue() -> void:
	queue_car = null
	queue_seconds = 0.0

func needs_queue_check(driver, other: Dictionary) -> bool:
	return (opponent == null and other.gap > 0.0 and other.gap <= collision_guard_gap_m+alongside_gap_m
		and absf(other.lateral-own.y) < 3.1 and driver.car.speed_mps-other.car.speed_mps <= closing_speed_mps)

func begin_pass(leader: Node3D, separation: float) -> void:
	_reset_queue()
	draft_leader = null
	tow_run_car = null
	tow_run_lane = NAN
	passing_wait_reason = ""
	opponent = leader
	committed_s = 0.0
	best_opponent_gap = separation
	no_progress_s = 0.0
	losing_attempt_s = 0.0
	stalled_attempt_s = 0.0
	attempts += 1

func _reconsider_queued_pass(driver, desired: float, delta: float) -> float:
	# A car can be speed-limited in its original groove before it has ever
	# selected a passing target. Count only uninterrupted time behind the
	# same car, with the current lane established and no competing manoeuvre.
	if (nearby.is_empty() or not corner_id.is_empty() or launch_weight > 0.0 or green_launch_lane_hold_remaining_s > 0.0
			or not is_equal_approx(lane,desired) or not is_equal_approx(lane,target_lane) or _alongside_for_corner()):
		_reset_queue()
		return desired
	var leader: Dictionary = {}
	for other in nearby:
		if other.gap > 0 and other.gap < passing_commit_max_gap_m and absf(other.lateral-own.y) < 3.1:
			if leader.is_empty() or other.gap < leader.gap:
				leader = other
	if leader.is_empty() or maxf(driver.car.speed_mps,driver.desired_speed_kph/3.6)-leader.car.speed_mps <= closing_speed_mps:
		_reset_queue()
		return desired
	if opponent == null:
		# Don't spend a developing tow at distance or manufacture closure
		# against a leader pulling away. Wait for near-matched speeds at
		# the following reserve, with a sustained surplus in planned pace.
		if (state not in ["clear","drafting"] or driver.car_ghost or tow_run_car != null
				or not needs_queue_check(driver,leader) or driver.car.speed_mps-leader.car.speed_mps < -MIN_PROGRESS_MPS
				or (driver.race_pit_cycle and driver.practice_session.race_control != null and driver.practice_session.race_control.active())):
			_reset_queue()
			return desired
	if queue_car != leader.car:
		queue_car = leader.car
		queue_seconds = 0.0
	queue_seconds = minf(QUEUE_REPLAN_S,queue_seconds+delta)
	# A driver can recognise a queue while recovering, but the normal
	# cooldown must expire before another attempt can start.
	if queue_seconds < QUEUE_REPLAN_S or cooldown_s > 0.0:
		return desired
	# From a passing groove, try RACE before crossing to the opposite side.
	# Include the leader in clearance checks: the new path must actually leave
	# its occupied lane, with enough longitudinal room for the whole pull-out.
	var passing_lane := absf(lane) > .5 or (passing_clearance_m > 0.0 and not is_zero_approx(lane))
	var candidates := [0.0,-signf(lane)] if passing_lane else [-1.0,1.0]
	for side_choice in candidates:
		var candidate := passing_choice(driver,side_choice,leader.car,leader.gap)
		if not _lane_change_fits_before_corner(driver,candidate):
			continue
		if driver.has_method("passing_lane_viable") and not driver.passing_lane_viable(candidate,leader.car,leader.gap):
			continue
		if not _close_pull_out_clear(driver,candidate,lane_lateral(driver,candidate,0),leader):
			continue
		if not lane_clear(driver,candidate):
			continue
		begin_pass(leader.car,leader.gap)
		state = "closing"
		return candidate
	return desired

func _update_stalemate(driver, delta: float) -> void:
	yield_cooldown_s = maxf(0.0,yield_cooldown_s-delta)
	yield_remaining_s = maxf(0.0,yield_remaining_s-delta)
	if is_instance_valid(yielding_car) and yield_remaining_s > 0.0:
		if gap(driver,coordinates(driver,yielding_car).x) < 24.0:
			return
	yielding_car = null
	if yield_cooldown_s > 0.0 or green_launch_acceleration_remaining_s > 0.0:
		stalemate_car = null
		stalemate_seconds = 0.0
		return
	var candidate: Node3D
	for other in nearby:
		# Only the trailing member yields; names break a dead-even tie so both
		# cars cannot progressively slow one another. Hold position laterally.
		var behind: bool = other.gap > .25 or (absf(other.gap) <= .25 and str(driver.car.name) > str(other.car.name))
		if behind and absf(other.gap) < 8.0 and absf(other.lateral-own.y) > room_status_lateral_m and absf(other.car.speed_mps-driver.car.speed_mps) < .5:
			candidate = other.car
			break
	if candidate != stalemate_car:
		stalemate_seconds = 0.0
		stalemate_car = candidate
	if candidate == null:
		return
	stalemate_seconds += delta
	if stalemate_seconds >= 6.0:
		yielding_car = candidate
		yield_remaining_s = 4.0
		yield_cooldown_s = 16.0
		stalemate_seconds = 0.0

func _body_end_extent(car: Node3D, rear: bool) -> float:
	var collider := car.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider != null and collider.shape is BoxShape3D:
		# Cars face local -Z. Include the collider's offset from the car origin.
		var box := collider.shape as BoxShape3D
		return box.size.z*absf(collider.scale.z)*.5+(collider.position.z if rear else -collider.position.z)
	return 2.25

func _rear_bumper_clearance(driver, other: Node3D, separation: float, candidate: float) -> float:
	var blend_s := absf(candidate-lane)*_blend_distance(candidate)/maxf(driver.car.speed_mps,8.0)
	var closing_speed: float = maxf(0.0,other.speed_mps-driver.car.speed_mps)
	return -separation-_body_end_extent(driver.car,true)-_body_end_extent(other,false)-closing_speed*(blend_s+rear_merge_settle_s)

func lane_clear(driver, candidate: float, ignored: Node3D = null, following: Node3D = null) -> bool:
	if not planning_cache_active:
		return _lane_clear(driver,candidate,ignored,following)
	var key := [candidate,ignored.get_instance_id() if is_instance_valid(ignored) else 0,following.get_instance_id() if is_instance_valid(following) else 0]
	if not lane_clear_cache.has(key):
		lane_clear_cache[key] = _lane_clear(driver,candidate,ignored,following)
	return lane_clear_cache[key]

func _lane_clear(driver, candidate: float, ignored: Node3D, following: Node3D) -> bool:
	if not is_zero_approx(candidate) and not is_equal_approx(candidate,target_lane) and not passing_path_has_room(driver,candidate):
		return false
	var destination := lane_lateral(driver,candidate,0)
	for other in nearby:
		if other.car == following and _front_merge_clear(driver,other,candidate):
			continue
		# Returning to RACE after releasing an inside attack is a merge behind
		# traffic. Preserve the full following reserve over the remaining blend.
		if reconsider_inside_exit and lane < 0.0 and is_zero_approx(candidate) and opponent == null and other.gap > 0.0 and _front_merge_clear(driver,other,candidate):
			continue
		# Rear traffic uses bumper clearance over the remaining manoeuvre, not
		# the broad forward planning window. This applies to ignored targets too.
		if other.gap < 0 and _rear_bumper_clearance(driver,other.car,other.gap,candidate) > rear_merge_bumper_margin_m:
			continue
		if other.car == ignored and other.gap > 20:
			continue
		# A rear car continuing on RACE must not pin this car to RACE. Moving
		# away from it increases lateral clearance; it only blocks the manoeuvre
		# if it is already established in, or committed to, the destination lane.
		if other.gap < 0 and absf(other.lateral-destination) > 3.2 and (other.lateral-own.y)*signf(destination-own.y) <= 1.0:
			var rear_driver = other.car.get_node_or_null("Driver")
			var rear_claims_destination := rear_driver != null and absf(rear_driver.racecraft.target_lane-candidate) < .25
			if not rear_claims_destination:
				continue
		var future: float = other.gap+(other.car.speed_mps-driver.car.speed_mps)*2.0
		if other.gap < 0 or (minf(other.gap,future) < 24 and maxf(other.gap,future) > -24):
			if other.lateral > minf(own.y,destination)-3.2 and other.lateral < maxf(own.y,destination)+3.2:
				# A same-line leader is ahead of the manoeuvre, not alongside it.
				# Check this exception only for cars that would otherwise block.
				if not _close_pull_out_clear(driver,candidate,destination,other):
					return false
	return true

func _close_pull_out_clear(driver, candidate: float, destination: float, other: Dictionary) -> bool:
	var minimum_gap := alongside_gap_m+2.0
	if other.gap <= minimum_gap or absf(destination-own.y) < .01:
		return false
	var direction := signf(destination-own.y)
	# Never cross a car already between us and the destination, or merge into
	# an occupied destination. Allow only a car on the lane we are leaving.
	if (other.lateral-own.y)*direction > 1.0 or absf(other.lateral-destination) < 3.2:
		return false
	var other_driver = other.car.get_node_or_null("Driver")
	if other_driver != null and absf(other_driver.racecraft.target_lane-candidate) < .25:
		return false
	var transition_time := maxf(.25,absf(candidate-lane)*_blend_distance(candidate)/maxf(driver.car.speed_mps,8.0))
	var closing_speed := maxf(0.0,driver.car.speed_mps-other.car.speed_mps)
	return other.gap-closing_speed*transition_time > minimum_gap

func lane_lateral(driver, choice: float, distance: float) -> float:
	if not planning_cache_active:
		return _lane_lateral(driver,choice,distance)
	var key := [choice,distance]
	if not lateral_cache.has(key): lateral_cache[key] = _lane_lateral(driver,choice,distance)
	return lateral_cache[key]

func _lane_lateral(driver, choice: float, distance: float) -> float:
	var at: float = fposmod(driver.race_distances[driver.index]+distance,driver.race_length_m)
	var low: Vector3 = driver._sample_path(inner,driver.race_distances,at)
	var high: Vector3 = driver._sample_path(outer,driver.race_distances,at)
	var point := path_point(driver,distance,choice)
	return _lateral_metres(point,low,high,lateral_half_width(low,high))

func path_point(driver, distance: float, choice: float) -> Vector3:
	var base: Vector3 = driver._ahead(distance)
	if absf(choice) < .0001:
		return base
	var at: float = fposmod(driver.race_distances[driver.index]+distance,driver.race_length_m)
	var alternative: Vector3 = driver._sample_path(inside if choice < 0 else outside,driver.race_distances,at)
	return base.lerp(alternative,absf(choice))

func ahead(driver, distance: float, side_bounds: Vector3 = Vector3(INF,INF,INF)) -> Vector3:
	if not enabled or driver.mode != 2:
		return driver._ahead(distance)
	# Sample the committed blend consistently along the preview. Predicting a
	# future blend from target_lane moved the aim point metres in one tick when
	# a move started, stopped or resumed, even though lane itself was continuous.
	var point := path_point(driver,distance,lane)
	if launch_weight > 0.0:
		point = point.lerp(track_lane_point(driver,distance,launch_lateral_m),launch_weight)
	return _leave_side_room(driver,distance,point) if side_bounds.x == INF else _apply_side_room(driver,distance,point,side_bounds)

func _leave_side_room(driver, distance: float, point: Vector3) -> Vector3:
	return _apply_side_room(driver,distance,point,_side_room_bounds(driver))

func _ahead_in_corridor(driver, distance: float, low: Vector3, high: Vector3, side_bounds: Vector3) -> Vector3:
	# Traffic already sampled these edges at this distance. Reuse them for
	# launch positioning and side-room protection as well.
	if not enabled or driver.mode != 2:
		return driver._ahead(distance)
	var point := path_point(driver,distance,lane)
	if launch_weight > 0.0:
		var half := lateral_half_width(low,high)
		point = point.lerp(low.lerp(high,clampf((launch_lateral_m+half)/(half*2.0),0.0,1.0)),launch_weight)
	return clamp_corridor_point(point,low,high,side_bounds)

func _side_room_bounds(driver) -> Vector3:
	# RACE and a passing groove can converge as the ideal line crosses the
	# track. An established neighbour needs physical room even when neither
	# car is changing its lane selection. Preserve their current lateral order.
	var half := lateral_half_width(inner[driver.index],outer[driver.index]) if enabled else 8.0
	var minimum := -half
	var maximum := half
	var alongside := false
	for other in nearby:
		if other.car == draft_leader and _front_merge_clear(driver,other,target_lane):
			continue
		if absf(other.gap) >= 18.0:
			continue
		var side: float = own.y-other.lateral
		if absf(side) < .001:
			continue # Exactly nose-to-tail traffic belongs to the longitudinal guard.
		alongside = true
		# Keep the full clearance throughout overlap and release it continuously
		# over the next nine metres; crossing the old 9 m gate must not snap the
		# steering target back to RACE or create a false tracking-error slowdown.
		# A rear/forward neighbour becoming aligned must release continuously too.
		# The former 1 m lateral cutoff could erase several metres of protection
		# in one tick. Retain the full original constraint from 1 m separation,
		# and progressively introduce it before that threshold is reached.
		var weight := (1.0-smoothstep(9.0,18.0,absf(other.gap)))*smoothstep(0.0,1.0,absf(side))
		if other.gap < 0:
			# Release steering room continuously as the rear car becomes safe to
			# merge ahead of; otherwise this layer would still pin us off RACE.
			var clearance := _rear_bumper_clearance(driver,other.car,other.gap,target_lane)
			weight *= 1.0-smoothstep(0.0,rear_merge_bumper_margin_m,clearance)
		if side > 0:
			minimum = maxf(minimum,lerpf(-half,other.lateral+3.2,weight))
		else:
			maximum = minf(maximum,lerpf(half,other.lateral-3.2,weight))
	return Vector3(minimum,maximum,1.0 if alongside else 0.0)

func _apply_side_room(driver, distance: float, point: Vector3, bounds: Vector3) -> Vector3:
	if bounds.z == 0.0:
		return point
	var at: float = fposmod(driver.race_distances[driver.index]+distance,driver.race_length_m)
	var low: Vector3 = driver._sample_path(inner,driver.race_distances,at)
	var high: Vector3 = driver._sample_path(outer,driver.race_distances,at)
	return clamp_corridor_point(point,low,high,bounds)

func clamp_corridor_point(point: Vector3, low: Vector3, high: Vector3, bounds: Vector3) -> Vector3:
	if bounds.z == 0.0:
		return point
	var half := lateral_half_width(low,high)
	var lateral := _lateral_metres(point,low,high,half)
	# If squeezed from both sides, hold the present physical lane.
	lateral = clampf(lateral,bounds.x,bounds.y) if bounds.x <= bounds.y else own.y
	return low.lerp(high,clampf((lateral+half)/(half*2.0),0,1))

func planner_samples(driver, count: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(count)
	var side_bounds := _side_room_bounds(driver)
	if launch_weight > 0.0 or not enabled or driver.mode != 2 or inside.size() != driver.race.size() or driver.race_length_m <= .001:
		for i in range(count):
			result[i] = ahead(driver,float(i*5-25),side_bounds)
		return result
	# Lookahead is ordered. Walk the line once instead of binary-searching both
	# the ideal and alternate paths independently for every curvature sample.
	var distances: PackedFloat64Array = driver.race_distances
	var points: PackedVector3Array = driver.race
	var origin: float = distances[driver.index]
	var previous: float = fposmod(origin-25,driver.race_length_m)
	var low := 0
	var high := distances.size()-1
	while low+1 < high:
		var middle := (low+high)/2
		if distances[middle] <= previous:
			low = middle
		else:
			high = middle
	for i in range(count):
		var distance := float(i*5-25)
		var at: float = fposmod(origin+distance,driver.race_length_m)
		if at < previous:
			low = 0
		while low+1 < points.size() and distances[low+1] <= at:
			low += 1
		var next := (low+1)%points.size()
		var fraction := clampf((at-distances[low])/maxf(distances[low+1]-distances[low],.001),0,1)
		var point := points[low].lerp(points[next],fraction)
		var choice := lane
		if absf(choice) >= .0001:
			var alternative := inside[low].lerp(inside[next],fraction) if choice < 0 else outside[low].lerp(outside[next],fraction)
			point = point.lerp(alternative,absf(choice))
		if side_bounds.z != 0.0:
			point = clamp_corridor_point(point,inner[low].lerp(inner[next],fraction),outer[low].lerp(outer[next],fraction),side_bounds)
		result[i] = point
		previous = at
	return result

func traffic_speed(driver, request: float) -> float:
	limiting_car = null
	# A legal target does not guarantee the body stays on it. Shed speed early
	# when tracking error consumes the road-edge reserve, retaining lane priority.
	var half_width := lateral_half_width(inner[driver.index],outer[driver.index])
	var edge_start := minf(road_edge_speed_start_m,half_width)
	if physical_corridor_width and minimum_passing_separation_m > 0.0:
		# Edge-following RACE can legitimately use the whole authored car-centre
		# corridor. A fixed central +/-8 m guard mislabels its low apex as an
		# off-road excursion and applies severe braking in a packed field.
		edge_start = half_width
	if absf(own.y) <= edge_start-.15:
		edge_entry_speed_mps = INF
	if absf(own.y) > edge_start:
		if not is_finite(edge_entry_speed_mps):
			edge_entry_speed_mps = maxf(15.0,minf(request,driver.car.speed_mps))
		# Anchor the cap to entry speed. Multiplying the current speed every
		# tick caused maximum braking throughout even a 10 cm tracking overshoot.
		var edge_cap := edge_entry_speed_mps*clampf(1.0-(absf(own.y)-edge_start)*.15,.65,1.0)
		# A genuine departure beyond the car-centre road limit still needs a
		# strong recovery response, independent of the small-overshoot correction.
		if absf(own.y) > (edge_start if physical_corridor_width else half_width)+1.0:
			edge_cap = minf(edge_cap,maxf(15.0,edge_entry_speed_mps*.35))
		if edge_cap < request:
			request = edge_cap
			driver.traffic_reason = "road_edge"
	if green_launch_row_delay_remaining_s > 0.0 or green_launch_acceleration_remaining_s > 0.0:
		request = minf(request,green_launch_speed_cap_mps)
	if green_launch_guard_remaining_s > 0:
		return request
	if is_instance_valid(yielding_car) and yield_remaining_s > 0.0:
		request = minf(request,maxf(0.0,yielding_car.speed_mps-1.5))
		driver.traffic_reason = "stalemate_yield_"+str(yielding_car.name)
	# The current neighbours constrain every preview point identically. Build
	# those bounds once per traffic query, rather than once per opponent.
	var side_bounds := _side_room_bounds(driver)
	for other in nearby:
		if other.gap <= 0 or other.gap > maxf(15,driver.car.speed_mps*3.5):
			continue
		# Judge the actual protected path, including a blocked lane change and
		# side-room correction, rather than an unreachable tactical target.
		var at: float = fposmod(driver.race_distances[driver.index]+other.gap,driver.race_length_m)
		var low: Vector3 = driver._sample_path(inner,driver.race_distances,at)
		var high: Vector3 = driver._sample_path(outer,driver.race_distances,at)
		var target := _ahead_in_corridor(driver,other.gap,low,high,side_bounds)
		var intended := _lateral_metres(target,low,high,lateral_half_width(low,high))
		var current_side: float = own.y-other.lateral
		var intended_side: float = intended-other.lateral
		# Across the double apex RACE can move several metres between cars.
		# Compare the leader's offset from RACE at our station too, but only
		# for a settled outside attack on an AI holding the reference groove.
		# Keep physical separation for overlap, changing lanes and the player.
		if not quad_oval_turn_one.is_empty() and other.car == opponent and other.gap > 9.0 and lane > .9 and is_equal_approx(lane,target_lane) and intended_side >= 3.1:
			var rival = other.car.get_node_or_null("Driver")
			if rival != null and is_zero_approx(rival.racecraft.lane) and is_zero_approx(rival.racecraft.target_lane):
				current_side += lane_lateral(driver,0,other.gap)-lane_lateral(driver,0,0)
		var same_side: bool = current_side*intended_side > 0.0
		var separated: bool = same_side and absf(current_side) >= 3.1 and absf(intended_side) >= 3.1
		# The 3.1 m planning reserve is wider than the 1.85 m car body.
		# During close overlap, corner tracking can consume some of that reserve
		# even though side-room protection keeps the paths apart. Treating this
		# neighbour as a same-lane leader makes both cars brake in alternating
		# ticks as their noses trade places. Require 2.5 m clearance both now
		# and on the protected path, on the same side. At the corridor edge the
		# full planning reserve may not fit, so side-room holds the current lane.
		var protected_overlap: bool = other.gap <= collision_guard_gap_m and side_bounds.z != 0.0 and same_side and absf(current_side) >= 2.5 and absf(intended_side) >= 2.5
		if separated or protected_overlap:
			continue
		# Retain the short-gap response for close traffic, then constrain it
		# by stopping distance below when the speed difference needs more room.
		var checked_escape := _tow_run_guard_allowed(driver,other)
		var reserve := passing_tow_reserve_m if checked_escape else collision_guard_gap_m
		var guarded_speed: float = maxf(0,other.car.speed_mps+(other.gap-reserve)*collision_guard_gain)
		# The short-gap proportional guard alone reacts too late to a stopped
		# car or a large speed difference. Reserve braking distance and 0.25 s
		# of closing travel while still allowing small pace differences to race.
		var closing := maxf(0,driver.car.speed_mps-other.car.speed_mps)
		var braking := _traffic_braking(driver)
		var room := maxf(0,other.gap-reserve-closing*.25)
		var leader_speed := maxf(0,other.car.speed_mps)
		var safe_speed := sqrt(leader_speed*leader_speed+2.0*braking*room)
		if checked_escape:
			# A checked escape needs room for relative closure during the move.
			# Include reaction travel and braking of that relative speed.
			var closure_cap := maxf(0,sqrt(pow(braking*.25,2)+2.0*braking*maxf(0,other.gap-reserve))-braking*.25)
			safe_speed = maxf(safe_speed,leader_speed+closure_cap)
		guarded_speed = minf(guarded_speed,safe_speed)
		if guarded_speed < request:
			request = guarded_speed
			limiting_car = other.car
			driver.traffic_reason = "collision_guard_"+str(other.car.name)
	return request
