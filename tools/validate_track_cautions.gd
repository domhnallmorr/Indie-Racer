extends SceneTree
## Sweep every race-enabled package for false pit returns, then run a caution.
var failures: Array[String] = []
var results: Array = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message):
		failures.append(message)
		push_error(message)
func run() -> void:
	Engine.physics_ticks_per_second = 30
	var rules_only := "--rules-only" in OS.get_cmdline_user_args()
	var directory := "user://track_cautions" if rules_only else "res://tmp/track_cautions"
	root.set_meta("race_event_directory",directory+"/events")
	var skipped: Array[String] = []
	var packages := DirAccess.get_directories_at("res://content/tracks")
	packages.sort()
	for track_id in packages:
		var path := "res://content/tracks/"+track_id
		if not FileAccess.file_exists(path+"/manifest.json"): continue
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path+"/manifest.json"))
		if not "race" in manifest.get("supported_session_modes",["race"]):
			skipped.append(track_id)
			continue
		root.set_meta("roster_selection",{"track_id":track_id,"session_mode":"race","race_laps":200,"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		main.process_mode = Node.PROCESS_MODE_DISABLED
		await process_frame
		main.session.show_green()
		var c = main.race_control
		var car = main.ai_cars[0]
		var driver = car.get_node("Driver")
		var counts := {}
		var probes: Array[Vector3] = []
		var paths := {"race":driver.race,"reference":c.circuit.get_baked_points(),"inside":driver.racecraft.inside,"outside":driver.racecraft.outside,"inner":driver.racecraft.inner,"outer":driver.racecraft.outer}
		c.phase = c.Phase.CLOSED
		var player = main.player
		# Drive the player query through the same zone and event observers that
		# reserve a pit return in a race. Start each line with a fresh queue.
		for label in paths:
			c.queue.assign([car,player])
			c.progress[car] = c.position_of(car)
			c.last_position[car] = c.position_of(car)
			c.pit_pending.erase(player)
			c.merging.erase(player)
			c.event_states.erase(player)
			c.blend_previous.erase(player)
			var count := 0
			check(not paths[label].is_empty(),track_id+": missing "+label+" path")
			for p in paths[label]:
				player.global_position = player.track.to_global(p+Vector3.UP*.025)
				player.update_zone_state()
				c._observe_race()
				if player.player_state.is_in_pit_lane:
					count += 1
					probes.append(p)
				check(not c._in_pits(player) and not c.merging.has(player),track_id+": false player pit visit on "+label)
			counts[label] = count
		counts["pavement"] = pavement_overlaps(main,manifest)
		check(counts.pavement == 0,track_id+": racing pavement overlaps the pit lane")
		print("PLAYER TRACK LINES ",track_id," ",JSON.stringify(counts))
		# A visit to a real stall must still reserve and consume a blend slot.
		player.global_transform = player.track.global_transform*main.track_data.pit_box_transform(0)
		player.update_zone_state()
		c._observe_race()
		check(player.player_state.is_in_pit_lane and c.pit_pending.has(player),track_id+": real player pit visit reserves blend")
		c.queue.erase(player)
		var pit: PackedVector3Array = main.track_data.pit_path
		var stall: int = main.track_data.nearest_pit_index(player.track.to_local(player.global_position))
		var blended := false
		for i in range(stall,pit.size()):
			player.global_position = player.track.to_global(pit[i])
			player.update_zone_state()
			c._observe_race()
			if blended:
				check(not c.pit_pending.has(player),track_id+": pit exit must not book a second blend")
			blended = c.merging.has(player)
		check(c.queue.has(player) and c.merging.has(player) and not c.pit_pending.has(player),track_id+": real player departure receives blend slot")
		c.queue.clear()
		c.merging.clear()
		c.pit_pending.clear()
		c.event_states.clear()
		c.blend_previous.clear()
		c.phase = c.Phase.GREEN
		# Exercise real overlap samples; also force the flag on tracks with no
		# overlap to protect the mode contract against future geometry changes.
		probes.append(driver.race[0])
		for p in probes:
			car.global_position = car.track.to_global(p+Vector3.UP*.025)
			car.update_zone_state()
			car.player_state.is_in_pit_lane = true
			for mode in [driver.Mode.RACING,driver.Mode.FORMATION]:
				driver.mode = mode
				check(not c._in_pits(car),track_id+": on-track AI must retain queue membership")
				c._observe_race()
				check(not c.pit_pending.has(car),track_id+": overlap must not record pit return")
		# Genuine pit modes still own service and the blend reservation.
		for mode in [driver.Mode.WAITING,driver.Mode.PIT_ENTRY,driver.Mode.PIT_EXIT]:
			driver.mode = mode
			check(c._in_pits(car),track_id+": real pit mode must be recognized")
			c._observe_race()
			check(c.pit_pending.has(car),track_id+": real pit cycle must reserve blend")
		c.pit_pending.clear()
		c.event_states.clear()
		c.blend_previous.clear()
		# Cross the actual exit plane once, then observe it again. Production
		# ordering must consume a genuine pit return exactly once on every track.
		c.phase = c.Phase.CLOSED
		c.queue.clear()
		car.global_position = car.track.to_global(c.blend_point+c.blend_heading)
		c.blend_previous[car] = c.blend_point-c.blend_heading
		c.pit_pending[car] = true
		c._observe_race()
		check(c.queue.has(car) and c.merging.has(car) and not c.pit_pending.has(car),track_id+": genuine pit return receives blend slot")
		var order: Array = c.queue.duplicate()
		c._observe_race()
		check(c.queue == order and not c.pit_pending.has(car),track_id+": no duplicate blend assignment")
		c._restart()
		c.pit_pending.clear()
		c.event_states.clear()
		c.blend_previous.clear()
		if rules_only:
			results.append({"track":track_id,"overlap_samples":counts})
			main.free()
			continue
		main.player.global_transform = main.player.track.global_transform*main.track_data.pit_box_transform(0)
		main.player.reset_dynamics()
		main.player.update_zone_state()
		main.pace_car.phase = main.pace_car.Phase.PARKED
		main.pace_car.global_transform = main.player.track.global_transform*main.track_data.pace_car_box
		main.pace_car.speed_mps = 0
		var fixture = load("res://tools/validate_racecraft.gd").new()
		for i in range(main.ai_cars.size()):
			var ai = main.ai_cars[i]
			var d = ai.get_node("Driver")
			d.race_plan.failure_progress = INF
			d.visual_smoothing = null
			fixture.place(ai,fposmod(d.race_length_m*.6-i*25,d.race_length_m),0,main.track_data.pace_speed_kph/3.6)
			ai.update_zone_state()
			ai.player_state.fuel_gal = 35
			main.lap_timing.entries[i+1].previous = ai.track.to_local(ai.global_position)
		for body in main.find_children("*","CollisionObject3D",true,false):
			body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		check(c.call_caution("Track sweep"),track_id+": caution deploys")
		check(c.queue.size() == main.ai_cars.size(),track_id+": entire field joins initial queue")
		var phases := {}
		var seconds := 0.0
		for tick in range(30*1800):
			if tick%30 == 0: await physics_frame
			c._physics_process(1.0/30)
			main.pace_car._physics_process(1.0/30)
			for ai in main.ai_cars: ai.get_node("Driver")._physics_process(1.0/30)
			main.lap_timing._physics_process(1.0/30)
			phases[c.phase] = true
			seconds = (tick+1)/30.0
			if c.phase == c.Phase.GREEN: break
			if tick%3600 == 0: print("TRACK CAUTION ",track_id," seconds=",seconds," phase=",c.phase," queue=",c.queue.size())
		check(c.phase == c.Phase.GREEN,track_id+": caution completes restart")
		for phase in [c.Phase.CLOSED,c.Phase.OPEN,c.Phase.ONE_TO_GREEN,c.Phase.RESTART]:
			check(phases.has(phase),track_id+": caution exercises phase "+str(phase))
		results.append({"track":track_id,"overlap_samples":counts,"restart":c.phase == c.Phase.GREEN,"seconds":seconds})
		print("TRACK RESULT ",JSON.stringify(results[-1]))
		fixture.free()
		main.free()
	var report := {"results":results,"no_race_support":skipped,"failures":failures}
	var file := FileAccess.open(directory+"/report.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	print("TRACK CAUTIONS ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func pavement_overlaps(main, manifest: Dictionary) -> int:
	var count := 0
	for row in main.track_data._grid_road:
		var a := Vector3(row[0][0],row[0][1],row[0][2])
		var b := Vector3(row[-1][0],row[-1][1],row[-1][2])
		count += row_overlaps(main.track_data,a,b)
	if main.track_data._grid_road.is_empty():
		# Mile Oval's mesh is built as a fixed-width ribbon around its reference line.
		var circuit: Curve3D = main.race_control.circuit
		var width: float = manifest.racing_width_m
		for at in range(0,ceili(circuit.get_baked_length()),2):
			var p := circuit.sample_baked(at)
			var side := (circuit.sample_baked(at+1)-p).cross(Vector3.UP).normalized()*width*.5
			count += row_overlaps(main.track_data,p-side,p+side)
	return count

func row_overlaps(data, a: Vector3, b: Vector3) -> int:
	var width := a.distance_to(b)
	var steps := maxi(1,ceili(width))
	var inset := minf(.25/maxf(width,.001),.5)
	var count := 0
	for i in range(steps+1):
		var t := lerpf(inset,1.0-inset,float(i)/steps)
		if data.contains_pit_lane(a.lerp(b,t)+Vector3.UP*.025):
			count += 1
	return count

