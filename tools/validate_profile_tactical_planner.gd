extends SceneTree
const Planner = preload("res://game/ai/profile_tactical_planner.gd")

func candidate(lane: float,time: float) -> Dictionary:
	return {"lane":lane,"travel_time_s":time,"clear":true,"fits_before_corner":true,"lateral_m":lane*4.0}

func snapshot() -> Dictionary:
	return {"index":0,"own_speed_mps":20.0,"current_lane":0.0,"legacy_target_lane":0.0,"horizon_m":100.0,
		"candidates":[candidate(-1,5.0),candidate(0,5.0),candidate(1,5.0)],"encounters":[]}

func _initialize() -> void:
	var planner := Planner.new()
	var sample := snapshot()
	var before := sample.duplicate(true)
	var result: Dictionary = planner.evaluate(sample)
	assert(result.valid and result.chosen_lane == 0.0,"Tie retains existing lane")
	assert(sample == before,"Evaluation must not mutate its snapshot")
	assert(result == planner.evaluate(sample),"Evaluation must be deterministic")
	sample.candidates[0].travel_time_s = 4.0
	result = planner.evaluate(sample)
	assert(result.chosen_lane == -1.0,"A useful clear alternative can win")
	sample.candidates[0].clear = false
	result = planner.evaluate(sample)
	assert(result.chosen_lane == 0.0 and result.candidates[0].rejection == "occupied_corridor","Blocked quicker lane must be rejected")
	sample.candidates[0].clear = true
	sample.candidates[0].fits_before_corner = false
	result = planner.evaluate(sample)
	assert(result.chosen_lane == 0.0 and result.candidates[0].rejection == "transition_before_corner","Corner gate must reject transition")
	sample = snapshot()
	sample.encounters = [{"id":"leader","gap_m":10.0,"lateral_m":0.0,"speed_mps":10.0}]
	result = planner.evaluate(sample)
	assert(result.chosen_lane != 0.0 and result.candidates[1].traffic_delay_s > 4.0,"Slower leader adds a queue delay")
	sample.encounters[0].speed_mps = 0.0
	result = planner.evaluate(sample)
	assert(result.chosen_lane != 0.0 and result.candidates[1].rejection == "stopped_traffic_ahead","Stopped leader rejects occupied progress corridor")
	sample.encounters[0].gap_m = -10.0
	result = planner.evaluate(sample)
	assert(result.chosen_lane == 0.0,"Rear traffic does not become a front queue")
	sample = snapshot()
	sample.candidates[0].travel_time_s = 4.7
	result = planner.evaluate(sample)
	assert(result.chosen_lane == 0.0 and result.reason == "retain_commitment_within_margin","Small gain must not undo existing commitment")
	sample.candidates.reverse()
	assert(planner.evaluate(sample).chosen_lane == 0.0,"Input order must not alter ranking")
	sample = snapshot()
	for row in sample.candidates: row.clear = false
	result = planner.evaluate(sample)
	assert(result.valid and result.chosen_lane == 0.0 and result.reason == "no_eligible_candidate","No candidate falls back without fake clearance")
	sample = snapshot()
	sample.candidates[0].travel_time_s = INF
	result = planner.evaluate(sample)
	assert(not result.valid and result.chosen_lane == 0.0,"Invalid profile fails closed")
	assert(JSON.stringify(result).find("inf") < 0,"Decision output must be JSON finite")
	sample = snapshot()
	sample.encounters = [{"id":"bad","gap_m":1.0,"lateral_m":0.0,"speed_mps":NAN}]
	assert(not planner.evaluate(sample).valid,"Invalid encounter must not influence a decision")
	sample = snapshot()
	sample.legacy_target_lane = NAN
	result = planner.evaluate(sample)
	assert(not result.valid and is_finite(float(result.chosen_lane)),"Invalid fallback must remain JSON finite")
	sample = snapshot()
	sample.candidates[1].erase("clear")
	assert(not planner.evaluate(sample).valid,"Missing clearance gate must fail closed")
	sample = snapshot()
	sample.candidates.append(candidate(-1,4.0))
	assert(not planner.evaluate(sample).valid,"Duplicate candidates must be rejected")
	print("PROFILE TACTICAL PLANNER PASSED: pure deterministic ranking, traffic delay, clearance, hysteresis and finite fallback.")
	quit()
