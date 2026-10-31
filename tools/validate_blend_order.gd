extends SceneTree
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func run() -> void:
	root.set_meta("race_event_directory","res://tmp/indy_caution_report/unit_events")
	root.set_meta("roster_selection",{"track_id":"indianapolis","session_mode":"race","race_laps":200,"file":"res://content/rosters/icr2_test/manifest.json","seed":42,"incident_mode":"off","ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	main.session.show_green()
	var c = main.race_control
	c.phase = c.Phase.OPEN
	var a = main.ai_cars[0]
	var b = main.ai_cars[1]
	var human = main.player
	for car in [a,b]:
		car.get_node("Driver").mode = car.get_node("Driver").Mode.FORMATION
		car.player_state.is_in_pit_lane = false
	# Cross both streams in one observation. b crosses later than the player,
	# even though b is visited first in the entrant list.
	var points := {a:[4.0,6.0],b:[-8.0,2.0],human:[-2.0,2.0]}
	for car in [a,b,human]:
		c.blend_previous[car] = c.blend_point+c.blend_heading*points[car][0]
		car.global_position = car.track.to_global(c.blend_point+c.blend_heading*points[car][1])
		c.progress[car] = c.position_of(car)
		c.last_position[car] = c.position_of(car)
	c.queue.assign([a,b])
	c.pit_pending[human] = true
	c._observe_race()
	check(c.queue == [a,human,b],"Interpolated crossing must beat observation order")
	check(c.merging.has(human) and not c.pit_pending.has(human),"Human must reserve exactly one blend slot")
	c._observe_race()
	check(c.queue == [a,human,b],"Remaining beyond line must not assign again")
	# Repeat for an AI return on the actual pit route plane.
	c.queue.assign([a,human])
	c.pit_pending[b] = true
	b.get_node("Driver").mode = b.get_node("Driver").Mode.PIT_EXIT
	c.blend_previous[b] = c.blend_point-c.blend_heading
	b.global_position = b.track.to_global(c.blend_point+c.blend_heading)
	human.global_position = human.track.to_global(c.blend_point-c.blend_heading*30)
	c.blend_previous[human] = human.track.to_local(human.global_position)
	c._observe_race()
	check(c.queue == [a,b,human],"AI and human must share blend insertion rules")
	# Geometry around lap zero must preserve the head/tail relationship.
	c.blend_samples.clear()
	for car in [a,b,human]:
		var at: float = {a:20.0,b:c.length-20.0,human:0.0}[car]
		car.global_position = car.track.to_global(c.circuit.sample_baked(at))
		c.progress[car] = 20.0 if car == a else -20.0
		c.last_position[car] = at
	c.queue.assign([a,b])
	c._blend_insert(human)
	check(c.queue == [a,human,b],"Blend ordering must wrap across start/finish")
	# Ghosted traffic in the lane still requires braking; a parked box does not.
	a.global_position = a.track.to_global(c.blend_point-c.blend_heading*50)
	a.global_basis = Basis.looking_at(c.blend_heading)
	b.global_position = a.global_position+c.blend_heading*10
	b.global_basis = a.global_basis
	a.speed_mps = 20
	b.speed_mps = 0
	b.set_meta("pit_ghost",true)
	b.player_state.is_in_pit_lane = true
	var ad = a.get_node("Driver")
	var bd = b.get_node("Driver")
	ad.mode = ad.Mode.PIT_EXIT
	bd.mode = bd.Mode.WAITING
	check(c.pit_follow_speed(a,30) == 30,"Parked box must not block pit traffic")
	bd.mode = bd.Mode.PIT_EXIT
	check(c.pit_follow_speed(a,30) < 3,"Stopped ghost in lane must retain following protection")
	ad.car_ghost = true
	check(ad._traffic_speed(30) < 3,"Ghost driver must apply pit following before returning its speed")
	bd.index = 0
	check(not ad._departure_clear(),"Adjacent pull-out must reserve the shared exit lane")
	bd.index = 30
	b.global_position = a.to_global(Vector3(3,0,30))
	b.speed_mps = 20
	check(not ad._departure_clear(),"Traffic approaching from behind must hold a stall release")
	bd.mode = bd.Mode.WAITING
	check(ad._departure_clear(),"Parked adjacent boxes must not deadlock release")
	var path: String = c.event_path
	main.free()
	var count := 0
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.is_empty(): continue
		var row = JSON.parse_string(line)
		if row.event == "blend_order": count += 1
	check(count == 3,"One log entry per actual assignment, telemetry off")
	for failure in failures: push_error(failure)
	print("BLEND ORDER ","PASSED" if failures.is_empty() else "FAILED")
	quit(0 if failures.is_empty() else 1)
