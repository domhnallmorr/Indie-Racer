extends SceneTree
const Filter = preload("res://game/ai/car_contact_filter.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("validate")

func check_pairs(field) -> void:
	for a in field.cars:
		for b in field.cars:
			if a == b: continue
			var excluded: bool = a.get_meta("pit_ghost",false) or b.get_meta("pit_ghost",false)
			checks += 1
			if a.get_collision_exceptions().count(b) != int(excluded):
				failures.append("Pair must have exactly one exception iff either car is ghosted")

func validate() -> void:
	var cars: Array[Node3D] = []
	for i in range(3):
		var body := CharacterBody3D.new()
		root.add_child(body)
		cars.append(body)
	var field := Filter.new()
	field.configure(cars)
	field.refresh()
	check_pairs(field)
	# All transitions occur in the same tick: notifications cannot wait for
	# the next shared scan. Include a player body without a Driver node.
	for order in [[0,1,2],[2,1,0]]:
		for bits in [1,3,7,6,4,0,0]:
			for i in order:
				cars[i].set_meta("pit_ghost",bool(bits & (1 << i)))
				Filter.notify(cars[i])
				check_pairs(field)
	# Direct metadata edits are also discovered by the next field scan.
	cars[1].set_meta("pit_ghost",true)
	await physics_frame
	field.refresh()
	check_pairs(field)
	for car in cars: car.free()
	for failure in failures: push_error(failure)
	print("CAR CONTACT FILTER ","PASSED" if failures.is_empty() else "FAILED"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
