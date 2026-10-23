extends RefCounted
## Optional track-authored high-groove cost. Geometry is cached once per driver.
var enabled := false
var weights := PackedFloat64Array()
var outside_delta_m := PackedFloat64Array()
var free_outward_m := 1.5
var full_outward_m := 7.0
var maximum_speed_loss := .08
var pass_preview_s := 6.0
var corners: Dictionary = {}

func configure(driver, directory: String, corner_data: Dictionary) -> void:
	enabled = false
	weights.clear()
	outside_delta_m.clear()
	corners.clear()
	var path := directory+"groove_speed.json"
	if not FileAccess.file_exists(path):
		return
	var config = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not config is Dictionary or config.get("schema_version") != 1 or not driver.racecraft.authored_corners:
		push_error("Groove speed profile requires valid config and authored corners: "+path)
		return
	for key in ["free_outward_m","full_outward_m","maximum_speed_loss","corner_padding_m","corner_fade_m","pass_preview_s"]:
		var value = config.get(key)
		if not (value is float or value is int) or not is_finite(value) or value < 0:
			push_error("Invalid groove speed setting: "+key)
			return
	if config.full_outward_m <= config.free_outward_m or config.maximum_speed_loss >= .25 or config.corner_fade_m <= 0 or config.pass_preview_s <= 0:
		push_error("Invalid groove speed ranges: "+path)
		return
	free_outward_m = config.free_outward_m
	full_outward_m = config.full_outward_m
	maximum_speed_loss = config.maximum_speed_loss
	pass_preview_s = config.pass_preview_s
	var count: int = driver.race.size()
	weights.resize(count)
	weights.fill(0.0)
	outside_delta_m.resize(count)
	for at in range(count):
		var across: Vector3 = driver.racecraft.outer[at]-driver.racecraft.inner[at]
		var outward := Vector2(across.x,across.z).normalized()
		var offset: Vector3 = driver.racecraft.outside[at]-driver.race[at]
		outside_delta_m[at] = Vector2(offset.x,offset.z).dot(outward)
	for region in corner_data.regions:
		var entry := int(region.entry_index)
		var exit_index := int(region.exit_index)
		var length := fposmod(driver.race_distances[exit_index]-driver.race_distances[entry],driver.race_length_m)
		var steps := posmod(exit_index-entry,count)
		var samples: Array[int] = []
		for step in range(steps):
			var at := (entry+step)%count
			var distance := fposmod(driver.race_distances[at]-driver.race_distances[entry],driver.race_length_m)
			weights[at] = smoothstep(config.corner_padding_m,config.corner_padding_m+config.corner_fade_m,distance)*smoothstep(config.corner_padding_m,config.corner_padding_m+config.corner_fade_m,length-distance)
			if step%12 == 0:
				samples.append(at)
		samples.append(exit_index)
		corners[entry] = {"length":length,"samples":samples}
	enabled = driver.native_speed_profile.configure_groove(weights,outside_delta_m,free_outward_m,full_outward_m,maximum_speed_loss)
	assert(enabled,"Native planner rejected groove speed geometry")

func speed_factor(at: int, choice: float) -> float:
	if not enabled:
		return 1.0
	return 1.0-maximum_speed_loss*weights[at]*smoothstep(free_outward_m,full_outward_m,maxf(0,choice)*outside_delta_m[at])

func effective_choice(driver) -> float:
	# Include the physical line: side-room steering can move a car high even
	# when its tactical target is RACE. An accepted outside move is previewed
	# before it completes, so the car can lift ahead of the corner.
	return maxf(0,maxf(driver.racecraft.current_lane_choice(driver),maxf(driver.racecraft.lane,driver.racecraft.target_lane)))

func limit(driver, fraction: float, choice: float) -> float:
	if not enabled or choice <= 0 or driver.mode != driver.Mode.RACING:
		return INF
	return driver.native_speed_profile.groove_speed_limit(driver.index,fraction,driver.pace_scale,driver.base_lap_target_s/maxf(.001,driver.target_lap_s()),choice,driver.car.speed_mps,driver.car.braking_limit,driver.braking_margin_m)

func corner_time(driver, samples: Array, choice: float, pace_fraction: float = 1.0) -> float:
	var seconds := 0.0
	for step in range(1,samples.size()):
		var before: int = samples[step-1]
		var at: int = samples[step]
		var midpoint: int = (before+posmod(at-before,driver.race.size())/2)%driver.race.size()
		var path: PackedVector3Array = driver.racecraft.outside if choice > 0 else driver.racecraft.inside
		var a: Vector3 = driver.race[before].lerp(path[before],absf(choice))
		var b: Vector3 = driver.race[at].lerp(path[at],absf(choice))
		var speed: float = driver._scaled_reference_speed(driver.reference_speeds[midpoint])*pace_fraction
		if driver.groove_speed.enabled:
			speed *= driver.groove_speed.speed_factor(midpoint,choice)
		seconds += a.distance_to(b)/maxf(8,speed)
	return seconds

func pass_viable(driver, candidate: float, leader: Node3D, gap: float) -> bool:
	if not enabled or candidate <= 0 or gap <= driver.racecraft.alongside_gap_m:
		return true
	var craft = driver.racecraft
	var entry: int = craft.next_corner_indices[driver.index]
	if not corners.has(entry):
		return true
	var distance := fposmod(driver.race_distances[entry]-craft.own.x,driver.race_length_m)
	var own_speed: float = maxf(8,maxf(driver.car.speed_mps,driver.desired_speed_kph/3.6))
	var approach_s := distance/own_speed
	if approach_s > pass_preview_s:
		return true
	var gain_before_corner: float = (own_speed-leader.speed_mps)*approach_s
	var clearance: float = gap+craft._body_end_extent(driver.car,true)+craft._body_end_extent(leader,false)+craft.rear_merge_bumper_margin_m
	if gain_before_corner > clearance:
		return true # Enough momentum to complete the pass on the straight.
	var rival = leader.get_node_or_null("Driver")
	if rival == null or not rival.has_method("_scaled_reference_speed"):
		return false # No reliable corner forecast; keep the current groove.
	var samples: Array = corners[entry].samples
	var own_time := corner_time(driver,samples,candidate)
	# Preserve an observed slow leader (including traffic), without treating
	# straight-line tow speed as a permanent corner-speed advantage.
	var rival_fraction := clampf(leader.speed_mps/maxf(8,rival._scaled_reference_speed(rival.reference_speeds[rival.index])),.2,1.0)
	var rival_choice: float = rival.groove_speed.effective_choice(rival) if rival.groove_speed.enabled else rival.racecraft.lane
	var rival_time := corner_time(rival,samples,rival_choice,rival_fraction)
	var gain_through_corner: float = corners[entry].length*(1.0-own_time/maxf(.01,rival_time))
	return gain_before_corner+gain_through_corner > clearance
