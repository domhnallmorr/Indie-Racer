extends SceneTree
## Actual Godot RNG and live controller targets; equal fuel/tyres, no traffic.
const Roster = preload("res://game/race/roster_data.gd")
const PaceVariation = preload("res://game/ai/icr2_performance.gd")
const SEEDS := 2048
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var roster = Roster.new()
	check(roster.load_roster("res://content/rosters/irl_2001/manifest.json"),str(roster.errors))
	var report := {"seeds":SEEDS,"measurement":"Equal-condition clean-air lap targets, not race wins or measured laps","tracks":{}}
	var sweep_tracks := [] if "--live-only" in OS.get_cmdline_user_args() else ["mile_oval","indianapolis","texas","michigan","surfers_paradise"]
	for track_id in sweep_tracks:
		var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/"+track_id+"/ai/race.lp.json"))
		var qualifying_counts := {}
		var race_counts := {}
		var phase_counts := {}
		var mean_targets := {}
		var changed := 0
		for seed_value in range(SEEDS):
			var best_q := INF
			var best_r := INF
			var quickest_q := ""
			var quickest_r := ""
			var phase_best := [INF,INF,INF]
			var phase_ids := ["","",""]
			for entry in roster.entries:
				var sampled: Dictionary = roster.sample(entry,seed_value)
				var model = PaceVariation.new()
				var base: float = entry.icr2_lap_s
				if profile.get("roster_reference_lap_s",0.0) > 0.0:
					base *= profile.reference_lap_s/profile.roster_reference_lap_s
				var raw_base := base
				var spread: float = profile.get("driver_pace_spread",1.0)
				base = lerpf(profile.reference_lap_s,base,spread)
				var q_scale := raw_base*spread/base
				model.configure(int(sampled.variation_seed),entry.id,sampled.consistency,entry.icr2_performance,track_id,q_scale)
				var repeat = PaceVariation.new()
				repeat.configure(int(sampled.variation_seed),entry.id,sampled.consistency,entry.icr2_performance,track_id,q_scale)
				check(model.offset(true) == repeat.offset(true),"Seed repeats qualifying")
				check(model.race_aptitude == 0.0,"Authored qualifying does not penalise race pace")
				var q: float = base*(1.0+model.offset(true))
				var r: float = base*(1.0+model.offset(false))
				mean_targets[entry.id] = mean_targets.get(entry.id,0.0)+r/SEEDS
				if q < best_q:
					best_q = q
					quickest_q = entry.id
				if r < best_r:
					best_r = r
					quickest_r = entry.id
				# Equal-age tyres at 10%, 50%, 90% of a 100-lap race.
				for lap in range(1,91):
					model.advance(profile.reference_lap_s,lap/25,profile.reference_lap_s)
					repeat.advance(profile.reference_lap_s,lap/25,profile.reference_lap_s)
					if lap in [10,50,90]:
						var phase: int = [10,50,90].find(lap)
						var offset: float = model.offset(false,lap/100.0)
						check(offset == repeat.offset(false,lap/100.0),"Seed repeats through tyre changes and race trends")
						check(absf(offset) <= model.MAX_TOTAL_OFFSET,"Combined bound respected")
						var target: float = base*(1.0+offset)
						if target < phase_best[phase]:
							phase_best[phase] = target
							phase_ids[phase] = entry.id
			qualifying_counts[quickest_q] = qualifying_counts.get(quickest_q,0)+1
			race_counts[quickest_r] = race_counts.get(quickest_r,0)+1
			for identity in phase_ids:
				phase_counts[identity] = phase_counts.get(identity,0)+1
			if quickest_q != quickest_r:
				changed += 1
		check(race_counts.size() >= 5,track_id+": at least five different quickest race starters")
		check(qualifying_counts.size() >= 5,track_id+": at least five different quickest qualifiers")
		check(changed > SEEDS/4,track_id+": qualifying and race quickest often differ")
		check(race_counts.get("Sharpe",0) < SEEDS*.4,track_id+": Sharp does not dominate")
		if track_id in ["mile_oval","michigan","surfers_paradise"]:
			check(mean_targets.Hornish < mean_targets.Sharpe and mean_targets.Lazier < mean_targets.Sharpe,track_id+": season leaders have stronger mean race targets")
		report.tracks[track_id] = {"quickest_qualifying":qualifying_counts,"quickest_race_start":race_counts,"quickest_race_phases":phase_counts,"different_qualifying_race_leader":changed,"mean_race_targets_s":mean_targets}
		print(track_id+": Q "+str(qualifying_counts)+" R "+str(race_counts)+" phases "+str(phase_counts))
	# Load real controllers on representative oval profiles; check settings reach
	# the shared target used by both native and GDScript planning.
	for track_id in ["mile_oval","indianapolis","texas"]:
		root.set_meta("roster_selection",{"file":"res://content/rosters/irl_2001/manifest.json","seed":42,"track_id":track_id,"session_mode":"practice","ai_telemetry":false,"player_telemetry":false})
		var main = load("res://game/main/main.tscn").instantiate()
		root.add_child(main)
		for entry in roster.entries:
			var driver = main.get_node("AI_"+entry.id+"/Driver")
			check(driver.profile_ready,track_id+": controller configured")
			var p: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/"+track_id+"/ai/race.lp.json"))
			var raw: float = entry.icr2_lap_s*p.reference_lap_s/p.get("roster_reference_lap_s",p.reference_lap_s)
			var scale: float = raw*p.get("driver_pace_spread",1.0)/driver.base_lap_target_s
			check(is_equal_approx(driver.performance.qualifying_aptitude,entry.icr2_performance.qualifying_offset*scale),"Authored qualifying reaches live controller")
			check(is_equal_approx(driver.performance.track_offset,entry.icr2_performance.track_offsets.get(track_id,0.0)),"Track affinity reaches live controller")
			driver.car.player_state.tyre_condition = 1.0
			driver.car.player_state.tyre_warmup_laps = driver.car.player_state.TYRE_WARMUP_LAPS
			main.session.start_qualifying()
			driver.car.player_state.fuel_gal = 0.0
			var q: float = driver.target_lap_s()
			main.session.start_practice()
			driver.car.player_state.fuel_gal = 0.0
			var r: float = driver.target_lap_s()
			var common_offset: float = driver.performance.track_offset+driver.performance.weekend
			var limit := PaceVariation.MAX_TOTAL_OFFSET
			var qualifying_offset := clampf(common_offset+entry.icr2_performance.qualifying_offset*scale,-limit,limit)
			var race_offset := clampf(common_offset+driver.performance.stint+driver.performance.race_form,-limit,limit)
			var expected: float = driver.base_lap_target_s*(qualifying_offset-race_offset)/(driver.baseline_speed_scale*driver.strength_speed_scale)
			check(absf(q-r-expected) < 0.000001,"Live qualifying/race separation %s/%s: got %.8f expected %.8f" % [track_id,entry.id,q-r,expected])
		main.free()
	var output := "res://builds/irl_2001_balance_live.json" if sweep_tracks.is_empty() else "res://builds/irl_2001_balance.json"
	var file = FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	for failure in failures:
		push_error(failure)
	print("2001 BALANCE PASSED" if failures.is_empty() else "2001 BALANCE FAILED: "+str(failures.size()))
	quit(0 if failures.is_empty() else 1)
