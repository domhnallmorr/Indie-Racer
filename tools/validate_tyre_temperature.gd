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
		check(state.tyre_warmup_laps == 0 and is_equal_approx(state.tyre_grip_multiplier(),.925),"Every car starts with 92.5 percent cold grip")
		state.complete_tyre_lap(state.tyre_set_id)
		check(state.tyre_warmup_laps == 0,"Formation does not heat tyres")
	main.session.status = main.session.Status.RUNNING
	for entry in timing.entries:
		var state = entry.car.player_state
		state.engine_running = true
		state.is_in_pit_lane = false
		state.pit_stall_state = state.StallState.NONE
		cross_gate(timing,entry,0,1)
		check(state.tyre_warmup_laps == 0 and state.tyre_outlap_completed,"Outlap earns modest heat without claiming a full lap")
		check(is_equal_approx(state.tyre_grip_multiplier(),.934375),"Outlap raises grip to 93.4375 percent")
		cross_gate(timing,entry,0,3)
		check(is_equal_approx(state.tyre_temperature_fraction(),.125),"Repeated finish crossings cannot repeat outlap heat")
		for count in range(1,6):
			lap(timing,entry,count*20)
			var heat: float = minf(1.0,float(count)/4.0+.125)
			check(state.tyre_warmup_laps == mini(count,4),"Valid laps heat player and AI, capped at four")
			check(is_equal_approx(state.tyre_grip_multiplier(),lerpf(.925,1.0,heat)),"Grip recovers over four laps after modest outlap heat")
			check(is_equal_approx(state.tyre_pace_penalty_s(),2.0*(1.0-heat)),"AI cold pace penalty recovers with heat")
		# Replacing a set during a lap must not credit the preceding stint.
		state.replace_tyres()
		lap(timing,entry,140)
		check(state.tyre_warmup_laps == 0 and is_equal_approx(state.tyre_temperature_fraction(),.125),"Replacement mid-lap earns only outlap heat")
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
		check(is_equal_approx(state.tyre_grip_multiplier(),.925*.953125),"Wear and temperature grip penalties combine")
		state.punctured = true
		check(is_equal_approx(state.tyre_grip_multiplier(),.925*.953125*.65),"Puncture penalty remains independent")
		state.replace_tyres()
		check(state.tyre_warmup_laps == 0 and not state.tyre_outlap_completed and state.tyre_condition == 1.0 and not state.punctured,"Replacement resets wear, outlap heat and puncture")
		state.is_in_pit_lane = true
		timing.invalidate(entry.car)
		cross_gate(timing,entry,0,240)
		check(not state.tyre_outlap_completed,"Crossing while in pit lane cannot earn outlap heat")
		state.is_in_pit_lane = false
		timing.invalidate(entry.car)
		cross_gate(timing,entry,0,260)
		check(state.tyre_outlap_completed,"First on-track crossing after departure earns outlap heat")
		state.replace_tyres()
	var panel = main.get_node("HUD/BlackBox")
	panel.refresh()
	check(panel.tyre_temperature.text.contains("Cold tyres") and panel.tyre_temperature.text.contains("0/4"),"F5 exposes cold tyres")
	main.player_state.complete_tyre_lap(main.player_state.tyre_set_id,true)
	panel.refresh()
	check(panel.tyre_temperature.text.contains("Warming") and panel.temperature_grip.text == "93.4%","F5 shows outlap warmth before first full lap")
	main.player_state.tyre_warmup_laps = 4
	panel.refresh()
	check(panel.tyre_temperature.text.contains("At temperature"),"F5 exposes full temperature")
	panel.select_page(4)
	await process_frame
	await process_frame
	check(panel.tyre_temperature.get_global_rect().end.x <= panel.temperature_grip.global_position.x,"Warm-up status clears grip value")
	check(panel.temperature_grip.get_global_rect().end.x <= panel.get_global_rect().end.x-10,"Temperature text fits panel width")
	check(panel.tyre_temperature.get_global_rect().end.y <= panel.get_global_rect().end.y,"Temperature text fits in panel")
	main.session.session_type = main.session.SessionType.QUALIFYING
	panel.refresh()
	check(not panel.temperature_grip.visible and not panel.tyre_bar.visible and panel.tyre_rows[0][1].text == "—","No wear or warm-up readings during qualifying")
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
