extends RefCounted
## One field-wide collision filter. Normal driving reads each ghost flag once
## per physics tick; transitions update both directions of each affected pair.
var cars: Array[Node3D] = []
var ghosts: Dictionary = {}
var refreshed_tick := -1

func configure(field: Array) -> void:
	cars.assign(field)
	for car in cars:
		ghosts[car] = bool(car.get_meta("pit_ghost",false))
		car.set_meta("car_contact_filter",self)
	for i in range(cars.size()):
		for j in range(i+1,cars.size()):
			_set_pair(cars[i],cars[j],ghosts[cars[i]] or ghosts[cars[j]])

func refresh() -> void:
	var tick := Engine.get_physics_frames()
	if refreshed_tick == tick:
		return
	refreshed_tick = tick
	for car in cars:
		update_car(car)

func update_car(car: Node3D) -> void:
	var ghost: bool = car.get_meta("pit_ghost",false)
	if not ghosts.has(car) or ghosts[car] == ghost:
		return
	ghosts[car] = ghost
	for other in cars:
		# The OR is unchanged if the other car is already ghosted.
		if other != car and not ghosts[other]:
			_set_pair(car,other,ghost)

func _set_pair(a, b, excluded: bool) -> void:
	if excluded:
		if not b in a.get_collision_exceptions(): a.add_collision_exception_with(b)
		if not a in b.get_collision_exceptions(): b.add_collision_exception_with(a)
	else:
		# Jolt permits duplicate exceptions; remove any pre-existing duplicates.
		while b in a.get_collision_exceptions(): a.remove_collision_exception_with(b)
		while a in b.get_collision_exceptions(): b.remove_collision_exception_with(a)

static func notify(car: Node3D) -> void:
	# Retirement/recovery can change a flag between two drivers' updates.
	if car.has_meta("car_contact_filter"):
		car.get_meta("car_contact_filter").update_car(car)
