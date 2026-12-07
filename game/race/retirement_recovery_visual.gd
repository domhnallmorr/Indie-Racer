extends Node3D
var update_clock = preload("res://game/ai/update_clock.gd").new()
## Cosmetic recovery only: no bodies, timing entries, or race-control decisions.
const TRUCK = preload("res://content/vehicles/safety_crew/recovery_truck.gd")
const WORKER = preload("res://content/vehicles/safety_crew/recovery_worker.gd")
const PICKUP_LAP := 2
const FLATBED_LAP := 3
const LOAD_SECONDS := 10.0
enum Stage { WAITING, SAFETY, LOADING, TOWING, DONE }
var stage := Stage.WAITING
var car
var pit_box: Transform3D
var control
var pace
var original: Node3D
var stranded: Node3D
var pickup: Node3D
var flatbed: Node3D
var crew: Node3D
var incident_pose := Transform3D.IDENTITY
var caution_metres := 0.0
var last_pace_distance := 0.0
var caution_number := 0
var stage_seconds := 0.0
var tow_path := Curve3D.new()
var tow_progress := 0.0
var load_start := Transform3D.IDENTITY

func configure(incident_car, race_control, box: Transform3D) -> void:
	car = incident_car
	control = race_control
	pit_box = box
	pace = control.main.pace_car
	last_pace_distance = pace.caution_distance
	caution_number = control.caution_count
	car.get_parent().add_child(self)

func handoff() -> void:
	# Snapshot only the render tree before the simulation recovers the real car.
	original = car.get_node("Visual")
	incident_pose = car.global_transform
	# A nearly stationary pull-over can leave the car pointing sideways. Park
	# response vehicles along the circuit, not along that final lateral motion.
	var at: float = control.position_of(car)
	var point: Vector3 = control.circuit.sample_baked(at)
	var ahead: Vector3 = control.circuit.sample_baked(fposmod(at+2.0,control.length))
	var forward: Vector3 = car.track.global_basis*(ahead-point)
	forward.y = 0.0
	incident_pose.basis = Basis.looking_at(forward.normalized())
	stranded = original.duplicate(0) as Node3D
	if car == control.main.player:
		# The pit-box cockpit camera masks parts of the player's own exterior.
		for mesh in stranded.find_children("*", "GeometryInstance3D", true, false):
			mesh.layers = 1
	add_child(stranded)
	stranded.global_transform = original.global_transform
	original.hide()

func _physics_process(delta: float) -> void:
	delta = update_clock.advance(delta)
	if delta <= 0.0: return
	if stage == Stage.DONE:
		return
	if control.active() and control.caution_count == caution_number and pace.phase in [pace.Phase.DEPLOYING,pace.Phase.CAUTION]:
		# Restart cancellation can reset the pace-car distance; never rewind.
		caution_metres += maxf(0.0,pace.caution_distance-last_pace_distance)
		last_pace_distance = pace.caution_distance
	else:
		# Short cautions / the chequered flag must not strand the visual forever.
		caution_metres += car.track_data.pace_speed_kph/3.6*delta
	if stranded == null:
		return
	var lap := 1+int(caution_metres/maxf(control.length,1.0))
	if stage == Stage.WAITING and lap >= PICKUP_LAP:
		pickup = _truck(false,incident_pose*Vector3(-2.0,0,8.0))
		_add_crew()
		stage = Stage.SAFETY
		stage_seconds = 0.0
	elif stage == Stage.SAFETY and lap >= FLATBED_LAP and stage_seconds >= 8.0:
		flatbed = _truck(true,incident_pose*Vector3(-2.0,0,-7.0))
		load_start = stranded.global_transform
		crew.hide()
		stage = Stage.LOADING
		stage_seconds = 0.0
	elif stage == Stage.LOADING:
		var target := flatbed.global_transform*Transform3D(Basis.IDENTITY,Vector3(0,1.08,1.55))
		stranded.global_transform = load_start.interpolate_with(target,smoothstep(0.0,LOAD_SECONDS,stage_seconds))
		if stage_seconds >= LOAD_SECONDS:
			stranded.reparent(flatbed)
			pickup.hide()
			_build_tow_path()
			stage = Stage.TOWING
			stage_seconds = 0.0
	elif stage == Stage.TOWING:
		tow_progress = minf(tow_path.get_baked_length(),tow_progress+minf(12.0,stage_seconds*2.0)*delta)
		var point := tow_path.sample_baked(tow_progress)
		var ahead := tow_path.sample_baked(minf(tow_progress+1.0,tow_path.get_baked_length()))
		if ahead.distance_squared_to(point) > .00001:
			flatbed.global_basis = Basis.looking_at((ahead-point).normalized())
		flatbed.global_position = _ground(point)
		if tow_progress >= tow_path.get_baked_length():
			finish()
	stage_seconds += delta

func _truck(is_flatbed: bool, at: Vector3) -> Node3D:
	var truck := TRUCK.new()
	truck.flatbed = is_flatbed
	add_child(truck)
	truck.global_transform = Transform3D(incident_pose.basis,_ground(at))
	return truck

func _ground(point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point+Vector3.UP*6,point-Vector3.UP*12,1)
	var excluded: Array[RID] = [control.main.player.get_rid()]
	for rival in control.main.ai_cars:
		excluded.append(rival.get_rid())
	query.exclude = excluded
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		point.y = hit.position.y+.025
	return point

func _add_crew() -> void:
	crew = Node3D.new()
	add_child(crew)
	# Follow the stopped car's actual heading, even after a sideways pull-over.
	var car_pose := Transform3D(stranded.global_basis.orthonormalized(), stranded.global_position)
	_place_worker(WORKER.Pose.INSPECTOR, car_pose * Vector3(-1.4, 0, -.65), car_pose * Vector3(0, 0, -.65))
	_place_worker(WORKER.Pose.MECHANIC, car_pose * Vector3(-1.4, 0, .95), car_pose * Vector3(0, 0, .95))
	_place_worker(WORKER.Pose.EXTINGUISHER, car_pose * Vector3(.65, 0, 3.25), car_pose.origin)
	var truck_pose := pickup.global_transform
	_place_worker(WORKER.Pose.RADIO, truck_pose * Vector3(1.65, 0, -2.6), car_pose.origin)
	_place_worker(WORKER.Pose.EQUIPMENT, truck_pose * Vector3(1.40, 0, 1.6), truck_pose * Vector3(.45, 0, 1.6))

func _place_worker(role: WORKER.Pose, at: Vector3, target: Vector3) -> void:
	var person := WORKER.new()
	person.pose = role
	person.work_target = target
	crew.add_child(person)
	person.global_position = _ground(at)
	person.update_facing()

func _build_tow_path() -> void:
	var track: Node3D = car.track
	var pit: PackedVector3Array = car.track_data.pit_path
	var inside := PackedVector3Array()
	var join: int
	# The apron and pit approach are shared track geometry. Use the same
	# authored route for a player tow as for an AI tow.
	if not control.main.ai_cars.is_empty():
		var driver = control.main.ai_cars[0].get_node("Driver")
		for i in range(driver.race.size()):
			inside.append(driver._inside_return_point(i))
		join = driver.pit_approach_join_index
	else:
		var count := maxi(3, ceili(control.length / 10.0))
		var step: float = control.length / count
		for i in range(count):
			inside.append(control.incident_edge(i * step, false))
		join = floori(fposmod(control.circuit.get_closest_offset(pit[0]) - 70.0, control.length) / step)
	var start := track.to_local(flatbed.global_position)
	var nearest := 0
	for i in range(inside.size()):
		if start.distance_squared_to(inside[i]) < start.distance_squared_to(inside[nearest]):
			nearest = i
	tow_path.add_point(flatbed.global_position)
	# A wreck may be at the outside wall. Drive forward while moving onto
	# the apron instead of turning straight across the track at pickup.
	var offset := start - inside[nearest]
	var travelled := 0.0
	var cursor := nearest
	while cursor != join:
		var next := (cursor+1)%inside.size()
		travelled += inside[cursor].distance_to(inside[next])
		cursor = next
		var blend := smoothstep(0.0, maxf(1.0, offset.length()*3.0), travelled)
		tow_path.add_point(track.to_global(inside[cursor] + offset*(1.0-blend)))
	var a := tow_path.get_point_position(tow_path.point_count-1)
	var b := track.to_global(pit[0])
	var tangent: Vector3 = track.global_basis*(inside[(join+1)%inside.size()]-inside[join]).normalized()
	var end_tangent := track.global_basis*(pit[1]-pit[0]).normalized()
	var span := a.distance_to(b)
	for i in range(1,51):
		var t := i/50.0
		tow_path.add_point((2*t*t*t-3*t*t+1)*a+(t*t*t-2*t*t+t)*tangent*span+(-2*t*t*t+3*t*t)*b+(t*t*t-t*t)*end_tangent*span)
	var last: int = car.track_data.nearest_pit_index(track.to_local(pit_box.origin))
	for i in range(last+1):
		var point := pit[i]
		if track.to_global(point).distance_to(tow_path.get_point_position(tow_path.point_count-1)) > .1:
			tow_path.add_point(track.to_global(point))

func finish() -> void:
	stage = Stage.DONE
	if is_instance_valid(original):
		original.show()
	queue_free()

func _exit_tree() -> void:
	if is_instance_valid(original):
		original.show()
