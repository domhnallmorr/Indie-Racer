extends RefCounted
## Pure SI-unit shadow policy inspired by the recovered profile architecture.
## This is an adapted policy, not an exact NR2003 decision implementation.
## No scene queries, live state writes, random numbers or persistent decisions.
const LANES := [-1.0,0.0,1.0]
const LANE_CHANGE_COST_S := 0.15
const SWITCH_MARGIN_S := 0.20

func evaluate(snapshot: Dictionary) -> Dictionary:
	var fallback := 0.0
	if _number(snapshot.get("legacy_target_lane")):
		fallback = clampf(float(snapshot.legacy_target_lane),-1.0,1.0)
	for key in ["own_speed_mps","current_lane","legacy_target_lane","horizon_m"]:
		if not _number(snapshot.get(key)):
			return _invalid(fallback,"invalid_"+key)
	if float(snapshot.own_speed_mps) < 0 or float(snapshot.horizon_m) <= 0 or absf(float(snapshot.current_lane)) > 1 or absf(float(snapshot.legacy_target_lane)) > 1:
		return _invalid(fallback,"invalid_snapshot_range")
	var candidates = snapshot.get("candidates")
	var encounters = snapshot.get("encounters",[])
	if not candidates is Array or candidates.is_empty() or not encounters is Array:
		return _invalid(fallback,"invalid_candidate_or_encounter_list")
	var overlap = snapshot.get("overlap_width_m",2.5)
	var reserve = snapshot.get("following_margin_m",6.0)
	if not _number(overlap) or float(overlap) <= 0 or not _number(reserve) or float(reserve) < 0:
		return _invalid(fallback,"invalid_vehicle_clearance")
	for encounter in encounters:
		if not encounter is Dictionary:
			return _invalid(fallback,"invalid_encounter")
		for key in ["gap_m","lateral_m","speed_mps"]:
			if not _number(encounter.get(key)):
				return _invalid(fallback,"invalid_encounter_"+key)
		if float(encounter.speed_mps) < 0:
			return _invalid(fallback,"invalid_encounter_speed")
	var rows: Array[Dictionary] = []
	var seen: Array[float] = []
	for candidate in candidates:
		if not candidate is Dictionary:
			return _invalid(fallback,"invalid_candidate")
		if not _number(candidate.get("lane")) or not _number(candidate.get("travel_time_s")):
			return _invalid(fallback,"invalid_candidate_numbers")
		var lane := float(candidate.lane)
		if lane not in LANES or lane in seen or float(candidate.travel_time_s) <= 0:
			return _invalid(fallback,"invalid_candidate_range")
		if not candidate.get("clear") is bool or not candidate.get("fits_before_corner") is bool:
			return _invalid(fallback,"invalid_candidate_gates")
		if not encounters.is_empty() and not _number(candidate.get("lateral_m")):
			return _invalid(fallback,"missing_candidate_lateral_m")
		seen.append(lane)
		var row := {"lane":lane,"profile_time_s":float(candidate.travel_time_s),
			"traffic_delay_s":0.0,"lane_change_cost_s":absf(lane-float(snapshot.current_lane))*LANE_CHANGE_COST_S,
			"score_s":0.0,"eligible":true,"rejection":"","limiting_opponent":""}
		if not candidate.clear:
			row.eligible = false
			row.rejection = "occupied_corridor"
		elif not candidate.fits_before_corner:
			row.eligible = false
			row.rejection = "transition_before_corner"
		var constrained_time := float(candidate.travel_time_s)
		if row.eligible:
			for encounter in encounters:
				var gap := float(encounter.gap_m)
				if gap < 0 or gap >= float(snapshot.horizon_m) or absf(float(encounter.lateral_m)-float(candidate.lateral_m)) >= float(overlap):
					continue
				# Constant-speed queue estimate. Clearance gates remain authoritative;
				# no prediction of opponent lane changes or tow acceleration here.
				if float(encounter.speed_mps) <= 0.001:
					row.eligible = false
					row.rejection = "stopped_traffic_ahead"
					row.limiting_opponent = str(encounter.get("id",""))
					break
				var queue_time := (float(snapshot.horizon_m)-maxf(0.0,gap-float(reserve)))/float(encounter.speed_mps)
				if queue_time > constrained_time:
					constrained_time = queue_time
					row.limiting_opponent = str(encounter.get("id",""))
		row.traffic_delay_s = maxf(0.0,constrained_time-float(candidate.travel_time_s))
		row.score_s = constrained_time+float(row.lane_change_cost_s)
		if not is_finite(float(row.score_s)):
			return _invalid(fallback,"nonfinite_candidate_result")
		rows.append(row)
	var available: Array[Dictionary] = []
	for row in rows:
		if row.eligible: available.append(row)
	if available.is_empty():
		return {"valid":true,"chosen_lane":fallback,"reason":"no_eligible_candidate","candidates":rows}
	# Sort independently of caller order, with legacy commitment as tie breaker.
	available.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if not is_equal_approx(float(a.score_s),float(b.score_s)): return float(a.score_s) < float(b.score_s)
		var ad := absf(float(a.lane)-fallback)
		var bd := absf(float(b.lane)-fallback)
		if not is_equal_approx(ad,bd): return ad < bd
		return float(a.lane) < float(b.lane))
	var best: Dictionary = available[0]
	var reason := "lowest_predicted_time"
	for row in available:
		if is_equal_approx(float(row.lane),fallback) and float(row.score_s) <= float(best.score_s)+SWITCH_MARGIN_S:
			if float(row.lane) != float(best.lane): reason = "retain_commitment_within_margin"
			best = row
			break
	return {"valid":true,"chosen_lane":float(best.lane),"reason":reason,"candidates":rows}

func _invalid(fallback: float, reason: String) -> Dictionary:
	return {"valid":false,"chosen_lane":fallback,"reason":reason,"candidates":[]}

func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
