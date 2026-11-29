extends SceneTree

const Player = preload("res://game/vehicle/player_bicycle.gd")
const Damage = Player.FrontWingDamage
const Dashboard = preload("res://game/ui/cockpit_dashboard.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	var car = preload("res://content/vehicles/open_wheel/scenes/player_vehicle.tscn").instantiate()
	root.add_child(car)
	var dashboard := Dashboard.new()
	dashboard.player = car
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6,2,.6)
	wall_shape.shape = box
	wall.add_child(wall_shape)
	wall.position = Vector3(10,.5,-2.75)
	root.add_child(wall)

	for hit in [[3.0,0.0,Damage.INTACT], [20.0,PI,Damage.INTACT],
			[5.0,0.0,Damage.LIGHT], [5.0,0.0,Damage.LIGHT], [10.0,0.0,Damage.SEVERE],
			[5.0,0.0,Damage.SEVERE], [18.0,0.0,Damage.LOST]]:
		car.global_transform = Transform3D(Basis(Vector3.UP,hit[1]),Vector3.RIGHT*10)
		car.reset_dynamics()
		await physics_frame
		var collision: KinematicCollision3D = car.move_and_collide(Vector3.FORWARD*.6)
		check(collision != null,"Wall contact exists for test case %s" % [hit])
		if collision != null:
			car._resolve_car_contacts(Vector3.FORWARD*hit[0],collision)
		check(car.front_wing_damage == hit[2],"Correct damage grade for %s" % [hit])
		check(dashboard.sample_readouts().front_wing_damage == hit[2],"LCD reads current wing damage")
		check_aero(car)
		check_wing_meshes(car,hit[2] != Damage.LOST)

	var state := preload("res://game/vehicle/player_state.gd").new()
	var session := preload("res://game/race/session.gd").new()
	session.start_practice()
	state.configure_stall(car,session,Transform3D.IDENTITY)
	check(car.front_wing_damage == Damage.INTACT,"Parking in practice replaces a lost wing")
	check_wing_meshes(car,true)
	check_aero(car)

	# The rival moves first. The player's receiver must still see the contact.
	car.global_transform = Transform3D.IDENTITY
	car.reset_dynamics()
	var rival = preload("res://content/vehicles/open_wheel/scenes/player_vehicle.tscn").instantiate()
	rival.human_controlled = false
	rival.transform = Transform3D(Basis(Vector3.UP,PI),Vector3.FORWARD*5)
	root.add_child(rival)
	await physics_frame
	var contact: KinematicCollision3D = rival.move_and_collide(Vector3.BACK)
	check(contact != null,"Rival reaches the player")
	if contact != null:
		rival._resolve_car_contacts(Vector3.BACK*10.0,contact)
	check(car.front_wing_damage == Damage.SEVERE,"A car hit grades the receiving player's wing")
	session.start_race()
	session.show_green()
	state.start_refuelling(11.5,state.fuel_gal,false)
	state._physics_process(state.service_duration_seconds*.5)
	check(car.front_wing_damage == Damage.SEVERE,"Race repair waits for service completion")
	state._physics_process(state.service_duration_seconds)
	check(car.front_wing_damage == Damage.INTACT,"Race service repairs the wing even without tyre service")

	state.free()
	session.free()
	dashboard.free()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("FRONT WING DAMAGE PASSED: wall grades, rival contact, aero, meshes, LCD, repair.")
	quit(0 if failures.is_empty() else 1)

func check_wing_meshes(car, expected_visible: bool) -> void:
	check(car.front_wing_meshes.size() == 3,"Wing and both endplates are present")
	for mesh in car.front_wing_meshes:
		check(mesh.visible == expected_visible,"Correct visibility for %s" % mesh.name)

func check_aero(car) -> void:
	var sim = car.sim
	sim.reset()
	sim.u = 70.0
	sim.advance(.0005,0,0,0)
	var p: Dictionary = sim.p
	var pressure: float = .5*p.air_density_kg_m3*sim.airspeed_mps**2
	var expected_retention: float = [1.0,.75,.35,0.0][car.front_wing_damage]
	var expected_front: float = pressure*(p.downforce_area_m2*p.front_downforce_fraction-p.front_wing_downforce_area_m2*(1.0-expected_retention))
	var expected_rear: float = pressure*p.downforce_area_m2*(1.0-p.front_downforce_fraction)
	var expected_drag: float = pressure*(p.drag_area_m2-p.front_wing_drag_area_m2*(1.0-expected_retention))
	check(is_equal_approx(sim.front_downforce_n,expected_front),"Front load tracks wing damage")
	check(is_equal_approx(sim.rear_downforce_n,expected_rear),"Rear load is preserved at matched airspeed")
	check(is_equal_approx(sim.drag_n,expected_drag),"Drag tracks the effective wing area")
