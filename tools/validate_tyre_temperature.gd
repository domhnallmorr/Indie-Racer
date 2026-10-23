extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func cross_gate(timing: Node, entry: Dictionary, index: int, at: float, reverse := false) -> void:
	var gate: Dictionary = timing.gates[index]
	var center := Vector3(gate.point[0],.1,gate.point[2])
	var normal := Vector3(gate.normal[0],0,gate.normal[2])
	if reverse: normal = -normal
	entry.previous = center-normal*2
	timing.sample(entry,center+normal*2,at-1,at+1)

func lap(timing: Node, entry: Dictionary, at: float) -> void:
	for index in range(1,timing.gates.size()):
		cross_gate(timing,entry,index,at+index)
	cross_gate(timing,entry,0,at+10)

func validate() -> void:
	root.set_meta("roster_selection",{"session_mode":"race","file":"res://content/rosters/icr2_test/manifest.json","seed":1234})
	var main = load("res://game/main/main.tscn").instantiate()
	main.player_telemetry_enabled = false
	root.add_child(main)
	var timing = main.lap_timing
	for entry in timing.entries:
		var state = entry.car.player_state
		check(state.tyre_warmup_laps == 0 and is_equal_approx(state.tyre_grip_multiplier(),.9),"Every car starts cold")
		state.complete_tyre_lap(state.tyre_set_id)
		check(state.tyre_warmup_laps == 0,"Formation does not heat tyres")
	main.session.status = main.session.Status.RUNNING
	for entry in timing.entries:
		var state = entry.car.player_state
		state.engine_running = true
		state.is_in_pit_lane = false
		state.pit_stall_state = state.StallState.NONE
		cross_gate(timing,entry,0,1)
		check(state.tyre_warmup_laps == 0,"First crossing gives no free heat")
		for count in range(1,6):
			lap(timing,entry,count*20)
			var heat: float = float(mini(count,4))/4.0
			check(state.tyre_warmup_laps == mini(count,4),"Valid laps heat player and AI, capped at four")
			check(is_equal_approx(state.tyre_grip_multiplier(),lerpf(.9,1.0,heat)),"Grip recovers in four equal steps")
			check(is_equal_approx(state.tyre_pace_penalty_s(),2.0*(1.0-heat)),"AI cold pace penalty recovers with heat")
		# Replacing a set during a lap must not credit the preceding stint.
		state.replace_tyres()
		lap(timing,entry,140)
		check(state.tyre_warmup_laps == 0,"Replacement mid-lap cannot inherit a warm-up lap")
		lap(timing,entry,160)
		check(state.tyre_warmup_laps == 1,"First full lap on replacement earns heat")
		cross_gate(timing,entry,0,180,true)
		cross_gate(timing,entry,0,182)
		cross_gate(timing,entry,0,184)
		check(state.tyre_warmup_laps == 1,"Reverse and skipped gates give no heat")
		state.is_in_pit_lane = true
		lap(timing,entry,200)
		check(state.tyre_warmup_laps == 1,"Pit-lane completion gives no heat")
		state.is_in_pit_lane = false
		state.tyre_condition = .5
		check(is_equal_approx(state.tyre_grip_multiplier(),.925*.925),"Wear and temperature grip penalties combine")
		state.punctured = true
		check(is_equal_approx(state.tyre_grip_multiplier(),.925*.925*.65),"Puncture penalty remains independent")
		state.replace_tyres()
		check(state.tyre_warmup_laps == 0 and state.tyre_condition == 1.0 and not state.punctured,"Replacement resets wear, heat and puncture")
	var panel = main.get_node("HUD/BlackBox")
	panel.refresh()
	check(panel.tyre_temperature.text.contains("Cold tyres") and panel.tyre_temperature.text.contains("0/4"),"F4 exposes cold tyres")
	main.player_state.tyre_warmup_laps = 4
	panel.refresh()
	check(panel.tyre_temperature.text.contains("At temperature"),"F4 exposes full temperature")
	panel.select_page(3)
	await process_frame
	await process_frame
	check(panel.tyre_temperature.get_global_rect().end.x <= panel.get_global_rect().end.x-10,"Temperature text fits panel width")
	check(panel.tyre_temperature.get_global_rect().end.y <= panel.footer.get_global_rect().position.y,"Temperature text fits above footer")
	main.session.session_type = main.session.SessionType.QUALIFYING
	main.player_state.replace_tyres()
	check(main.player_state.tyre_grip_multiplier() == 1.0 and main.player_state.tyre_pace_penalty_s() == 0.0,"Qualifying keeps fixed grip")
	for mode in [main.session.SessionType.PRACTICE,main.session.SessionType.PRIVATE_TESTING]:
		main.session.session_type = mode
		main.player_state.complete_tyre_lap(main.player_state.tyre_set_id)
		check(main.player_state.tyre_warmup_laps > 0,"Practice and testing warm tyres")
	main.session.status = main.session.Status.FINISHED
	var before: int = main.player_state.tyre_warmup_laps
	main.player_state.complete_tyre_lap(main.player_state.tyre_set_id)
	check(main.player_state.tyre_warmup_laps == before,"Finished session cannot heat tyres")
	main.free()
	for failure in failures:
		push_error(failure)
	print("TYRE TEMPERATURE PASSED" if failures.is_empty() else "TYRE TEMPERATURE FAILED: "+str(failures))
	quit(0 if failures.is_empty() else 1)
