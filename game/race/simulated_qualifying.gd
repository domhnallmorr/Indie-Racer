extends RefCounted
## Clean-air qualifying estimate; independent draws leave race randomness intact.
const PacePerformance = preload("res://game/ai/icr2_performance.gd")

static func grid(roster, seed_value: int, track_id: String, profiles: Dictionary, reference: Dictionary) -> Array:
	var results: Array = []
	for entry in roster.entries:
		var ratings: Dictionary = roster.sample(entry,seed_value)
		var pace := 1.0
		if roster.data.get("ai_method","bicycle") == "ICR2":
			# Match the live controller's track conversion and pace compression.
			var reference_lap := float(reference.get("reference_lap_s",entry.icr2_lap_s))
			var raw_lap := float(entry.icr2_lap_s)
			var roster_reference := float(reference.get("roster_reference_lap_s",0.0))
			if roster_reference > 0.0:
				raw_lap *= reference_lap/roster_reference
			var spread := float(reference.get("driver_pace_spread",1.0))
			var lap := lerpf(reference_lap,raw_lap,spread)
			var performance = PacePerformance.new()
			performance.configure(int(ratings.variation_seed),str(entry.id),float(ratings.consistency),entry.get("icr2_performance",{}),track_id,raw_lap*spread/lap)
			pace = lap*(1.0+performance.offset(true))/float(reference.get("baseline_speed_scale",1.0))
		else:
			# Bicycle AI has no authored lap target: estimate from the same
			# cornering, braking and throttle ratings used by its controller.
			var profile: Dictionary = profiles[entry.spec.ai_class]
			var cornering := float(profile.cornering_utilisation)*lerpf(float(profile.get("minimum_cornering_factor",0.8)),1.0,float(ratings.cornering)/100.0)
			var braking := float(profile.braking_utilisation)*lerpf(0.65,1.0,float(ratings.braking)/100.0)
			var throttle := lerpf(0.6,1.0,float(ratings.throttle)/100.0)
			pace = 1.0/(0.7*sqrt(cornering)+0.15*braking+0.15*throttle)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(seed_value)+":"+roster.data.id+":"+entry.id+":"+track_id+":simulated_qualifying")
		# Two flying laps. Less consistent drivers have a wider attempt range.
		var variation := lerpf(0.004,0.001,clampf(float(ratings.consistency)/100.0,0.0,1.0))
		var total := pace*(2.0+rng.randf_range(-variation,variation)+rng.randf_range(-variation,variation))
		results.append({"id":entry.id,"total":total})
	results.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if a.total == b.total: return a.id < b.id
		return a.total < b.total)
	var order: Array = results.map(func(result: Dictionary): return result.id)
	order.append("player")
	return order
