extends SceneTree
## Compare rejection bounds against the original exhaustive corridor/polygon
## queries at every path/polygon boundary and deterministic off-track points.

func _initialize() -> void:
	var count := 0
	var Query = load("res://game/race/track_session_data.gd")
	var cached = Query.new()
	for track_id in ["mile_oval","indianapolis","michigan","texas","surfers_paradise"]:
		var reference = Query.new()
		var path: String = "res://content/tracks/"+track_id+"/session.json"
		assert(cached.load_config(path) == OK)
		assert(reference.load_config(path) == OK)
		reference.query_bounds_ready = false
		reference.pit_sections.clear()
		var points: Array[Vector3] = []
		for p in cached.pit_path:
			for offset in [0.0,cached.half_width,-cached.half_width,cached.half_width+.001]:
				points.append(p+Vector3(offset,0,0))
				points.append(p+Vector3(0,0,offset))
		for polygon in [cached.pit_box_area,cached.speed_zone]:
			for p in polygon:
				for offset in [Vector2.ZERO,Vector2(.001,0),Vector2(-.001,0),Vector2(0,.001),Vector2(0,-.001)]:
					points.append(Vector3(p.x+offset.x,0,p.y+offset.y))
		var rng := RandomNumberGenerator.new()
		rng.seed = 1234
		for i in range(500): points.append(Vector3(rng.randf_range(-1800,1800),rng.randf_range(-1,8),rng.randf_range(-1800,1800)))
		for point in points:
			if cached.contains_pit_lane(point) != reference.contains_pit_lane(point) or cached.contains_speed_limit_zone(point) != reference.contains_speed_limit_zone(point):
				var xz := Vector2(point.x,point.z)
				push_error(track_id+" query mismatch "+str(point)+" lane_bounds="+str(cached.pit_lane_bounds)+" box_bounds="+str(cached.pit_box_bounds)+" box_hit="+str(Geometry2D.is_point_in_polygon(xz,cached.pit_box_area))+" lane="+str(cached.contains_pit_lane(point))+" original="+str(reference.contains_pit_lane(point)))
				quit(1)
				return
		count += points.size()
		print("PIT BOUNDS ",track_id," matched ",points.size()," positions")
	print("PIT QUERY BOUNDS PASSED positions=",count,"; successive track reloads")
	quit()
