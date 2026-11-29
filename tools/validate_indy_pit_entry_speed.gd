extends SceneTree
## Full-speed Turn 4 returns: peel-off, apron braking, limiter, assigned stall.
const DT := 1.0/60.0
var failures: Array[String] = []
var paving: Array[PackedVector2Array] = []
var paving_bounds: Array[Rect2] = []

func _initialize() -> void:
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/icr2_test/manifest.json","seed":123,"session_mode":"race" if "--race" in OS.get_cmdline_user_args() else "practice","race_laps":80,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok and not message in failures: failures.append(message)

func is_paved(point: Vector3) -> bool:
	var at := Vector2(point.x,point.z)
	for i in range(paving.size()):
		if paving_bounds[i].has_point(at) and Geometry2D.is_point_in_polygon(at,paving[i]): return true
	return false

func validate() -> void:
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in geometry.strips:
		if strip.name not in ["RacingSurface","Apron","PitRoad","PitEntryApproach","PitEntryAccess","PitDividerBase"]: continue
		var rows: Array = strip.rows.slice(1400,1800) if strip.name in ["RacingSurface","Apron"] else strip.rows
		# Small quads avoid the precision-sensitive ray crossings of a long,
		# narrow polygon following hundreds of nearly collinear road samples.
		for i in range(rows.size()-1):
			var polygon := PackedVector2Array()
			for p in [rows[i][0],rows[i+1][0],rows[i+1][-1],rows[i][-1]]:
				polygon.append(Vector2(p[0],p[2]))
			var bounds := Rect2(polygon[0],Vector2.ZERO)
			for p in polygon: bounds = bounds.expand(p)
			paving.append(polygon)
			paving_bounds.append(bounds.grow(.001))
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	if "--race" in OS.get_cmdline_user_args(): main.session.show_green()
	var baseline := "--baseline" in OS.get_cmdline_user_args()
	for speed in [100.0,220.0,350.0,380.0]:
		for lane in [-1.0,0.0,1.0]:
			if "--quick" in OS.get_cmdline_user_args() and (lane != 0.0 or speed == 380.0): continue
			var car = main.ai_cars[0]
			var driver = car.get_node("Driver")
			driver.rivals.clear()
			driver.release_delay = INF
			driver.service_started = -1.0
			driver.race_plan.failure_progress = INF
			car.player_state.fuel_gal = driver.pit_fuel_trigger_gal*.5
			driver.stint_start_laps = driver._timed_laps()-driver.stint_laps
			driver.mode = driver.Mode.RACING
			driver.index = driver.pit_entry_index+(7 if lane == 1.0 else 0)
			var at: int = driver.index
			var start: Vector3 = driver.race[at].lerp(driver.racecraft.inside[at] if lane < 0 else driver.racecraft.outside[at],absf(lane))
			var stall := 32 if speed == 100 else (16 if speed == 220 else 1)
			driver.pit_box_pose = car.track.global_transform*main.track_data.pit_box_transform(stall)
			var heading: Vector3 = driver.race[(at+1)%driver.race.size()]-driver.race[at]
			car.global_transform = Transform3D(Basis.looking_at(heading.normalized()),car.track.to_global(start)+Vector3.UP*.16)
			car.reset_dynamics()
			car.speed_mps = speed/3.6
			car.player_state.pit_stall_state = car.player_state.StallState.NONE
			# Teleporting from a stall must refresh zone flags before the first
			# scheduled AI step; at 30 Hz the first fixture tick can be skipped.
			car.update_zone_state()
			driver._update_practice_cycle()
			check(driver.mode == driver.Mode.PIT_ENTRY,"Pit entry trigger missed")
			for point in driver.route:
				var paved := is_paved(point)
				check(paved,"Turn 4 connector leaves entry paving")
			check(driver._pit_entry_speed()*3.6 >= speed-1.0,"Entry target drops while still on racing line")
			var peak_error := 0.0
			var limiter_peak := 0.0
			var min_on_track_speed: float = speed
			var clear_speed := 0.0
			var stopped := false
			var limiter_seen := false
			var paving_bad := false
			var limiter_arrival := -1.0
			var limiter_before_step := -1.0
			var final_100_start := -1.0
			var final_40_start := -1.0
			var stop_time := -1.0
			for tick in range(3600):
				await physics_frame
				var previous_speed: float = car.speed_mps*3.6
				driver._physics_process(DT)
				var local_position: Vector3 = car.track.to_local(car.global_position)
				var next := mini(driver.index+1,driver.route.size()-1)
				var offset := maxf(0.0,(local_position-driver.route[driver.index]).dot((driver.route[next]-driver.route[driver.index]).normalized()))
				var remaining: float = driver.route_distances[-1]-driver.route_distances[driver.index]-offset
				if final_100_start < 0.0 and remaining <= 100.0: final_100_start = tick*DT
				if final_40_start < 0.0 and remaining <= 40.0: final_40_start = tick*DT
				peak_error = maxf(peak_error,driver.current_line_error)
				check(car.global_position.y > -.5,"Entry lost road support")
				if tick%6 == 0:
					var paved := is_paved(car.track.to_local(car.global_position))
					if not paved and not paving_bad:
						print("PAVING MISS speed=",speed," lane=",lane," at=",car.track.to_local(car.global_position)," tick=",tick)
						paving_bad = true
					check(paved,"Car strays off entry paving")
				if car.player_state.is_in_pit_speed_zone:
					if limiter_arrival < 0.0:
						limiter_arrival = car.speed_mps*3.6
						limiter_before_step = previous_speed
					limiter_seen = true
					limiter_peak = maxf(limiter_peak,car.speed_mps*3.6)
				if clear_speed == 0.0:
					var local: Vector3 = car.track.to_local(car.global_position)
					var nearest: int = at
					for i in range(at,mini(at+250,driver.race.size())):
						if local.distance_squared_to(driver.race[i]) < local.distance_squared_to(driver.race[nearest]): nearest = i
					var inward: Vector3 = (driver.racecraft.inner[nearest]-driver.racecraft.outer[nearest]).normalized()
					if (local-driver.racecraft.inner[nearest]).dot(inward) > 2.0:
						clear_speed = car.speed_mps*3.6
					else:
						min_on_track_speed = minf(min_on_track_speed,car.speed_mps*3.6)
				if driver.mode == driver.Mode.WAITING:
					stopped = true
					stop_time = tick*DT
					break
			check(clear_speed > speed*.95 and min_on_track_speed > speed*.95,"Brakes too far down before clearing track")
			check(limiter_seen and limiter_peak <= car.track_data.speed_limit_kph+.1,"Limiter not reached or exceeded")
			check(peak_error < 2.0,"Entry strays from route")
			check(stopped and car.global_position.distance_to(driver.pit_box_pose.origin) < .1,"Failed to stop in assigned stall")
			if driver.race_pit_cycle:
				check(driver.service_started >= 0.0 and car.player_state.service_remaining > 0.0,"Race arrival failed to start service")
			if not baseline:
				check(limiter_arrival >= car.track_data.speed_limit_kph-1.0,"Arrives below pit limit without needing to brake for stall")
				check(limiter_before_step <= car.track_data.speed_limit_kph+1.5,"Relies on speed-zone clamp to meet limiter")
				check(final_100_start >= 0.0 and stop_time-final_100_start < 8.5,"Final 100 m stall approach too slow")
				check(final_40_start >= 0.0 and stop_time-final_40_start < 4.5,"Final 40 m stall approach too slow")
			print("INDY PIT ENTRY start_kph=",speed," outside_lane=",lane," stall=",stall," clear_kph=",clear_speed," on_track_min_kph=",min_on_track_speed," limiter_arrival_kph=",limiter_arrival," limiter_before_step_kph=",limiter_before_step," limiter_peak_kph=",limiter_peak," final_100_s=",stop_time-final_100_start," final_40_s=",stop_time-final_40_start," total_s=",stop_time," max_error_m=",peak_error," stopped=",stopped)
	main.free()
	for failure in failures: push_error(failure)
	print("INDY PIT ENTRY failures=",failures)
	quit(0 if failures.is_empty() else 1)
