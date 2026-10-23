extends SceneTree
## Exercise real access-lane geometry across repeated race pit cycles.
var failures: Array[String] = []
var surfaces: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func cross(timing, entry: Dictionary, index: int, at: float, surface: String = "", blend: float = 0.5) -> void:
	var gate: Dictionary = timing.gates[index]
	var center := Vector3(gate.point[0],gate.point[1],gate.point[2])
	var normal := Vector3(gate.normal[0],gate.normal[1],gate.normal[2])
	if not surface.is_empty():
		var rows: Array = surfaces[surface]
		var found := false
		for i in range(1,rows.size()):
			var a := point(rows[i-1][0]).lerp(point(rows[i-1][-1]),blend)
			var b := point(rows[i][0]).lerp(point(rows[i][-1]),blend)
			var before := (a-center).dot(normal)
			var after := (b-center).dot(normal)
			if before < 0 and after >= 0:
				center = a.lerp(b,before/(before-after))+Vector3.UP*.1
				found = true
				break
		check(found,"Surface crosses gate: "+surface+" "+gate.name)
	entry.previous = center-normal
	timing.sample(entry,center+normal,at-.1,at+.1)

func point(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func run() -> void:
	var geometry = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in geometry.strips:
		if strip.name in ["PitRoad","NorthSlowLane"]:
			surfaces[strip.name] = strip.rows
	root.set_meta("roster_selection",{"session_mode":"race","track_id":"indianapolis","race_laps":200,"seed":42,"ai_telemetry":false,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var timing = main.lap_timing
	var entry: Dictionary = timing.entries[0]
	# Reproduce the old miss on the inside of the actual pit-out pavement.
	var saved_gates: Array = timing.gates.duplicate(true)
	for gate in timing.gates: gate.erase("race_inner_half_width_m")
	cross(timing,entry,0,.5)
	cross(timing,entry,1,10,"PitRoad",.95)
	check(entry.expected == 1,"Original gate misses inside pit-out lane")
	timing.gates = saved_gates
	# Cover the centre and both edges of the authored lanes, including two stops.
	for blend in [.05,.5,.95]:
		timing.reset_for_race()
		cross(timing,entry,0,0.5)
		for lap in range(75):
			for gate in range(1,timing.gates.size()):
				var surface := ""
				if lap in [29,59] and gate in [4,5]: surface = "NorthSlowLane"
				if lap in [30,60] and gate in [1,2]: surface = "PitRoad"
				cross(timing,entry,gate,lap*60.0+gate*5.0+1.0,surface,blend)
			cross(timing,entry,0,(lap+1)*60.0+.5,"PitRoad" if lap in [29,59] else "",blend)
			check(entry.laps == lap+1,"Every lap scored across stops: lap %d lane %.2f" % [lap+1,blend])
		check(entry.laps == 75,"75 laps retained after two pit cycles")
	# The opposite straight still cannot trip a corner checkpoint.
	timing.reset_for_race()
	cross(timing,entry,0,1.0)
	var gate: Dictionary = timing.gates[1]
	var normal := point(gate.normal)
	var outside := point(gate.point)-normal.cross(Vector3.UP)*100.0
	entry.previous = outside-normal
	timing.sample(entry,outside+normal,2,3)
	check(entry.expected == 1,"Distant crossing rejected")
	cross(timing,entry,0,60)
	check(entry.laps == 0,"Missed checkpoints still reject shortcuts")
	main.free()
	print("INDY RACE SCORING: 75 laps, two stops, three lane positions; failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
