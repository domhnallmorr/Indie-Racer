extends RefCounted
## One horizontal wind vector per session. Stored bearings indicate where it blows.
const MPH_TO_MPS := 0.44704
const MAX_MPH := 30.0
const MODES := ["constant","random"]
const DIRECTIONS := ["N","NE","E","SE","S","SW","W","NW"]
const DEFAULT_PROFILE := {
	"north_heading_deg": 0.0,
	"direction_deg": null,
	"direction_variation_deg": 45.0,
	"speed_mph": 10.0,
	"speed_variation_mph": 5.0,
}

var world_mps := Vector3.ZERO
var speed_mph := 0.0
var direction_deg := 0.0

func configure(selection: Dictionary, profile: Dictionary, seed_value: int, track_id: String, session_mode: String, track_basis: Basis) -> void:
	direction_deg = clampi(int(selection.get("wind_direction",0)),0,DIRECTIONS.size()-1)*45.0
	speed_mph = clampf(float(selection.get("wind_speed_mph",0.0)),0.0,MAX_MPH)
	if selection.get("wind_mode","constant") == "random":
		# Keep the weather draw independent of driver, incident and tyre RNGs.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value,track_id,session_mode,"wind"])
		if profile.direction_deg == null:
			direction_deg = rng.randf_range(0.0,360.0)
			# Keep seeded speed on the same RNG draw as the two-draw profile.
			rng.randf()
		else:
			direction_deg = float(profile.direction_deg)+_variation(rng,float(profile.direction_variation_deg))
		speed_mph = clampf(float(profile.speed_mph)+_variation(rng,float(profile.speed_variation_mph)),0.0,MAX_MPH)
	direction_deg = fposmod(direction_deg,360.0)
	var heading := deg_to_rad(direction_deg+float(profile.north_heading_deg))
	var direction := track_basis*Vector3(sin(heading),0.0,-cos(heading))
	direction.y = 0.0
	world_mps = direction.normalized()*speed_mph*MPH_TO_MPS

func description() -> String:
	if is_zero_approx(speed_mph):
		return "Calm"
	var bearing := source_bearing_deg()
	var compass: String = DIRECTIONS[roundi(bearing/45.0)%DIRECTIONS.size()]
	return "%.1f mph from %s (%03d°)" % [speed_mph,compass,roundi(bearing)%360]

func source_bearing_deg() -> float:
	return fposmod(direction_deg+180.0,360.0)

static func _variation(rng: RandomNumberGenerator, spread: float) -> float:
	return rng.randf_range(0.0,spread)-rng.randf_range(0.0,spread)
