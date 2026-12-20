extends RefCounted
## Track-local coordinates; planar lane corridor plus the adjacent pit-box area.
const SessionWind = preload("res://game/race/session_wind.gd")
var wind_profile := SessionWind.DEFAULT_PROFILE.duplicate()
var pit_boxes: Array = []
var player_pit_index := 0
var pace_car_box := Transform3D.IDENTITY
var pit_path := PackedVector3Array()
var ai_pit_path := PackedVector3Array()
var ai_pit_exit_apron := PackedVector3Array()
var ai_pit_entry_approach := PackedVector3Array()
var ai_pit_entry_join_index := 0
var pit_box_area := PackedVector2Array()
var half_width := 5.0
var pit_half_widths := PackedFloat32Array()
var pit_stall_turn_in_m := 35.0
var pit_departure_distance_m := 36.0
var pit_merge_gate_before_path_end_m := 30.0
var pit_merge_inside_groove := false
var pit_merge_length_m := 0.0
var pit_merge_gate_offset_m := NAN
var pit_merge_traffic := "local"
var pit_merge_inside_front_gap_m := 12.0
var pit_merge_inside_rear_gap_m := 12.0
var min_height := -0.5
var max_height := 2.5
var speed_zone := PackedVector2Array()
var speed_limit_kph := 96.56064 # 60 mph; session files store km/h.
var grip_multiplier := 1.0 # Track-local tarmac tyre-force scale.
var speed_exit_x := 195.0
var pit_sections: Array[Rect2] = []
var pit_lane_bounds := Rect2()
var pit_box_bounds := Rect2()
var speed_zone_bounds := Rect2()
var query_bounds_ready := false
var race_laps := 10
var full_distance_laps := 200
var pace_speed_kph := 80.0
var grid_origin := Vector3(150.0,0.025,-125.0)
var grid_heading_deg := 90.0
var grid_row_spacing_m := 8.0
var grid_lane_spacing_m := 5.0
var grid_columns := 2
var grid_follow_reference_path := false
var grid_reference_distance_m := 0.0
var _grid_reference := PackedVector3Array()
var _grid_reference_distances := PackedFloat64Array()
var launch_zone: Dictionary = {}
var green_point := Vector3(-250.0,0.0,125.0)
var green_normal := Vector3.RIGHT
var path_based_pits := false
var reference_paths_file := "res://content/tracks/mile_oval/ai/reference_paths.json"
var limiter_pose := Transform3D.IDENTITY
var circuit_length_m := 1609.344
var full_tank_range_laps := 0.0
var _grid_road: Array = []
var exclude_racing_surface_from_pits := false
var _racing_bounds: Array[Rect2] = []
var _racing_polygons: Array[PackedVector2Array] = []
const PIT_SECTION_SEGMENTS := 20

func load_config(path: String) -> Error:
	launch_zone = {}
	query_bounds_ready = false
	_grid_road.clear()
	_grid_reference.clear()
	_grid_reference_distances.clear()
	grid_follow_reference_path = false
	pit_departure_distance_m = 36.0
	pit_merge_gate_before_path_end_m = 30.0
	pit_merge_inside_groove = false
	_racing_bounds.clear()
	_racing_polygons.clear()
	exclude_racing_surface_from_pits = false
	pit_boxes.clear()
	pit_path.clear()
	ai_pit_path.clear()
	ai_pit_exit_apron.clear()
	ai_pit_entry_approach.clear()
	ai_pit_entry_join_index = 0
	pit_half_widths.clear()
	pit_box_area.clear()
	speed_zone.clear()
	pit_sections.clear()
	grip_multiplier = 1.0
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("schema_version") != 1 or data.get("units") != "metres":
		return ERR_INVALID_DATA
	wind_profile = SessionWind.DEFAULT_PROFILE.duplicate()
	var wind: Variant = data.get("wind",{})
	if not wind is Dictionary:
		return ERR_INVALID_DATA
	if not wind.is_empty():
		wind_profile.direction_deg = 0.0
	for key in wind_profile:
		if wind.has(key):
			if not _number(wind[key]):
				return ERR_INVALID_DATA
			wind_profile[key] = float(wind[key])
	if wind_profile.speed_mph < 0.0 or wind_profile.speed_mph > SessionWind.MAX_MPH or wind_profile.speed_variation_mph < 0.0 or wind_profile.direction_variation_deg < 0.0 or wind_profile.direction_variation_deg > 180.0:
		return ERR_INVALID_DATA
	path_based_pits = bool(data.get("path_based_pits",false))
	var configured_grip: Variant = data.get("grip_multiplier",1.0)
	if not valid_grip_multiplier(configured_grip): return ERR_INVALID_DATA
	grip_multiplier = float(configured_grip)
	full_tank_range_laps = float(data.get("full_tank_range_laps",0.0))
	if not is_finite(full_tank_range_laps) or full_tank_range_laps < 0.0:
		return ERR_INVALID_DATA
	reference_paths_file = path.get_base_dir()+"/ai/reference_paths.json"
	var race: Variant = data.get("race",{})
	if not race is Dictionary:
		return ERR_INVALID_DATA
	if not race.is_empty():
		if not _number(race.get("laps")) or int(race.laps) < 1 or not _number(race.get("pace_speed_kph")) or float(race.pace_speed_kph) <= 0:
			return ERR_INVALID_DATA
		var grid: Variant = race.get("grid")
		if not grid is Dictionary or not _numbers(grid.get("origin"),3) or not _number(grid.get("heading_deg")) or not _number(grid.get("row_spacing_m")) or not _number(grid.get("lane_spacing_m")):
			return ERR_INVALID_DATA
		if float(grid.row_spacing_m) <= 0 or float(grid.lane_spacing_m) <= 0 or not _numbers(race.get("green_point"),3):
			return ERR_INVALID_DATA
		race_laps = int(race.laps)
		if not _number(race.get("full_distance_laps",200)) or int(race.get("full_distance_laps",200)) < 1:
			return ERR_INVALID_DATA
		full_distance_laps = int(race.get("full_distance_laps",200))
		pace_speed_kph = float(race.pace_speed_kph)
		grid_origin = Vector3(grid.origin[0],grid.origin[1],grid.origin[2])
		grid_heading_deg = float(grid.heading_deg)
		grid_row_spacing_m = float(grid.row_spacing_m)
		grid_lane_spacing_m = float(grid.lane_spacing_m)
		var curved_grid: Variant = grid.get("follow_reference_path",false)
		var grid_distance: Variant = grid.get("reference_distance_m",0.0)
		if not curved_grid is bool or not _number(grid_distance): return ERR_INVALID_DATA
		grid_follow_reference_path = curved_grid
		grid_reference_distance_m = float(grid_distance)
		green_point = Vector3(race.green_point[0],race.green_point[1],race.green_point[2])
		if _numbers(race.get("green_normal"),3):
			green_normal = Vector3(race.green_normal[0],race.green_normal[1],race.green_normal[2]).normalized()
	var launch_file := path.get_base_dir()+"/launch_zone.json"
	if FileAccess.file_exists(launch_file):
		var zone: Variant = JSON.parse_string(FileAccess.get_file_as_string(launch_file))
		if not zone is Dictionary or zone.get("schema_version") != 1 or zone.get("units") != "metres": return ERR_INVALID_DATA
		for key in ["start_point","end_point","pace_pull_away_point"]:
			if not _numbers(zone.get(key),3): return ERR_INVALID_DATA
		if not _number(zone.get("end_offset_m")) or float(zone.end_offset_m) < 0.0: return ERR_INVALID_DATA
		if not zone.get("instruction") is String: return ERR_INVALID_DATA
		if not zone.get("pace_use_pit_entry_approach", false) is bool: return ERR_INVALID_DATA
		var reaction_scale = zone.get("grid_reaction_scale",1.0)
		if not _number(reaction_scale) or reaction_scale <= 0.0 or reaction_scale > 1.0: return ERR_INVALID_DATA
		launch_zone = zone
	var boxes = data.get("pit_boxes")
	var lane = data.get("pit_lane")
	if not boxes is Array or boxes.is_empty() or not lane is Dictionary:
		return ERR_INVALID_DATA
	var exclude_road: Variant = lane.get("exclude_racing_surface",false)
	if not exclude_road is bool: return ERR_INVALID_DATA
	exclude_racing_surface_from_pits = exclude_road
	var ids: Array = []
	for box in boxes:
		if not box is Dictionary or not box.get("id") is String or box.id.is_empty() or box.id in ids:
			return ERR_INVALID_DATA
		if not _numbers(box.get("position"), 3) or not _number(box.get("heading_deg")):
			return ERR_INVALID_DATA
		ids.append(box.id)
		pit_boxes.append(box)
	var pace_box: Variant = data.get("pace_car_box", {})
	if not pace_box is Dictionary or not _numbers(pace_box.get("position"),3) or not _number(pace_box.get("heading_deg")):
		return ERR_INVALID_DATA
	pace_car_box = Transform3D(Basis(Vector3.UP,deg_to_rad(pace_box.heading_deg)),Vector3(pace_box.position[0],pace_box.position[1],pace_box.position[2]))
	var relative = lane.get("path_file")
	if not relative is String or relative.is_absolute_path() or ".." in relative or ":" in relative:
		return ERR_INVALID_DATA
	var paths = JSON.parse_string(FileAccess.get_file_as_string(path.get_base_dir().path_join(relative)))
	if not paths is Dictionary or not paths.get("pit_path") is Array or paths.pit_path.size() < 2:
		return ERR_INVALID_DATA
	circuit_length_m = float(paths.get("reference_length_m",1609.344))
	for point in paths.pit_path:
		if not _numbers(point, 3):
			return ERR_INVALID_DATA
		pit_path.append(Vector3(point[0], point[1], point[2]))
	var travel_path: Variant = paths.get("ai_pit_path", paths.pit_path)
	if not travel_path is Array or travel_path.size() < 2:
		return ERR_INVALID_DATA
	for point in travel_path:
		if not _numbers(point, 3):
			return ERR_INVALID_DATA
		ai_pit_path.append(Vector3(point[0], point[1], point[2]))
	if paths.has("ai_pit_exit_apron"):
		var exit_apron: Variant = paths.ai_pit_exit_apron
		if not exit_apron is Array or exit_apron.size() < 2:
			return ERR_INVALID_DATA
		for point in exit_apron:
			if not _numbers(point, 3):
				return ERR_INVALID_DATA
			ai_pit_exit_apron.append(Vector3(point[0], point[1], point[2]))
	if paths.has("ai_pit_entry_approach"):
		var approach: Variant = paths.ai_pit_entry_approach
		if not approach is Dictionary or not approach.get("points") is Array or approach.points.size() < 2:
			return ERR_INVALID_DATA
		var join_index: Variant = approach.get("join_index")
		if not _number(join_index) or join_index != int(join_index) or join_index < 0 or join_index >= ai_pit_path.size()-1:
			return ERR_INVALID_DATA
		ai_pit_entry_join_index = int(join_index)
		for point in approach.points:
			if not _numbers(point, 3):
				return ERR_INVALID_DATA
			ai_pit_entry_approach.append(Vector3(point[0],point[1],point[2]))
	if grid_follow_reference_path:
		var reference: Variant = paths.get("reference_path")
		if not reference is Array or reference.size()<3: return ERR_INVALID_DATA
		_grid_reference_distances.append(0.0)
		for point in reference:
			if not _numbers(point,3): return ERR_INVALID_DATA
			var p := Vector3(point[0],point[1],point[2])
			if not _grid_reference.is_empty():
				var distance := Vector2(p.x-_grid_reference[-1].x,p.z-_grid_reference[-1].z).length()
				if distance<.0001: return ERR_INVALID_DATA
				_grid_reference_distances.append(_grid_reference_distances[-1]+distance)
			_grid_reference.append(p)
		if _grid_reference[0].distance_to(_grid_reference[-1])>.1: return ERR_INVALID_DATA
	for field in ["half_width_m", "min_height_m", "max_height_m"]:
		if not _number(lane.get(field)):
			return ERR_INVALID_DATA
	half_width = lane.half_width_m
	var entry_taper = lane.get("entry_taper_m",0.0)
	var exit_taper = lane.get("exit_taper_m",0.0)
	if not _number(entry_taper) or not _number(exit_taper) or entry_taper < 0 or exit_taper < 0:
		return ERR_INVALID_DATA
	if entry_taper > 0 or exit_taper > 0:
		var distances := PackedFloat64Array([0.0])
		for i in range(1,pit_path.size()):
			distances.append(distances[-1]+pit_path[i].distance_to(pit_path[i-1]))
		for at in distances:
			var entry_fraction := smoothstep(0,entry_taper,at) if entry_taper > 0 else 1.0
			var exit_fraction := smoothstep(0,exit_taper,distances[-1]-at) if exit_taper > 0 else 1.0
			pit_half_widths.append(half_width*minf(entry_fraction,exit_fraction))
	var stall_turn: Variant = lane.get("stall_turn_in_m",35.0)
	if not _number(stall_turn) or float(stall_turn) < 4.0 or float(stall_turn) > 100.0:
		return ERR_INVALID_DATA
	pit_stall_turn_in_m = float(stall_turn)
	var departure: Variant = lane.get("departure_distance_m",36.0)
	var merge_gate: Variant = lane.get("merge_gate_before_path_end_m",30.0)
	var merge_inside: Variant = lane.get("merge_inside_groove",false)
	var merge_length: Variant = lane.get("merge_length_m",0.0)
	var merge_offset: Variant = lane.get("merge_gate_offset_m")
	var merge_traffic: Variant = lane.get("merge_traffic","local")
	var merge_front_gap: Variant = lane.get("merge_inside_front_gap_m",12.0)
	var merge_rear_gap: Variant = lane.get("merge_inside_rear_gap_m",12.0)
	if not _number(departure) or float(departure)<4 or float(departure)>100: return ERR_INVALID_DATA
	if not _number(merge_gate) or float(merge_gate)<0 or float(merge_gate)>1000: return ERR_INVALID_DATA
	if not merge_inside is bool: return ERR_INVALID_DATA
	if not _number(merge_length) or merge_length < 0.0 or merge_length > 1000.0: return ERR_INVALID_DATA
	if lane.has("merge_gate_offset_m") and (not _number(merge_offset) or absf(merge_offset) > 1000.0): return ERR_INVALID_DATA
	if merge_traffic not in ["local","corridor","inside_groove"]: return ERR_INVALID_DATA
	if not _number(merge_front_gap) or merge_front_gap < 0.0: return ERR_INVALID_DATA
	if not _number(merge_rear_gap) or merge_rear_gap < 0.0: return ERR_INVALID_DATA
	pit_departure_distance_m = float(departure)
	pit_merge_gate_before_path_end_m = float(merge_gate)
	pit_merge_inside_groove = merge_inside
	pit_merge_length_m = float(merge_length)
	pit_merge_gate_offset_m = float(merge_offset) if merge_offset != null else NAN
	pit_merge_traffic = merge_traffic
	pit_merge_inside_front_gap_m = float(merge_front_gap)
	pit_merge_inside_rear_gap_m = float(merge_rear_gap)
	min_height = lane.min_height_m
	max_height = lane.max_height_m
	if half_width <= 0 or min_height >= max_height:
		return ERR_INVALID_DATA
	var polygon = lane.get("pit_box_area_xz")
	if not polygon is Array or polygon.size() < 3:
		return ERR_INVALID_DATA
	for point in polygon:
		if not _numbers(point, 2):
			return ERR_INVALID_DATA
		pit_box_area.append(Vector2(point[0], point[1]))
	var speed = data.get("pit_speed_zone")
	if not speed is Dictionary or not _number(speed.get("limit_kph")) or not _number(speed.get("exit_line_x")):
		return ERR_INVALID_DATA
	if speed.limit_kph <= 0 or not speed.get("polygon_xz") is Array or speed.polygon_xz.size() < 3:
		return ERR_INVALID_DATA
	speed_limit_kph = speed.limit_kph
	speed_exit_x = speed.exit_line_x
	if path_based_pits:
		var pose: Dictionary = speed.get("exit_pose",{})
		if not _numbers(pose.get("position"),3) or not _number(pose.get("heading_deg")):
			return ERR_INVALID_DATA
		limiter_pose = Transform3D(Basis(Vector3.UP,deg_to_rad(pose.heading_deg)),Vector3(pose.position[0],pose.position[1],pose.position[2]))
	for point in speed.polygon_xz:
		if not _numbers(point, 2):
			return ERR_INVALID_DATA
		speed_zone.append(Vector2(point[0], point[1]))
	# Broad-phase groups avoid measuring every one of the pit path's segments
	# for every car, several times per physics tick. Exact distance stays decisive.
	for first in range(0,pit_path.size()-1,PIT_SECTION_SEGMENTS):
		var bounds := Rect2(Vector2(pit_path[first].x,pit_path[first].z),Vector2.ZERO)
		for i in range(first+1,mini(first+PIT_SECTION_SEGMENTS+1,pit_path.size())):
			bounds = bounds.expand(Vector2(pit_path[i].x,pit_path[i].z))
		pit_sections.append(bounds.grow(half_width+.001))
	pit_box_bounds = _polygon_bounds(pit_box_area)
	speed_zone_bounds = _polygon_bounds(speed_zone)
	pit_lane_bounds = pit_box_bounds
	for bounds in pit_sections: pit_lane_bounds = pit_lane_bounds.merge(bounds)
	query_bounds_ready = true
	# Generated tracks carry the same sampled road used by rendering/collision.
	# Read it before spawning; physics ray queries are not ready during _ready.
	var geometry_file := path.get_base_dir().path_join("geometry.json")
	if FileAccess.file_exists(geometry_file):
		var geometry = JSON.parse_string(FileAccess.get_file_as_string(geometry_file))
		if geometry is Dictionary:
			for strip in geometry.get("strips",[]):
				if strip.get("name","") == "RacingSurface":
					_grid_road = strip.rows
					break
	if exclude_racing_surface_from_pits:
		if _grid_road.size()<2: return ERR_INVALID_DATA
		# Small road road_polygons keep repeated pit queries cheap, including bends.
		for first in range(0,_grid_road.size()-1,16):
			var end := mini(first+16,_grid_road.size()-1)
			var road_polygon := PackedVector2Array()
			for i in range(first,end+1):
				road_polygon.append(Vector2(_grid_road[i][0][0],_grid_road[i][0][2]))
			for i in range(end,first-1,-1):
				road_polygon.append(Vector2(_grid_road[i][-1][0],_grid_road[i][-1][2]))
			_racing_polygons.append(road_polygon)
			_racing_bounds.append(_polygon_bounds(road_polygon))
	# Track files number stalls in either direction. Keep physical indices
	# intact for scenery and crews, and reserve the last stall along pit road.
	var furthest := -1
	for i in range(pit_boxes.size()):
		var along := nearest_pit_index(pit_box_transform(i).origin)
		if along > furthest:
			furthest = along
			player_pit_index = i
	return OK

func in_green_zone(p: Vector3) -> bool:
	if not path_based_pits:
		return p.x >= green_point.x and p.z > 100.0
	var offset := p-green_point
	return offset.dot(green_normal) >= 0 and offset.dot(green_normal) < 180 and absf(offset.dot(green_normal.cross(Vector3.UP))) < 45

func nearest_pit_index(p: Vector3, ai_travel := false) -> int:
	var path := ai_pit_path if ai_travel else pit_path
	var best := 0
	for i in range(1,path.size()):
		if p.distance_squared_to(path[i]) < p.distance_squared_to(path[best]):
			best = i
	return best

func pit_approach_index(p: Vector3, before_m: float = 35.0, ai_travel := false) -> int:
	var path := ai_pit_path if ai_travel else pit_path
	var at := nearest_pit_index(p, ai_travel)
	var distance := 0.0
	while at > 0 and distance < before_m:
		distance += path[at].distance_to(path[at-1])
		at -= 1
	return at

func contains_speed_limit_zone(local_position: Vector3) -> bool:
	var point := Vector2(local_position.x,local_position.z)
	return is_in_speed_zone_polygon(point) and contains_pit_lane(local_position)

func is_in_speed_zone_polygon(point: Vector2) -> bool:
	if query_bounds_ready and not speed_zone_bounds.has_point(point): return false
	return Geometry2D.is_point_in_polygon(point, speed_zone)

func _polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var bounds := Rect2(polygon[0],Vector2.ZERO)
	for point in polygon: bounds = bounds.expand(point)
	# Geometry2D admits near-edge points at float tolerance (including just
	# beyond Texas's box polygon). Keep a conservative 10 cm rejection margin;
	# the original polygon/distance query still decides the actual boundary.
	return bounds.grow(.1)

func ai_pit_index(index: int, spectator: bool) -> int:
	return index if spectator or index < player_pit_index else index + 1

func pit_box_transform(index: int = -1) -> Transform3D:
	if index == -1:
		index = player_pit_index
	var box: Dictionary = pit_boxes[index]
	var p: Array = box.position
	return Transform3D(Basis(Vector3.UP, deg_to_rad(box.heading_deg)), Vector3(p[0], p[1], p[2]))

func grid_row(index: int) -> int:
	return floori(float(index) / grid_columns)

func grid_lateral_offset(index: int) -> float:
	return (index % grid_columns - (grid_columns - 1) * 0.5) * grid_lane_spacing_m

func grid_transform(index: int) -> Transform3D:
	var basis := Basis(Vector3.UP,deg_to_rad(grid_heading_deg))
	var forward := -basis.z
	var right := basis.x
	var row := grid_row(index)
	var lateral := grid_lateral_offset(index)
	var position := grid_origin-forward*row*grid_row_spacing_m+right*lateral
	if grid_follow_reference_path:
		var station := grid_reference_distance_m-row*grid_row_spacing_m
		var a := _grid_reference_point(station-.5)
		var b := _grid_reference_point(station+.5)
		forward = (b-a).normalized()
		forward.y = 0
		forward = forward.normalized()
		basis = Basis(Vector3.UP,atan2(-forward.x,-forward.z))
		position = _grid_reference_point(station)+basis.x*lateral
	if not _grid_road.is_empty():
		# Physics bodies stay upright. Clear the uphill edge of the 1.85 x 4.35 m
		# chassis, then let the existing tyre-grounding code settle the visual.
		var height := -INF
		for x in [-1.0,1.0]:
			for z in [-2.3,2.3]:
				height = maxf(height,_grid_surface_height(position+basis*Vector3(x,0,z)))
		if is_finite(height): position.y = height+.025
	return Transform3D(basis,position)

func _grid_reference_point(station: float) -> Vector3:
	var s := fposmod(station,_grid_reference_distances[-1])
	var i := clampi(_grid_reference_distances.bsearch(s)-1,0,_grid_reference.size()-2)
	var t := (s-_grid_reference_distances[i])/(_grid_reference_distances[i+1]-_grid_reference_distances[i])
	return _grid_reference[i].lerp(_grid_reference[i+1],t)

func _grid_surface_height(p: Vector3) -> float:
	var point := Vector2(p.x,p.z)
	for i in range(_grid_road.size()-1):
		var row: Array = _grid_road[i]
		var next: Array = _grid_road[i+1]
		var bounds := Rect2(Vector2(row[0][0],row[0][2]),Vector2.ZERO)
		for corner in [row[-1],next[0],next[-1]]:
			bounds = bounds.expand(Vector2(corner[0],corner[2]))
		if not bounds.grow(.001).has_point(point): continue
		for j in range(row.size()-1):
			for triangle in [[row[j],next[j+1],next[j]],[row[j],row[j+1],next[j+1]]]:
				var a := Vector3(triangle[0][0],triangle[0][1],triangle[0][2])
				var b := Vector3(triangle[1][0],triangle[1][1],triangle[1][2])
				var c := Vector3(triangle[2][0],triangle[2][1],triangle[2][2])
				if Geometry2D.is_point_in_polygon(point,PackedVector2Array([Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z)])):
					var normal := (b-a).cross(c-a)
					return a.y-(normal.x*(p.x-a.x)+normal.z*(p.z-a.z))/normal.y
	return -INF

func contains_pit_lane(local_position: Vector3) -> bool:
	if local_position.y < min_height or local_position.y > max_height:
		return false
	var point := Vector2(local_position.x, local_position.z)
	if query_bounds_ready and not pit_lane_bounds.has_point(point): return false
	if exclude_racing_surface_from_pits:
		for i in range(_racing_bounds.size()):
			if _racing_bounds[i].has_point(point) and Geometry2D.is_point_in_polygon(point,_racing_polygons[i]):
				return false
	if (not query_bounds_ready or pit_box_bounds.has_point(point)) and Geometry2D.is_point_in_polygon(point, pit_box_area):
		return true
	# Keep the uncached path usable by small programmatic track fixtures.
	if pit_sections.is_empty():
		return _contains_path_range(point,0,pit_path.size()-1)
	for section in range(pit_sections.size()):
		if pit_sections[section].has_point(point) and _contains_path_range(point,section*PIT_SECTION_SEGMENTS,mini((section+1)*PIT_SECTION_SEGMENTS,pit_path.size()-1)):
			return true
	return false

func _contains_path_range(point: Vector2, first: int, end: int) -> bool:
	for i in range(first,end):
		var a := Vector2(pit_path[i].x, pit_path[i].z)
		var b := Vector2(pit_path[i+1].x, pit_path[i+1].z)
		var nearest := Geometry2D.get_closest_point_to_segment(point, a, b)
		var distance_sq := point.distance_squared_to(nearest)
		if distance_sq > half_width * half_width:
			continue
		if pit_half_widths.is_empty():
			return true
		var fraction := a.distance_to(nearest)/maxf(.00001,a.distance_to(b))
		var width := lerpf(pit_half_widths[i],pit_half_widths[i+1],fraction)
		if distance_sq <= width*width:
			return true
	return false

static func valid_grip_multiplier(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>0

func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

func _numbers(value: Variant, count: int) -> bool:
	if not value is Array or value.size() != count:
		return false
	for number in value:
		if not _number(number):
			return false
	return true
