extends RefCounted

const Bank = preload("res://game/vehicle/engine_sound_bank.gd")
const EXT_COCKPIT = 4
const DEFAULT_COCKPIT_PERCENT = 15
var cockpit_share := DEFAULT_COCKPIT_PERCENT / 100.0
const OUT = "res://builds/sound_lab/"
const FAMILIES = [
	["ext_low", "ext_med", "ext_high", "ext_max"],
	["indy_low2", "indy_med2", "indy_high2", "indy_max2"],
]
const FLYBY = 13
const TESTS = ["Manual", "Idle", "Slow sweep", "Acceleration", "Hold 10,000", "Lift off", "Corner", "Upshifts", "Downshifts", "Oval lap", "220 mph flyby", "Five cars", "33 cars", "Directional EXT"]
const LENGTH = [0, 15, 20, 5, 30, 6, 8, 12, 9, 40, 6, 10, 10, 6]
const SPEED := 98.3488 # 220 mph
var offset_m := 15.0
var reverse := false
var rush := true
var directional := true
var pan := AudioEffectPanner.new()
var tone := AudioEffectEQ6.new()
var air := AudioStreamPlayer.new()
var pass_mix := 0.0
var position_m := 0.0
var distance_m := 0.0
var doppler := 1.0
var rows := {}
var streams := {}
var voices := {}
var parent: Node
var smoothed := Vector2(9500, 1)
var levels := {}
var matched := true

func _init(node: Node) -> void:
	parent = node
	for row in JSON.parse_string(FileAccess.get_file_as_string(OUT+"catalog.json")):
		rows[row.key] = row
	parent.add_child(air)

func setup_pass() -> void:
	# A separate bus keeps the filters off archive previews and all other tests.
	AudioServer.add_bus()
	var bus := AudioServer.bus_count-1
	AudioServer.set_bus_name(bus,"EXT Pass")
	AudioServer.set_bus_send(bus,"Lab")
	AudioServer.add_bus_effect(bus,tone)
	AudioServer.add_bus_effect(bus,pan)
	air.bus = "EXT Pass"
	air.stream = AudioStreamWAV.load_from_file("res://audio/engine/wind_ex.wav")
	air.volume_linear = 0

func update_pass(delta: float, t: float, playing: bool) -> float:
	# Solve arrival = emission + range / sound speed. The closest sound
	# arrives at 3 s. Use that same emission position for tone, pan and pitch.
	var arrival := t-3.0+offset_m/343.0
	var beta := SPEED/343.0
	var emission := (arrival-sqrt(pow(beta*arrival,2)+(1-beta*beta)*pow(offset_m/343.0,2)))/(1-beta*beta)
	position_m = SPEED*emission
	distance_m = sqrt(position_m*position_m+offset_m*offset_m)
	var radial := position_m/distance_m
	doppler = 1.0/(1.0+beta*radial)
	var target := 1.0 if directional else 0.0
	pass_mix = lerpf(pass_mix,target,1-exp(-delta/.025)) if playing else target
	pan.pan = radial*(-0.78 if reverse else 0.78)*pass_mix
	var front := maxf(-radial,0)*pass_mix
	var rear := maxf(radial,0)*pass_mix
	var gains := [-2*front+3*rear, -3*front+2*rear, -2*front-rear, 5*front-4*rear, 4*front-6*rear, -6*rear]
	for band in gains.size():
		tone.set_band_gain_db(band,gains[band])
	var fade := smoothstep(0,.15,t)*smoothstep(0,.15,6-t)
	# Panner sums the centred signal into the near ear. Compensate its
	# power increase so the directional version doesn't win on volume.
	var gain := fade*15.0/distance_m/sqrt(1.0+pan.pan*pan.pan)
	var side := 1.0-radial*radial
	var window := 1.0-smoothstep(.9,1.4,absf(t-3.0))
	var wind := gain*side*.155*pass_mix*window if playing and rush else 0.0
	air.volume_linear = lerpf(air.volume_linear,wind,1-exp(-delta/.016))
	if wind > .0005 and not air.playing:
		air.play()
	elif air.volume_linear < .0003 and wind < .0003:
		air.stop()
	return gain

static func profile(test: int, t: float, top: float, manual: Vector2) -> Vector2:
	var u := t/maxf(1, LENGTH[test])
	match test:
		1: return Vector2(2500, 0)
		2, 3: return Vector2(lerpf(2500, top, u), 1)
		4: return Vector2(10000, 1)
		5: return Vector2(top*(1-.45*maxf(0,(u-.33)/.67)), 1 if u < .33 else 0)
		6: return Vector2(top*(.95-.17*sin(PI*u)), .65-.46*sin(PI*u))
		7:
			var phase := fmod(t, 2)
			return Vector2(top*lerpf(.76, 1, phase/2), 0 if phase < .12 else 1)
		8:
			var phase := fmod(t, 3)
			return Vector2(top*(.98-.26*phase/3-.055*floor(t/3)), .85 if phase < .16 else 0)
		9:
			var corner := smoothstep(-.4,.7,sin(8*PI*u))
			return Vector2(top*(.994-.095*corner), 1-.64*corner)
		10,11,12,FLYBY: return Vector2(top*.97, 1)
	return manual

func weights(view: String, state: Vector2, choice: int, single: String, base: float) -> Dictionary:
	var mix := Bank.mix(view, state.x, state.y)
	if choice == 0:
		return mix
	if choice == 3:
		return {single: Vector2(1, state.x/base)}
	# Preserve the original coast mix and its power envelope.
	var power_sq := 0.0
	for layer in Bank.BANKS[view+"_power"]:
		var id: String = layer[0]
		if id == "indy_idle_ex" or not mix.has(id): continue
		power_sq += mix[id].x * mix[id].x
		mix.erase(id)
	var family: Array = FAMILIES[0 if choice == EXT_COCKPIT else choice-1]
	if choice == EXT_COCKPIT and power_sq > 0 and cockpit_share > 0:
		# Split only the power envelope. Use measured loop pitches so the
		# cockpit harmonics track EXT without changing the game's mappings.
		var cockpit := Bank.mix("inside",state.x,1.0)
		for key in cockpit:
			if cockpit[key].x > 0:
				mix[key] = Vector2(cockpit[key].x * sqrt(power_sq * cockpit_share), state.x/rows[key].order2_rpm)
		power_sq *= 1.0-cockpit_share
	for i in range(1, family.size()):
		var low: String = family[i-1]
		var high: String = family[i]
		var a := float(rows[low].order2_rpm)
		var b := float(rows[high].order2_rpm)
		var blend := smoothstep(a, b, state.x)*PI/2
		mix[low] = Vector2(sqrt(power_sq)*cos(blend), state.x/a)
		mix[high] = Vector2(sqrt(power_sq)*sin(blend), state.x/b)
		if state.x <= b: break
		mix.erase(low)
	return mix

func stream(key: String, game: bool) -> AudioStreamWAV:
	if game: return Bank.stream_for(key)
	if not streams.has(key):
		var wav := AudioStreamWAV.load_from_file(OUT+key+".wav")
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = wav.data.size()/2
		streams[key] = wav
	return streams[key]

func update(delta: float, target: Vector2, test: int, t: float, view: String, choice: int, single: String, base: float, playing: bool) -> void:
	var pass_gain := 1.0
	if test == FLYBY:
		if not air.stream: setup_pass()
		pass_gain = update_pass(delta,t,playing)
		choice = 1
		view = "outside"
	elif air.playing:
		air.stop()
		air.volume_linear = 0
	smoothed = smoothed.lerp(target, 1-exp(-delta/.025)) if playing else target
	var count := 33 if test == 12 else (5 if test == 11 else 1)
	var next := {}
	levels.clear()
	for i in range(count if playing else 0):
		var state := smoothed + Vector2(310*sin(i*7.31), 0)
		var mix := weights(view, state, choice, single, base)
		var volume := lerpf(.55, 1, state.y)*lerpf(.85, 1, clampf((state.x-2500)/11300,0,1))
		var motion := 1.0
		if test == FLYBY:
			motion = doppler
			volume *= pass_gain
		elif test == 10:
			var x := (t-3)*98.3488
			var distance := sqrt(x*x+225)
			motion = 343/(343+98.3488*x/distance)
			volume *= 15/distance
		var energy := 0.0
		for key in mix:
			var game: bool = choice != 3 and Bank.SAMPLES.has(key)
			var rms := float(rows[key].game_rms if game else rows[key].loop_rms)
			energy += pow(mix[key].x*rms, 2)
		if matched: volume *= .15/maxf(.01,sqrt(energy))
		for key in mix:
			var w: Vector2 = mix[key]
			if w.x < .0001: continue
			var game: bool = choice != 3 and Bank.SAMPLES.has(key)
			var id := str(i)+("/game/" if game else "/lab/")+str(key)
			if test == FLYBY: id = "pass/"+id
			if i == 0: levels[key] = Vector2(w.x*w.x, w.y*motion)
			if not voices.has(id):
				var player := AudioStreamPlayer.new()
				player.bus = "EXT Pass" if test == FLYBY else "Lab"
				player.stream = stream(key,game)
				parent.add_child(player)
				player.volume_linear = 0
				player.pitch_scale = w.y*motion
				player.play(fmod(i*.371+t, player.stream.get_length()))
				voices[id] = player
			voices[id].pitch_scale = w.y*motion
			next[id] = volume*w.x/sqrt(count)
	for id in voices.keys():
		var p: AudioStreamPlayer = voices[id]
		var gain := float(next.get(id,0))
		p.volume_linear = lerpf(p.volume_linear, gain, 1-exp(-delta/.012))
		if gain == 0 and p.volume_linear < .0002:
			p.stop()
			p.queue_free()
			voices.erase(id)
