extends SceneTree
## Shared Indy stint calibration, including reduced tanks and AI strategy bonuses.
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"race","race_laps":100,"player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	var state = main.player_state
	var lap: float = main.track_data.circuit_length_m
	check(is_equal_approx(state.fuel_capacity_gal/state.fuel_per_lap_gal,35.0),"Player full tank covers 35 Indy laps")
	check(is_equal_approx(state.fuel_per_lap_gal,1.0),"Player burns one gallon per Indy lap")
	check(is_equal_approx(state.tyre_life_m/state.TYRE_LIFE_M,35.0/24.0/0.9),"Indy player wear is reduced by 10 percent after stint scaling")
	main.session.status = main.session.Status.RUNNING
	state.pit_stall_state = state.StallState.NONE
	state.is_in_pit_lane = false
	state.engine_running = true
	state.tyre_wear_rate = 1.0
	state.consume_distance(lap*34.0)
	check(is_equal_approx(state.fuel_gal,1.0),"One lap of fuel remains after 34 laps")
	state.consume_distance(lap)
	check(state.fuel_gal < .001,"Full tank runs out at 35 laps")
	check(is_equal_approx(state.tyre_condition,.46),"Player loses 54 percent condition instead of 60 percent over 35 laps")
	for car in main.ai_cars:
		var ai = car.player_state
		var extra: float = car.get_node("Driver").race_plan.extra_range_laps
		check(is_equal_approx(ai.fuel_capacity_gal/ai.fuel_per_lap_gal,35.0+extra),"AI gets 35-lap baseline plus existing strategy bonus")
		check(is_equal_approx(ai.tyre_life_m/ai.TYRE_LIFE_M,35.0/24.0),"AI retains existing Indy tyre life")
		ai.is_in_pit_lane = false
		ai.pit_stall_state = ai.StallState.NONE
		ai.tyre_wear_rate = 1.0
		ai.engine_running = true
		ai.consume_distance(lap*35.0)
		check(is_equal_approx(ai.fuel_gal,maxf(0.0,35.0*extra/(35.0+extra))),"AI fuel burn honors shorter and longer strategies")
		check(is_equal_approx(ai.tyre_condition,.4),"AI rolling wear remains unchanged over 35 laps")
	state.start_refuelling(10.0)
	state._physics_process(10.0)
	check(is_equal_approx(state.fuel_gal,35.0) and state.tyre_condition == 1.0,"Service restores a full tank and fresh tyres")
	state.configure_fuel(main.player.parameters.values,3.0)
	main._configure_track_fuel(state)
	check(is_equal_approx(state.fuel_gal/state.fuel_per_lap_gal,3.0),"Three-gallon race tank covers three Indy laps")
	check(is_equal_approx(state.tyre_life_m/state.TYRE_LIFE_M,35.0/24.0/0.9),"Small tanks preserve reduced Indy player wear without compounding")
	# Replay measured player contact/scrub wear at the new full-tank distance.
	var stint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/indy_tyre_stint_2026_10_16.json"))
	var sim = main.player.sim
	for i in range(4):
		# The historical fixture uses a 25% reference load per wheel.
		var axle_share: float = sim.p.front_weight_fraction if i < 2 else 1.0-sim.p.front_weight_fraction
		var metres: float = lerpf(stint.plain_contact_m[i],stint.load_weighted_contact_m[i]/(2.0*axle_share),sim.TYRE_ROLLING_LOAD_SENSITIVITY)+sim.TYRE_SCRUB_WEAR_SCALE*stint.post_peak_scrub_equivalent_m[i]
		var extended_wear: float = metres*stint.first.fuel_gal/stint.fuel_used_gal*(35.0/24.0)
		check(1.0-extended_wear/state.tyre_life_m*1.15 > .15,"Recorded player tyre survives 35 laps at maximum wear rate, wheel "+str(i))
	var other = load("res://game/race/track_session_data.gd").new()
	check(other.load_config("res://content/tracks/mile_oval/session.json") == OK,"Mile oval configuration loads")
	main.track_data = other
	main.track_session_file = "res://content/tracks/mile_oval/session.json"
	state.configure_fuel(main.player.parameters.values)
	main._configure_track_fuel(state)
	check(is_equal_approx(state.fuel_gal/state.fuel_per_lap_gal,60.0) and state.tyre_life_m == state.TYRE_LIFE_M,"Other tracks retain existing fuel and tyre calibration")
	main.free()
	for failure in failures:
		push_error(failure)
	print("INDY FUEL RANGE PASSED" if failures.is_empty() else "INDY FUEL RANGE FAILED: "+str(failures))
	quit(0 if failures.is_empty() else 1)
