extends Node3D
## Visuals only. Sample the service clock, including after camera cuts and time skips.
const Mechanic := preload("res://content/vehicles/open_wheel/pit_crew/mechanic.gd")
const STANDBY_MODEL := preload("res://content/vehicles/open_wheel/pit_crew/pit_standby.glb")
const GUIDE_MODEL := preload("res://content/vehicles/open_wheel/pit_crew/signalman.glb")
const CART_POSITION := Vector3(-3.59,0,.36)
const GUIDE_YAW := -2.74
const GUIDE_STEP := .54
const WAIT_ANGLES := [GUIDE_YAW,-1.72,-1.45,-1.66,-1.38,-1.6,-1.43]
static var standby_meshes: Dictionary[bool, ArrayMesh] = {}
const IMPACT := preload("res://content/vehicles/open_wheel/pit_crew/wheel_gun.wav")
const LIFT := .115
const STANDBY := [
	Vector3(-1.7,0,-3.7), Vector3(-2.95,0,-1.47), Vector3(-2.95,0,-2.62),
	Vector3(-2.95,0,1.53), Vector3(-2.95,0,2.52), Vector3(-2.95,0,.03), Vector3(-2.95,0,.8)
]
const JOBS := ["Guide","FrontLeft","FrontRight","RearLeft","RearRight","Fueler","AirJack"]
const TOOLS := ["","Gun","Gun","Gun","Gun","Probe","Lance"]

var car: Node3D
var compact: bool
var finish: Material
var crew: Array[Mechanic] = []
var wheels: Array[MeshInstance3D] = []
var hubs: Array[MeshInstance3D] = []
var spares: Array[MeshInstance3D] = []
var used: Array[MeshInstance3D] = []
var sounds: Array[AudioStreamPlayer3D] = []
var jacks: Array[MeshInstance3D] = []
var cart: MeshInstance3D
var hoses := ImmediateMesh.new()
var hose_finish := StandardMaterial3D.new()
var previous_t := -1.0
var servicing := false
var stall := Transform3D.IDENTITY

static func standby(i: int, tight: bool) -> Vector3:
	if tight and i == 0:
		return Vector3(-1.66,0,-3.02)
	return STANDBY[i]

## One unskinned surface per waiting team. Only the guide changes position
## between standard and compact stalls. The two meshes are shared across teams.
static func standby_mesh(tight: bool) -> ArrayMesh:
	if not standby_meshes.has(tight):
		var model := STANDBY_MODEL.instantiate()
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in JOBS.size():
			var part := model.get_node("Guide" if i == 0 else TOOLS[i]) as MeshInstance3D
			var foot := standby(i,tight)
			if i == 0:
				foot.x -= GUIDE_STEP
			var yaw: float = WAIT_ANGLES[i]
			batch.append_from(part.mesh,0,Transform3D(Basis(Vector3.UP,yaw),foot))
		batch.append_from(model.get_node("Cart").mesh,0,Transform3D(Basis.IDENTITY,CART_POSITION))
		standby_meshes[tight] = batch.commit()
		model.free()
	return standby_meshes[tight]

func setup(vehicle: Node3D, team_finish: Material, tight: bool) -> void:
	car = vehicle
	compact = tight
	finish = team_finish
	for i in JOBS.size():
		var person := Mechanic.new()
		person.name = JOBS[i]
		person.setup(finish,i*1.72,TOOLS[i],GUIDE_MODEL if i == 0 else Mechanic.MODEL)
		add_child(person)
		crew.append(person)
	cart = _equipment("Cart")
	cart.name = "ServiceCart"
	var lines := MeshInstance3D.new()
	lines.name = "ServiceLines"
	lines.mesh = hoses
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)
	hose_finish.albedo_color = Color("272933")
	hose_finish.roughness = .68
	hose_finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	var visuals := car.get_node_or_null("WheelVisuals")
	if visuals and visuals.wheels.size() == 4:
		for wheel in visuals.wheels:
			wheels.append(wheel.node)

func _equipment(item: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = Mechanic.equipment[item]
	part.material_override = finish
	add_child(part)
	return part

func _prepare_tyres(servicing_tyres: bool) -> void:
	# Idle changers carry a fresh wheel even in the middle distance. Leave
	# the jacks, loose wheels, hubs and impact sounds until a tyre stop.
	if spares.is_empty():
		for wheel in wheels:
			var spare := wheel.duplicate(0) as MeshInstance3D
			add_child(spare)
			spares.append(spare)
	if not servicing_tyres or not jacks.is_empty():
		return
	for p in [Vector3(0,0,-1.19), Vector3(-.44,0,1.16), Vector3(.44,0,1.16)]:
		var jack := _equipment("Jack")
		jack.position = p
		jacks.append(jack)
	for i in wheels.size():
		var hub := _equipment("Hub")
		hub.rotation.y = PI*.5 if i%2 == 0 else -PI*.5
		hubs.append(hub)
		# Share the actual rubber, handed rim and both sidewalls. Leave the live
		# wheel in its suspension/steering branch throughout the exchange.
		var copy := wheels[i].duplicate(0) as MeshInstance3D
		add_child(copy)
		used.append(copy)
		var sound := AudioStreamPlayer3D.new()
		sound.stream = IMPACT
		sound.max_distance = 36.0
		sound.unit_size = 3.0
		sound.volume_db = -9
		sound.pitch_scale = .94+.037*i
		crew[i+1].tool.add_child(sound)
		sounds.append(sound)

func _exit_tree() -> void:
	clear_service()

func clear_service() -> void:
	if not servicing:
		return
	servicing = false
	previous_t = -1
	if is_instance_valid(car) and car.is_inside_tree():
		car.set_pit_lift(0.0)
	for i in hubs.size():
		if is_instance_valid(wheels[i]):
			wheels[i].show()
		hubs[i].hide()
		spares[i].hide()
		used[i].hide()
		sounds[i].stop()
	for jack in jacks:
		jack.hide()
	hoses.clear_surfaces()
	transform = Transform3D.IDENTITY

static func tyre_time(state: Node, elapsed: float) -> float:
	var tyre_elapsed := elapsed
	if state.service_fault == state.PitFault.TYRES:
		# Hold the final fastening step during a fault, preserving running speed.
		tyre_elapsed -= clampf(elapsed - 4.05,0,state.service_fault_seconds)
	return tyre_elapsed * 6.0 / state.TYRE_SERVICE_SECONDS

func pose(state: Node, clock: float, active: bool, approach: float, wave: float, close: bool) -> void:
	var elapsed: float = state.service_duration_seconds - state.service_remaining if active else 0.0
	var tyres: bool = active and state.service_change_tyres and wheels.size() == 4
	var fuel: bool = active and state.service_target_fuel > state.service_initial_fuel
	var t := tyre_time(state,elapsed) if tyres else 0.0
	var lift := LIFT * _window(t,.86,1.13,4.52,4.85)
	if active:
		servicing = true
		car.set_pit_lift(lift)
		# Follow an imperfect stop (including yaw and road tilt).
		global_transform = car.get_node("Visual").global_transform
		global_position -= car.global_basis.y*lift
	else:
		clear_service()
	stall = transform.affine_inverse()
	cart.transform = stall * Transform3D(Basis.IDENTITY,CART_POSITION)
	for person in crew:
		person.suit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if close else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide(clock, approach, wave, elapsed, state.service_remaining, active)
	hoses.clear_surfaces()
	_lines(clock,state,elapsed,t,fuel,lift)
	if wheels.size() == 4:
		_prepare_tyres(tyres)
	for jack in jacks:
		jack.visible = lift > .001
		jack.scale.y = (.05+lift)/.39
	for i in 4:
		_changer(i,clock,t,tyres)
	previous_t = t if tyres else -1.0

func _guide(clock: float, approach: float, wave: float, elapsed: float, left: float, active: bool) -> void:
	var person := crew[0]
	var signal_amount := approach
	if active:
		signal_amount = 1.0 - _window(elapsed,.12,.75,elapsed+left-.87,elapsed+left-.17)
	var mark := standby(0,compact)
	if active and compact:
		mark.z -= .62 * _window(elapsed,0,.36,elapsed+left-.62,elapsed+left-.1)
	person.position = stall * (mark + Vector3.LEFT*GUIDE_STEP*(1-approach))
	person.rotation.y = stall.basis.get_euler().y + GUIDE_YAW
	person.signal_stop(clock,signal_amount,wave,4*approach*(1-approach))

static func _window(t: float, start: float, up: float, down: float, end: float) -> float:
	return smoothstep(start,up,t) * (1.0-smoothstep(down,end,t))

func _lines(clock: float, state: Node, elapsed: float, t: float, fuel: bool, lift: float) -> void:
	var end: float = state.service_duration_seconds
	if state.service_fault != state.PitFault.NONE:
		end = state.service_fuel_seconds
		if state.service_fault in [state.PitFault.FUEL_CONNECT,state.PitFault.FUEL_DISCONNECT]:
			end += state.service_fault_seconds
	var fuel_move := _window(elapsed,0,.66,end-.8,end-.13) if fuel else 0.0
	var connect := _window(elapsed,.43,.83,end-.92,end-.54) if fuel else 0.0
	if state.service_fault == state.PitFault.FUEL_CONNECT:
		connect *= .66+.34*smoothstep(state.service_fault_seconds-.15,state.service_fault_seconds+.25,elapsed)
	for i in [5,6]:
		var person := crew[i]
		var refuel: bool = i==5
		var amount := fuel_move if refuel else _window(t,0,.77,5.04,5.85)
		var reach := connect if refuel else _window(t,.52,.86,4.85,5.24)
		var start := stall*standby(i,compact)
		var goal := Vector3(-1.53,0,.17) if refuel else Vector3(-.74,0,2.73)
		var port := Vector3(-.76,.55+lift,.17) if refuel else Vector3(-.13,.37+lift,2.23)
		person.position = start.lerp(goal,amount)
		if not refuel:
			person.position.z = lerpf(start.z,goal.z,smoothstep(0,.52,amount))
			person.position.x = lerpf(start.x,goal.x,smoothstep(.35,1,amount))
		person.rotation.y = lerp_angle(WAIT_ANGLES[i],atan2(goal.x-port.x,goal.z-port.z),amount)
		person.handle_line(clock,amount*(6.5 if refuel else 13.0),4*amount*(1-amount),reach,
			person.transform.affine_inverse()*port,refuel)
		if amount > 0.0:
			var coupling := person.transform * (person.tool.position + Vector3.BACK*(.41 if refuel else .31))
			var anchor := cart.transform * (Vector3(.25,.97,0) if refuel else Vector3(.06,.91,.26))
			_hose(coupling,anchor,.051 if refuel else .018)

func _hose(a: Vector3, b: Vector3, radius: float) -> void:
	var along := (b-a).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var last := a
	var last_up := side.cross(along).normalized()
	hoses.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,hose_finish)
	for step in 15:
		var u := step/14.0
		var point := a.lerp(b,u) + side*sin(u*PI)*.18
		if radius < .03:
			# Route the air line behind the rear wheels.
			point.x = lerpf(a.x,b.x,smoothstep(0,.63,u))
			point.z = lerpf(a.z,b.z,smoothstep(.57,1,u))
		point.y = maxf(radius,point.y-.63*sin(u*PI))
		var tangent := along if step == 0 else (point-last).normalized()
		var up := side.cross(tangent).normalized()
		# Reuse the preceding ring to keep the tube closed on tight bends.
		if step > 0:
			for k in 9:
				var angle := TAU*k/8
				var normal := side*cos(angle)+up*sin(angle)
				var prior := side*cos(angle)+last_up*sin(angle)
				hoses.surface_set_normal(prior)
				hoses.surface_add_vertex(last+prior*radius)
				hoses.surface_set_normal(normal)
				hoses.surface_add_vertex(point+normal*radius)
		last = point
		last_up = up
	hoses.surface_end()

func _changer(i: int, clock: float, service_time: float, tyres: bool) -> void:
	var person := crew[i+1]
	var side := -1.0 if i%2 == 0 else 1.0
	var axle := -1.0 if i<2 else 1.0
	var start := stall*standby(i+1,compact)
	var home_yaw: float = WAIT_ANGLES[i+1]
	var carry_point := Vector3(0,.89,-.48)
	if not tyres or service_time >= 5.94:
		person.position = start
		person.rotation.y = home_yaw
		var holding := i < spares.size()
		person.change(clock,0,0,0,Vector3.ZERO,0,carry_point,1.0 if holding else 0.0,0,0)
		if i < hubs.size():
			if tyres:
				wheels[i].show()
			hubs[i].hide()
			used[i].hide()
		if holding:
			spares[i].show()
			spares[i].position = person.transform*carry_point
			spares[i].rotation = Vector3(0,home_yaw-side*PI*.5,0)
		return
	var t: float = service_time - [0.0,.09,.055,.13][i]
	var hub := to_local(wheels[i].global_position)
	var goal := Vector3(hub.x+side*.995,0,hub.z)
	var travel := _window(t,0,1.29,4.52,5.76)
	if side > 0:
		travel = clampf(minf(t/1.52,(5.78-t)/1.49),0,1)
	var path_length := start.distance_to(goal)
	var yaw := lerp_angle(home_yaw,side*PI*.5,smoothstep(0,.58,travel))
	if side > 0:
		# Lane-side runners go around the nose and rear wing.
		var edge := axle*(3.02 if compact else 3.28)
		var corner := Vector3(goal.x,0,edge)
		var across := minf(1,travel/.74)
		var inward := maxf(0,(travel-.68)/.32)
		person.position = start.lerp(corner,across).lerp(goal,inward)
		path_length = start.distance_to(corner)+corner.distance_to(goal)
		yaw = lerpf(home_yaw,-PI*.5+axle*PI,smoothstep(.58,1,travel))
	else:
		person.position = start.lerp(goal,travel)
	# Turn back towards the wall once clear of the car.
	if side > 0 and t > 4.29:
		yaw += axle*PI*_window(travel,0,.16,.68,.96)
	person.rotation.y = yaw
	var kneel := _window(t,1.27,1.77,4.13,4.62)
	var run := minf(1,travel*7)*minf(1,(1-travel)*7)
	var tip := person.transform.affine_inverse()*(hub+Vector3.RIGHT*side*.155)
	var gun := _window(t,1.46,1.78,2.14,2.38)+_window(t,3.54,3.83,4.21,4.48)
	var impact := _window(t,1.79,1.82,2.11,2.15)+_window(t,3.84,3.88,4.15,4.22)
	if previous_t >= 0 and service_time-previous_t < .25:
		var prev := t-(service_time-previous_t)
		if (prev < 1.79 and t >= 1.79) or (prev < 3.84 and t >= 3.84):
			sounds[i].play()
	var pull := smoothstep(2.34,2.67,t)
	var away := smoothstep(2.6,3.01,t)
	var fit := 1.0-smoothstep(3.35,3.64,t)
	var ready := 1.0-smoothstep(3.03,3.4,t)
	var carry_in := 1.0-smoothstep(1.27,1.84,t)
	var carry_out := smoothstep(4.19,4.58,t)
	var carried := person.transform*(carry_point-Vector3.UP*.32*kneel)
	var out := hub+Vector3(side*.48,-.115,axle*.73)
	var waiting := hub+Vector3(side*.48,-.115,-axle*.73)
	out.y = .327
	waiting.y = .327
	var old := hub.lerp(Vector3(out.x,out.y,hub.z),pull).lerp(out,away).lerp(carried,carry_out)
	var fresh := hub.lerp(Vector3(waiting.x,waiting.y,hub.z),fit).lerp(waiting,ready).lerp(carried,carry_in)
	var detached := t > 2.34 and t < 3.64
	wheels[i].visible = not detached
	hubs[i].visible = detached
	hubs[i].position = hub + Vector3.RIGHT*side*.135
	spares[i].visible = t < 3.64
	used[i].visible = t > 2.34
	spares[i].position = fresh
	used[i].position = old
	var turn_angle := angle_difference(side*PI*.5,yaw)
	spares[i].rotation = Vector3(-axle*ready*2.23,turn_angle*carry_in,0)
	used[i].rotation = Vector3(axle*away*2.23,turn_angle*carry_out,0)
	var grab_old := _window(t,2.18,2.39,2.85,3.02)
	var grab_new := _window(t,3.01,3.2,3.55,3.79)
	var hold := maxf(maxf(carry_in,carry_out),maxf(grab_old,grab_new))
	var tyre := person.transform.affine_inverse()*(old if grab_old+carry_out>0 else fresh)
	var turn := clampf(-tyre.x*1.4,-1,1)*hold
	var stride := (2.0-travel if side > 0 and t > 4.29 else travel)*path_length*PI/.88
	person.change(clock,stride,run,kneel,tip,gun,tyre,hold,turn,impact)
