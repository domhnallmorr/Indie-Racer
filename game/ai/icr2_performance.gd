extends RefCounted
## Fractional lap-time offsets: positive is slower. Independent random streams
## keep pace draws separate from tyres, strategy and failures.
const WEEKEND_RANGE := 0.0025
const APTITUDE_RANGE := 0.0015
const STINT_RANGE := 0.001
const STINT_TREND_RANGE := 0.0015
const STINT_BLEND_PER_SECOND := 0.000025
enum RaceShape { STEADY, FADE, IMPROVE, LATE_CHARGER, EARLY_PEAK, MID_RACE_PEAK }
const RACE_SHAPE_NAMES := ["steady", "fade", "improve", "late_charger", "early_peak", "mid_race_peak"]
# Percentage weights; steady is most common, late chargers are rare.
const RACE_SHAPE_WEIGHTS := [50,14,14,5,9,8]
const MAX_TOTAL_OFFSET := 0.01
var race_shape := RaceShape.STEADY
var trend_strength := 0.0
var trend_start := 0.0
var trend_peak := 0.5
var trend_end := 1.0
var enabled := true
var weekend := 0.0
var qualifying_aptitude := 0.0
var race_aptitude := 0.0
var track_offset := 0.0
var stint := 0.0
var stint_start := 0.0
var stint_trend := 0.0
var stint_laps := 0.0
var tyre_set := -1
var race_form := 0.0
var form_from := 0.0
var form_to := 0.0
var form_elapsed := 0.0
var form_duration := 1.0
var form_range := 0.0
var stint_rng := RandomNumberGenerator.new()
var race_rng := RandomNumberGenerator.new()
var tyre_curve_rng := RandomNumberGenerator.new()
var stint_trend_range := STINT_TREND_RANGE
var tyre_curve_range := 0.0
var tyre_curve_strength := 0.0
var tyre_curve_start := 0.1
var tyre_curve_end := 0.4
var tyre_curve_kind := "balanced"

func configure(seed_value: int, identity: String, consistency: float, settings: Dictionary = {}, track_id: String = "", qualifying_scale: float = 1.0) -> void:
	var weekend_rng := RandomNumberGenerator.new()
	weekend_rng.seed = seed_value ^ 0x574545
	var weekend_range := float(settings.get("weekend_range",WEEKEND_RANGE))
	weekend = weekend_rng.randf_range(-weekend_range,weekend_range)
	# Aptitude belongs to the driver; changing the weekend seed preserves it.
	var aptitude_rng := RandomNumberGenerator.new()
	aptitude_rng.seed = hash(identity+":icr2_aptitude")
	qualifying_aptitude = aptitude_rng.randf_range(-APTITUDE_RANGE,APTITUDE_RANGE)
	race_aptitude = -qualifying_aptitude
	# Researched rosters express qualifying relative to their race baseline.
	# They need no artificial, opposite race penalty for qualifying strength.
	if settings.has("qualifying_offset"):
		qualifying_aptitude = float(settings.qualifying_offset)*qualifying_scale
		race_aptitude = 0.0
	track_offset = float(settings.get("track_offsets",{}).get(track_id,0.0))
	stint_trend_range = float(settings.get("stint_trend_range",STINT_TREND_RANGE))
	tyre_curve_range = float(settings.get("tyre_curve_range",0.0))
	tyre_curve_rng.seed = seed_value ^ 0x7A5E7
	tyre_curve_strength = 0.0
	tyre_curve_kind = "balanced"
	stint_rng.seed = seed_value ^ 0x571A7
	race_rng.seed = seed_value ^ 0xF04D
	_configure_race_shape(seed_value)
	form_range = 0.001+0.002*(1.0-clampf(consistency/100.0,0.0,1.0))
	stint = 0.0
	stint_laps = 0.0
	tyre_set = -1
	race_form = 0.0
	form_from = 0.0
	_next_form()

func _configure_race_shape(seed_value: int) -> void:
	var trend_rng := RandomNumberGenerator.new()
	trend_rng.seed = seed_value ^ 0x7E4D
	var draw := trend_rng.randi_range(0,99)
	for shape in range(RACE_SHAPE_WEIGHTS.size()):
		if draw < RACE_SHAPE_WEIGHTS[shape]:
			race_shape = shape
			break
		draw -= RACE_SHAPE_WEIGHTS[shape]
	trend_strength = trend_rng.randf_range(0.001,0.0035)
	trend_start = trend_rng.randf_range(0.10,0.25)
	trend_peak = trend_rng.randf_range(0.45,0.60)
	trend_end = trend_rng.randf_range(0.80,0.95)
	if race_shape == RaceShape.LATE_CHARGER:
		trend_strength = trend_rng.randf_range(0.003,0.005)
		trend_start = trend_rng.randf_range(0.60,0.72)
		trend_end = trend_rng.randf_range(0.93,1.0)
	elif race_shape == RaceShape.EARLY_PEAK:
		trend_peak = trend_rng.randf_range(0.10,0.25)
		trend_end = trend_rng.randf_range(0.50,0.65)

func trend_offset(race_fraction: float) -> float:
	if not enabled or race_fraction < 0.0:
		return 0.0
	var progress := clampf(race_fraction,0.0,1.0)
	match race_shape:
		RaceShape.FADE:
			return trend_strength*smoothstep(0.0,1.0,progress)
		RaceShape.IMPROVE:
			return -trend_strength*smoothstep(0.0,1.0,progress)
		RaceShape.LATE_CHARGER:
			return -trend_strength*smoothstep(trend_start,trend_end,progress)
		RaceShape.EARLY_PEAK:
			return -trend_strength*(1.0-smoothstep(trend_peak,trend_end,progress))
		RaceShape.MID_RACE_PEAK:
			return -trend_strength*smoothstep(trend_start,trend_peak,progress)*(1.0-smoothstep(trend_peak,trend_end,progress))
	return 0.0

func _next_form() -> void:
	form_elapsed = 0.0
	form_duration = race_rng.randf_range(3.0,6.0)
	form_to = race_rng.randf_range(-form_range,form_range)

func advance(delta: float, set_id: int, reference_lap_s: float) -> void:
	if not enabled or delta <= 0.0:
		return
	if set_id != tyre_set:
		tyre_set = set_id
		stint_laps = 0.0
		stint_start = stint_rng.randf_range(-STINT_RANGE,STINT_RANGE)
		stint_trend = stint_rng.randf_range(-stint_trend_range,stint_trend_range)
		# Independent stream: existing weekend, form and strategy draws survive.
		# Most sets stay near the normal curve; occasional sets hold on or fade.
		var draw := tyre_curve_rng.randf()
		tyre_curve_kind = "hold" if draw < 0.2 else ("fade" if draw >= 0.8 else "balanced")
		var magnitude := tyre_curve_rng.randf_range(0.65,1.0) if tyre_curve_kind != "balanced" else tyre_curve_rng.randf_range(0.0,0.12)
		var direction := -1.0 if draw < 0.5 else 1.0
		tyre_curve_strength = direction*magnitude*tyre_curve_range
		tyre_curve_start = tyre_curve_rng.randf_range(0.05,0.20)
		tyre_curve_end = tyre_curve_start+0.30
	var laps := delta/maxf(reference_lap_s,1.0)
	stint_laps += laps
	var desired := stint_start+stint_trend*clampf(stint_laps/25.0,0.0,1.0)
	stint = move_toward(stint,desired,delta*STINT_BLEND_PER_SECOND)
	form_elapsed += laps
	while form_elapsed >= form_duration:
		var remainder := form_elapsed-form_duration
		form_from = form_to
		_next_form()
		form_elapsed = remainder
	race_form = lerpf(form_from,form_to,smoothstep(0.0,form_duration,form_elapsed))

func tyre_curve_offset(condition: float) -> float:
	if not enabled or tyre_curve_range <= 0.0:
		return 0.0
	var wear := 1.0-clampf(condition,0.0,1.0)
	# Smooth onset, bounded deviation, and the original fresh/fully-worn
	# endpoints. Signed, symmetric draws preserve the mean curve over seeds.
	return tyre_curve_strength*4.0*wear*(1.0-wear)*smoothstep(tyre_curve_start,tyre_curve_end,wear)

func offset(qualifying: bool, race_fraction: float = -1.0) -> float:
	if not enabled:
		return 0.0
	return clampf(track_offset+weekend+(qualifying_aptitude if qualifying else race_aptitude+stint+race_form+trend_offset(race_fraction)),-MAX_TOTAL_OFFSET,MAX_TOTAL_OFFSET)
