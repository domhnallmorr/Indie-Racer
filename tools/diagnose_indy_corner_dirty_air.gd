extends SceneTree
## Equal-pace corner encounters, reset before every corner and on/off comparison.
const HZ := 120
const NativeAi = preload("res://game/ai/native_ai.gd")
var trials: Array = []
func _initialize() -> void: call_deferred("run")
func run() -> void:
	Engine.physics_ticks_per_second = HZ
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json","seed":42,"session_mode":"practice","ai_strength":100,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	main.set_physics_process(false)
	main.get_node("HUD").process_mode = Node.PROCESS_MODE_DISABLED
	main.incidents.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.collision_layer = 0
	main.player.slipstream_enabled = false
	var cars: Array = [main.get_node("AI_Hornish"),main.get_node("AI_Castroneves"),main.get_node("AI_DeFerran")]
	for car in main.ai_cars:
		if car not in cars:
			car.process_mode = Node.PROCESS_MODE_DISABLED
			car.collision_layer = 0
			car.slipstream_enabled = false
	await physics_frame
	var fixture = load("res://tools/validate_racecraft.gd").new()
	var resetter = load("res://tools/validate_draft_racecraft.gd").new()
	var first = cars[0].get_node("Driver")
	var acceleration: float = cars[0].high_speed_acceleration_scale
	var length: float = first.race_length_m
	var corners: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/corner_regions.json"))
	main.session.start_practice()
	for count in [2,3]:
		for gap in [20.0,40.0,60.0]:
			for region in corners.regions:
				for dirty in [false,true]:
					var entry: float = first.race_distances[int(region.entry_index)]
					var exit_at: float = first.race_distances[int(region.exit_index)]
					var start := entry-180.0
					var active: Array = cars.slice(0,count)
					var previous: Array = []
					var progress: Array = []
					for i in range(3):
						var car = cars[i]
						car.process_mode = Node.PROCESS_MODE_INHERIT if i < count else Node.PROCESS_MODE_DISABLED
						car.collision_layer = 2 if i < count else 0
						car.slipstream_enabled = i < count
						if i >= count: continue
						var driver = car.get_node("Driver")
						car.reset_dynamics()
						resetter.reset(car)
						driver.practice_cycle = false
						driver.race_pit_cycle = false
						driver.race_plan.failure_progress = INF
						driver.performance.enabled = false
						driver.pace_scale = 1
						driver.base_lap_target_s = driver.reference_lap_s
						driver.baseline_speed_scale = 1.03
						driver.strength_speed_scale = 1
						driver.rivals.assign(active)
						driver.set_profile_planner_mode("off")
						# Hold the normal groove to measure following, keeping collision guards.
						driver.racecraft.closing_speed_mps = INF
						driver.racecraft.cooldown_s = INF
						car.high_speed_acceleration_scale = acceleration
						car.ai_draft_scale = 1.5
						car.dirty_air_enabled = dirty
						car.player_state.request_departure()
						fixture.place(car,fposmod(start-gap*i,length),0,100)
						car.player_state.pit_stall_state = car.player_state.StallState.NONE
						car.player_state.is_in_pit_lane = false
						car.player_state.is_in_pit_speed_zone = false
						previous.append(driver.racecraft.coordinates(driver,car).x)
						progress.append(start-gap*i)
					var frames: Array = []
					var contacts := 0
					var walls := 0
					var max_lane := 0.0
					for tick in range(11*HZ+1):
						if tick > 0: await physics_frame
						var samples: Array = []
						for i in range(count):
							var car = active[i]
							var driver = car.get_node("Driver")
							car.player_state.fuel_gal = 20
							car.player_state.tyre_condition = 1
							car.player_state.tyre_warmup_laps = car.player_state.TYRE_WARMUP_LAPS
							var pos: Vector2 = driver.racecraft.coordinates(driver,car)
							progress[i] += fposmod(pos.x-float(previous[i])+length*.5,length)-length*.5
							previous[i] = pos.x
							if car.car_contact_this_step: contacts += 1
							if not car.wall_impact_this_step.is_empty(): walls += 1
							max_lane = maxf(max_lane,absf(driver.racecraft.lane))
							if tick%4 != 0: continue
							# Same instantaneous state/wake, only dirty air removed from planner.
							var strength: float = car.dirty_air_strength
							var with_dirty: float = driver._planned_speed()
							car.dirty_air_strength = 0
							var without_dirty: float = driver._planned_speed()
							car.dirty_air_strength = strength
							var wake_lateral := 0.0
							var wake_half_width := 0.0
							if i > 0:
								var leader = active[i-1]
								var offset: Vector3 = car.global_position-leader.global_position
								wake_lateral = absf(offset.dot(leader.global_basis.x.normalized()))
								var behind: float = offset.dot(leader.global_basis.z.normalized())
								wake_half_width = 1.6+behind*.015
							samples.append([progress[i],car.speed_mps,driver.profile_speed,driver.requested_speed,car.slipstream_strength,strength,car.slipstream_speed_fraction,driver.tow_straight_weights[driver.index],with_dirty,without_dirty,pos.y,driver.traffic_reason,wake_lateral,wake_half_width])
						if tick%4 == 0: frames.append({"t":float(tick)/HZ,"cars":samples})
					trials.append({"cars":count,"gap_m":gap,"corner":region.id,"dirty":dirty,"entry_m":entry,"middle_m":(entry+exit_at)*.5,"exit_m":exit_at,"post_exit_m":exit_at+120,"contact_car_steps":contacts,"wall_car_steps":walls,"max_lane":max_lane,"frames":frames})
				print("DIRTY CORNER cars=",count," gap=",gap," ",region.id," done")
	var result := {"physics_hz":HZ,"sample_hz":30,"seed":42,"draft_scale":1.5,"setup":"Equal clean-air targets, high-speed acceleration, fuel and warm tyres. 100 m/s start, leader 180 m before each corner; each trial resets dynamics and wakes. Passing suppressed, collision guards retained, normal lane. Tow unchanged at current 1.5 scale. Dirty on/off independently reset. Real wake geometry/smoothing, driver planning, movement and contacts.","ids":cars.map(func(c):return str(c.name)),"columns":["progress_m","speed_mps","profile_mps","requested_mps","tow","dirty","tow_speed_fraction","tow_curvature_mask","planned_dirty_mps","planned_without_dirty_mps","lateral_m","traffic_reason","leader_wake_lateral_m","leader_wake_half_width_m"],"trials":trials}
	DirAccess.make_dir_recursive_absolute("res://builds/indy_dirty_corner")
	result["ai_kernels"] = NativeAi.report()
	result["ai_update_hz"] = preload("res://game/ai/update_clock.gd").physics_hz()
	result["speed_plan_hz"] = first.speed_plan_hz
	result["steering_plan_hz"] = first.steering_plan_hz
	result["planning_full_rate_safety"] = first.planning_full_rate_safety
	var file := FileAccess.open("res://builds/indy_dirty_corner/trace.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(result))
	file.close()
	fixture.free()
	resetter.free()
	main.free()
	print("DIRTY CORNER DONE trials=",trials.size())
	quit(0 if NativeAi.failures == 0 else 1)
