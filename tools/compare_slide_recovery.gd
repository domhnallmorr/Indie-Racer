extends "res://tools/compare_tyre_falloff.gd"
## Reproducible A/B calibration experiment; never writes driving settings.
const Config = preload("res://game/vehicle/physics_config.gd")
var calibration := Vector2(2.0,20.0)

func make_sim(width: float, fine := false):
	var sim = fine_model.new() if fine else Model.new()
	sim.configure(parameters.duplicate(true))
	sim.p.post_peak_falloff = width
	sim.p.rear_lateral_falloff_scale = calibration.x
	sim.p.throttle_release_rate_s = calibration.y
	sim.direct_steering = true
	return sim

func _initialize() -> void:
	var config = Config.new()
	assert(config.load_directory("res://content/vehicles/open_wheel/physics"))
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/surfers_tyre_falloff.json"))
	var metadata := ConfigFile.new()
	assert(metadata.load(fixture.metadata) == OK)
	var replay_parameters: Dictionary = metadata.get_value("run","physics")
	var source := FileAccess.get_file_as_string("res://game/vehicle/bicycle_model.gd")
	fine_model = GDScript.new()
	fine_model.source_code = source.replace("MAX_INTEGRATION_STEP_S := .0005","MAX_INTEGRATION_STEP_S := .00025").replace(".8/clutch_rate",".4/clutch_rate")
	assert(fine_model.reload() == OK)
	var rows: Array = []
	var quick := "--quick" in OS.get_cmdline_user_args()
	recovery_steering_limit_deg = 16.0
	var variants := {"baseline":Vector2(1,3),"rear_lateral3":Vector2(1.5,3),"rear_lateral4":Vector2(2,3),"release20":Vector2(1,20),"accepted":Vector2(2,20)}
	for variant in variants:
		calibration = variants[variant]
		parameters = config.values.duplicate(true)
		for mode in ["power","brake","brake_reverse"]:
			if quick and mode != "power": continue
			for delay in [.1,.2,.3,.4,99.0]:
				var row := controlled(2.0,mode,delay,1.0)
				row["variant"] = variant
				rows.append(row)
				print("SLIDE %s %s delay=%.1f peak=%.3f recovery=%.3f speed=%.2f" % [variant,mode,delay,row.peak_beta,row.recovery_seconds,row.end_speed])
		parameters = replay_parameters.duplicate(true)
		for window in fixture.windows:
			if quick: continue
			var row := replay(window,fixture.columns,2.0,1)
			row["variant"] = variant
			rows.append(row)
			print("SLIDE REPLAY %s %s peak=%.3f" % [variant,window.name,row.peak_beta])
	DirAccess.make_dir_recursive_absolute("res://tmp")
	var file := FileAccess.open("res://tmp/slide_recovery_comparison.json",FileAccess.WRITE)
	if file == null:
		push_error("Cannot write slide comparison results")
		quit(1)
		return
	file.store_string(JSON.stringify(rows))
	for failure in failures: push_error(failure)
	# Diagnostics report failures; adoption requires a separate recovery contract.
	print("SLIDE COMPARISON: ",rows.size()," cases, ",failures.size()," early-recovery failures.")
	quit(0 if failures.is_empty() else 1)
