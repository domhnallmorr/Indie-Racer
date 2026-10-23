extends SceneTree
## Relative stint changes over many seeds, using production pace/tyre curves.
const PaceModel = preload("res://game/ai/icr2_performance.gd")
const IDS = ["Hornish","Lazier","Sharpe","GregRay","Castroneves","DeFerran","Cheever","JaquesLazier","Buhl","MichaelAndretti"]
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var roster = preload("res://game/race/roster_data.gd").new()
	check(roster.load_roster("res://content/rosters/irl_2001/manifest.json"),str(roster.errors))
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/race.lp.json"))
	var previous: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://builds/indy_clean_air_wear_50_laps.json"))
	var anchor: Dictionary = previous.drivers.Hornish
	var distance: float = (1.0-anchor.laps[24].tyre_condition)*anchor.tyre_life_m/(anchor.tyre_wear_rate*26.0)
	var totals := {"pairs":0,"in_target":0,"above_target":0,"stints":0,"stints_with_target":0,"max_change":0.0}
	var shape_counts := {"balanced":0,"hold":0,"fade":0}
	var mean_curve := 0.0
	var curve_samples := 0
	var seed42 := {}
	for seed_value in range(512):
		var changes := [{},{}]
		for entry in roster.entries:
			if entry.id not in IDS: continue
			var sampled: Dictionary = roster.sample(entry,seed_value)
			var settings: Dictionary = entry.icr2_performance
			var model = PaceModel.new()
			var repeat = PaceModel.new()
			model.configure(sampled.variation_seed,entry.id,sampled.consistency,settings,"indianapolis")
			repeat.configure(sampled.variation_seed,entry.id,sampled.consistency,settings,"indianapolis")
			var wear_rng := RandomNumberGenerator.new()
			wear_rng.seed = int(sampled.variation_seed) ^ 0x71AE
			var wear_rate := wear_rng.randf_range(.85,1.15)
			var base: float = entry.icr2_lap_s*profile.reference_lap_s/profile.roster_reference_lap_s
			for stint in range(2):
				var targets: Array[float] = []
				for lap in range(1,26):
					var start_age := float(lap if stint == 0 else lap-1)
					var condition: float = 1.0-(start_age+.5)*distance/anchor.tyre_life_m*wear_rate
					model.advance(profile.reference_lap_s*.5,stint+1,profile.reference_lap_s)
					repeat.advance(profile.reference_lap_s*.5,stint+1,profile.reference_lap_s)
					var curve: float = model.tyre_curve_offset(condition)
					check(curve == repeat.tyre_curve_offset(condition),"Per-set curves repeat")
					check(absf(curve) <= settings.tyre_curve_range,"Tyre curve bounded")
					check(model.tyre_curve_offset(1.0) == 0.0 and model.tyre_curve_offset(0.0) == 0.0,"Fresh and fully-worn endpoints preserved")
					var fraction := (stint*25+lap-.5)/50.0
					targets.append((base*(1.0+model.offset(false,fraction)+curve)+.436+(1.0-condition)*2.0)/1.03)
					mean_curve += curve
					curve_samples += 1
					model.advance(profile.reference_lap_s*.5,stint+1,profile.reference_lap_s)
					repeat.advance(profile.reference_lap_s*.5,stint+1,profile.reference_lap_s)
					if lap == 1:
						shape_counts[model.tyre_curve_kind] += 1
						var previous_penalty := 0.0
						for percent in range(101):
							var worn := percent/100.0
							var penalty: float = 2.0*worn+base*model.tyre_curve_offset(1.0-worn)
							check(penalty+0.000001 >= previous_penalty,"More wear never improves the underlying tyre curve")
							previous_penalty = penalty
				# Match the measured report's five-lap windows, excluding initial laps.
				var early := 0.0
				var late := 0.0
				for at in range(5):
					early += targets[at+(2 if stint == 0 else 0)]/5.0
					late += targets[20+at]/5.0
				changes[stint][entry.id] = late-early
		for stint in range(2):
			var any_target := false
			for a in range(IDS.size()):
				for b in range(a+1,IDS.size()):
					var gain: float = absf(changes[stint][IDS[a]]-changes[stint][IDS[b]])
					totals.pairs += 1
					totals.max_change = maxf(totals.max_change,gain)
					if gain >= .2 and gain <= .4:
						totals.in_target += 1
						any_target = true
					elif gain > .4:
						totals.above_target += 1
			totals.stints += 1
			if any_target: totals.stints_with_target += 1
		if seed_value == 42: seed42 = {"changes":changes}
	var fraction: float = float(totals.in_target)/totals.pairs
	check(fraction > .08 and fraction < .45,"Two-to-four-tenths changes occur in a minority of pairings")
	check(float(totals.above_target)/totals.pairs < .12,"Larger swings remain uncommon")
	check(absf(mean_curve/curve_samples) < .0002,"Curves remain centred across seeds")
	# Confirm the real controller applies the new curve to its shared target,
	# including exclusions for qualifying and disabled performance diagnostics.
	root.set_meta("roster_selection",{"file":"res://content/rosters/irl_2001/manifest.json","track_id":"indianapolis","seed":42,"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	for car in main.ai_cars:
		var driver = car.get_node("Driver")
		var model = driver.performance
		var state = car.player_state
		model.advance(1.0,state.tyre_set_id,driver.reference_lap_s)
		state.tyre_condition = .55
		state.tyre_warmup_laps = state.TYRE_WARMUP_LAPS
		var curve: float = model.tyre_curve_offset(state.tyre_condition)
		var target: float = driver.target_lap_s()
		var saved_range: float = model.tyre_curve_range
		model.tyre_curve_range = 0.0
		var expected: float = driver.base_lap_target_s*curve/(driver.baseline_speed_scale*driver.strength_speed_scale)
		check(absf(target-driver.target_lap_s()-expected) < .000001,"Tyre curve reaches actual native/GDScript lap target")
		model.tyre_curve_range = saved_range
		model.enabled = false
		check(model.tyre_curve_offset(.55) == 0.0,"Diagnostics can disable the curve")
		model.enabled = true
	main.session.start_qualifying()
	for car in main.ai_cars:
		check(car.get_node("Driver").tyre_pace_penalty_s() == 0.0,"Qualifying excludes race tyre degradation")
	await process_frame
	main.free()
	var report := {"seeds":512,"totals":totals,"curve_counts":shape_counts,"mean_curve_offset":mean_curve/curve_samples,"seed42":seed42,"measurement":"Mid-lap target estimates; live laps validated separately","passed":failures.is_empty()}
	var file = FileAccess.open("res://builds/icr2_stint_balance.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	for failure in failures: push_error(failure)
	print(JSON.stringify(report))
	print("STINT BALANCE PASSED" if failures.is_empty() else "STINT BALANCE FAILED")
	quit(0 if failures.is_empty() else 1)
