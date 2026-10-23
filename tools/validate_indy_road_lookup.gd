extends SceneTree
## Compare the table with the untouched physical road, then exercise live AI
## support, real road contacts, edges, airborne fallback and pit restoration.
const DT := 1.0/120.0
var failures: Array[String] = []
var main: Node
var lookup
var checks := 0
var maximum_height_error := 0.0
var maximum_normal_error := 0.0
var boundary_precision_samples := 0

func _initialize() -> void:
	Engine.physics_ticks_per_second = 120
	Engine.time_scale = 1
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/icr2_test/manifest.json","seed":123,"session_mode":"practice","incident_mode":"off","ai_telemetry":false})
	call_deferred("validate")

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok: failures.append(description)

func compare(at: Vector3) -> void:
	var value: Vector4 = lookup.sample_world(at)
	var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*2,at-Vector3.UP*2)
	ray.exclude = excluded
	var hit: Dictionary = main.player.get_world_3d().direct_space_state.intersect_ray(ray)
	var road_hit: bool = not hit.is_empty() and hit.collider == lookup.road
	# Jolt can miss an exact triangle edge at float precision. Require a road
	# hit within 1 mm before accepting that boundary disagreement.
	if is_finite(value.x) and not road_hit:
		for offset in [Vector3(.001,0,0),Vector3(-.001,0,0),Vector3(0,0,.001),Vector3(0,0,-.001)]:
			ray.from = at+offset+Vector3.UP*2
			ray.to = at+offset-Vector3.UP*2
			var near_hit: Dictionary = main.player.get_world_3d().direct_space_state.intersect_ray(ray)
			if not near_hit.is_empty() and near_hit.collider == lookup.road:
				boundary_precision_samples += 1
				road_hit = true
				hit = near_hit
				break
	check(is_finite(value.x) == road_hit,"Lookup coverage differs at "+str(at)+" table="+str(value)+" ray="+str(hit))
	if is_finite(value.x) and road_hit:
		var height_error: float = absf(value.x-hit.position.y)
		var normal_error: float = acos(clampf(Vector3(value.y,value.z,value.w).dot(hit.normal),-1,1))
		maximum_height_error = maxf(maximum_height_error,height_error)
		maximum_normal_error = maxf(maximum_normal_error,normal_error)
		check(height_error < .0005,"Road height differs by more than 0.5 mm at "+str(at))
		check(normal_error < deg_to_rad(.25),"Road normal differs by more than 0.25 degrees at "+str(at))

var excluded: Array[RID] = []

func place(car: Node3D, local: Vector3, yaw: float, velocity_value: Vector3) -> void:
	car.reset_dynamics()
	car.global_position = car.track.to_global(local)
	car.rotation = Vector3(0,yaw,0)
	car.set_meta("pit_ghost",false)
	car.player_state.set_in_pit_lane(false)
	car.player_state.pit_stall_state = car.player_state.StallState.NONE
	car._receive_contact_velocity(velocity_value)

func step(car: Node3D) -> void:
	car.reference_step(DT,car.speed_mps,0)

func validate() -> void:
	main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		if body is CharacterBody3D: excluded.append(body.get_rid())
	lookup = main.player.track.get_meta("ai_road_lookup",null)
	if lookup == null:
		push_error("Run with -- --indy-road-lookup")
		quit(1)
		return
	await physics_frame
	await physics_frame
	var car = main.ai_cars[0]
	var other = main.ai_cars[1]
	for vehicle in [car,other]:
		vehicle.set_physics_process(false)
		vehicle.get_node("Driver").set_physics_process(false)
		for rival in vehicle.get_collision_exceptions(): vehicle.remove_collision_exception_with(rival)
	# Every original triangle centroid, then road-edge and grid-boundary samples.
	for i in range(0,lookup.vertices.size(),3):
		compare(car.track.to_global((lookup.vertices[i]+lookup.vertices[i+1]+lookup.vertices[i+2])/3))
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for trial in range(6000):
		var index := rng.randi_range(0,lookup.vertices.size()/3-1)*3
		var point: Vector3 = lookup.vertices[index].lerp(lookup.vertices[index+1],rng.randf()).lerp(lookup.vertices[index+2],rng.randf())
		compare(car.track.to_global(point))
	print("LOOKUP COVERAGE checks=",checks," max_height_m=",maximum_height_error," max_normal_deg=",rad_to_deg(maximum_normal_error)," boundary_precision_samples=",boundary_precision_samples)
	# Real straight road: rear and side contacts must use the existing impulse.
	for side in [false,true]:
		place(car,Vector3(-200,.04,352.0 if side else 353.4),-PI/2,Vector3(70,0,2 if side else 0))
		place(other,Vector3(-200 if side else -195.4,.04,354.0 if side else 353.4),-PI/2,Vector3(70 if side else 65,0,0))
		var contacted := false
		for tick in range(120):
			await physics_frame
			step(car)
			step(other)
			contacted = contacted or car.car_contact_this_step or other.car_contact_this_step
			check(car.has_road_support() and other.has_road_support(),"Real-road contact lost support")
			check(car.speed_mps > 55 and other.speed_mps > 55,"Real-road contact lost racing momentum")
		check(contacted,"Real-road "+("side" if side else "rear")+" contact must occur")
	# Settle on the bank and verify rendered tyre support against native rays.
	var fast_before: int = car.road_lookup_fast_ticks
	place(car,Vector3(758.65,2,24.2),0,Vector3.ZERO)
	for tick in range(120):
		await physics_frame
		step(car)
	check(car.road_lookup_active and car.road_lookup_fast_ticks > fast_before,"Banked fixture must use lookup support")
	for contact: Vector3 in car.get_node("Visual").get_meta("tyre_contacts"):
		var bottom: Vector3 = car.get_node("Visual").to_global(contact)
		var tyre_ray := PhysicsRayQueryParameters3D.create(bottom+Vector3.UP,bottom-Vector3.UP*2)
		tyre_ray.exclude = excluded
		var tyre_hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(tyre_ray)
		check(not tyre_hit.is_empty() and tyre_hit.collider == lookup.road,"Banked tyre must sit over the physical road")
		if not tyre_hit.is_empty():
			check(absf(bottom.y-tyre_hit.position.y) < .035,"Banked lookup visual tyre gap must stay below 35 mm")
	# Body footprint straddling the asphalt boundary must keep real road collision.
	place(car,Vector3(0,.03,340.3),-PI/2,Vector3(50,0,0))
	await physics_frame
	step(car)
	check(not car.road_lookup_active,"Road edge must fall back to physical support")
	check(not lookup.road in car.get_collision_exceptions(),"Fallback must restore road collision")
	# A real Indy barrier must still collide while road sweeps are excluded.
	var wall_ray := PhysicsRayQueryParameters3D.create(car.track.to_global(Vector3(0,.4,353)),car.track.to_global(Vector3(0,.4,375)))
	wall_ray.exclude = excluded
	var wall_hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(wall_ray)
	check(not wall_hit.is_empty(),"Outer wall fixture must find a real barrier")
	if not wall_hit.is_empty():
		var wall_z: float = car.track.to_local(wall_hit.position).z
		place(car,Vector3(0,.03,wall_z-3),PI,Vector3(0,0,15))
		var wall_contact := false
		for tick in range(60):
			await physics_frame
			step(car)
			wall_contact = wall_contact or not car.wall_impact_this_step.is_empty()
		check(wall_contact,"Lookup-enabled AI must report a real wall impact")
		check(car.track.to_local(car.global_position).z < wall_z,"Lookup-enabled AI must not cross the wall")
	# A car above the road must fall and land rather than teleport to the table.
	place(car,Vector3(0,2,353.4),-PI/2,Vector3(10,0,0))
	await physics_frame
	step(car)
	check(not car.road_lookup_active and car.position.y > 1.5,"Airborne car must use gravity without snapping to road")
	for tick in range(180):
		await physics_frame
		step(car)
	check(car.has_road_support(),"Airborne car must regain support")
	# Restore normal road collision immediately when pit ghosting takes over.
	car.set_meta("pit_ghost",true)
	await physics_frame
	step(car)
	check(not car.road_lookup_active and not lookup.road in car.get_collision_exceptions(),"Pit ghost must restore road collision")
	main.free()
	for failure in failures.slice(0,20): push_error(failure)
	print("INDY ROAD LOOKUP ","PASSED" if failures.is_empty() else "FAILED", " checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
