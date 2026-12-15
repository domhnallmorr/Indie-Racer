extends Node
## The same timing entries drive both scoreboards, the starter and track wear.
var session: Node
var timing: Node
var starter: Node3D
var road: ShaderMaterial
var wall: ShaderMaterial
var refresh_in := 0.0
var green_seconds := 0.0
var wear := 0.0

func configure(event: Node,clock: Node,surface: ShaderMaterial,concrete: ShaderMaterial) -> void:
	session = event
	timing = clock
	road = surface
	wall = concrete
	if session.session_type != session.SessionType.PRIVATE_TESTING:
		starter = preload("res://content/tracks/indianapolis/starter.gd").new()
		starter.name = "Officials"
		starter.position.y = $"../FlagStand".DECK_HEIGHT
		$"../FlagStand".add_child(starter)
	session.green_flag.connect(_green)
	session.checkered_flag.connect(refresh)
	session.finished.connect(refresh)
	# RaceControl is created just after the track's session hook.
	_bind_control.call_deferred()
	refresh()

func _bind_control() -> void:
	if not is_inside_tree() or session.race_control == null: return
	session.race_control.green_flag.connect(_green)
	session.race_control.yellow_out.connect(refresh)
	session.race_control.yellow_out_debris.connect(refresh)
	refresh()

func _green() -> void:
	green_seconds = 6.0
	refresh()

func _process(delta: float) -> void:
	green_seconds = maxf(0,green_seconds-delta)
	refresh_in -= delta
	if refresh_in <= 0.0: refresh()

func refresh() -> void:
	refresh_in = .33
	var race: bool = session.session_type == session.SessionType.RACE
	var qualifying: bool = session.session_type == session.SessionType.QUALIFYING
	var grid: bool = session.status in [session.Status.NOT_STARTED,session.Status.FORMATION]
	var over: bool = session.status in [session.Status.COOLDOWN,session.Status.FINISHED]
	var caution: bool = not over and (session.status == session.Status.FORMATION or (session.race_control != null and session.race_control.active()))
	var entries: Array = timing.standings()
	if grid: entries.sort_custom(func(a,b): return a.order < b.order)
	var numbers := PackedStringArray()
	var completed := 0
	var laps := 0
	for entry in entries:
		completed = maxi(completed,entry.laps)
		laps += entry.laps
		if not race and float(entry.get("qualifying_total" if qualifying else "best",0)) <= 0: continue
		var driver: Dictionary = entry.car.get_meta("roster_entry",{})
		numbers.append(str(driver.get("number","P" if entry.car.human_controlled else "--")))
	var caption := "QUAL" if qualifying else "PRAC"
	if race:
		caption = "GRID" if grid else "LAP %03d"%mini(completed+1,session.race_laps)
	$"../ScoringPylon".show_order(caption,numbers)
	$"../ScoringPylon".caution(caution)
	var header := $"../Pagoda/RunningOrder" as Label3D
	header.text = "   ".join(numbers.slice(0,8)) if not numbers.is_empty() else caption
	var flag := ""
	if over: flag = "checkered"
	elif caution: flag = "yellow"
	elif green_seconds > 0: flag = "green"
	elif race and not grid and completed == session.race_laps-1: flag = "white"
	if starter and starter.flag != flag: starter.set_flag(flag)
	# Visual deposits follow actual traffic, with a shorter scale for sprint races.
	var target := maxf(1,entries.size()*session.race_laps) if race else 320.0
	wear = maxf(wear,clampf(laps/target,0,1))
	road.set_shader_parameter("session_wear",wear)
	wall.set_shader_parameter("contact_strength",.58+.42*wear)
