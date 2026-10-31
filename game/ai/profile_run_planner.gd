extends RefCounted
## Live action preview for the active profile experiment. No control mutations.
## The production forecast includes measured speed, tow, acceleration, path
## length and corner loss. New interventions require full car clearance with
## positive closing; reaching overlap alone must not trigger an early pull-out.

func escape_clear(driver, candidate: float, leader: Dictionary, hold_s: float = 0.0) -> bool:
	var craft = driver.racecraft
	return craft._lane_change_fits_before_corner(driver,candidate,hold_s) and craft.lane_clear(driver,candidate,leader.car) and craft._close_pull_out_clear(driver,candidate,craft.lane_lateral(driver,candidate,0),leader)

func evaluate(driver, leader: Dictionary, follow_lane: float) -> Dictionary:
	var craft = driver.racecraft
	var goal: float = -(craft._body_end_extent(driver.car,true)+craft._body_end_extent(leader.car,false)+craft.rear_merge_bumper_margin_m)
	var result := {"action":"abandon","reason":"no_viable_run","lane":follow_lane,"hold_s":0.0,
		"leader":str(leader.car.name),"gap_m":leader.gap,"own_speed_mps":driver.car.speed_mps,
		"leader_speed_mps":leader.car.speed_mps,"profile_mps":driver.profile_speed,
		"requested_mps":driver.requested_speed,"tow":driver.car.slipstream_strength,"goal_gap_m":goal,"candidates":[]}
	var choices: Array[float] = [-1.0,1.0]
	var best_seconds := INF
	# Immediate viable moves take precedence over another build cycle.
	for hold_s in [0.0]+Array(craft.TOW_RUN_BUILD_TIMES):
		for candidate in choices:
			if is_equal_approx(candidate,follow_lane): continue
			var clear := escape_clear(driver,candidate,leader,hold_s)
			var forecast: Dictionary = driver.groove_speed.attack_forecast(driver,candidate,leader.car,leader.gap,hold_s,goal) if clear else {}
			var viable: bool = clear and forecast.get("viable",false) and driver.groove_speed.outside_pass_viable(driver,candidate,leader.car,leader.gap)
			result.candidates.append({"lane":candidate,"hold_s":hold_s,"escape_clear":clear,"viable":viable,"forecast":forecast})
			if viable and float(forecast.seconds) < best_seconds:
				best_seconds = forecast.seconds
				result.action = "pull_now" if is_zero_approx(hold_s) else "build_tow"
				result.reason = "live_forecast"
				result.lane = candidate
				result.hold_s = hold_s
				result["forecast"] = forecast
		if result.action != "abandon": break
	return result
