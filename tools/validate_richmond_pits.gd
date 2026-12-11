extends SceneTree
## Real collision coverage, vehicle clearance and enforcement on NR2003 pits.
var failures: Array[String] = []
var excluded: Array[RID] = []
var space: PhysicsDirectSpaceState3D

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok and failures.size()<60: failures.append(message)

func vec(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func floor_at(p: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*4,p-Vector3.UP*4,1,excluded))

func paved(p: Vector3, label_: String) -> Dictionary:
	var hit := floor_at(p)
	check(not hit.is_empty(),label_+": missing floor")
	if not hit.is_empty():
		check(hit.collider.get_meta("drivable_surface",false),label_+": grass/wall underneath instead of road")
	return hit

func run() -> void:
	root.set_meta("roster_selection",{"track_id":"richmond","session_mode":"private_testing","player_telemetry":false,"ai_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	root.add_child(main)
	for i in range(4): await physics_frame
	for body in main.find_children("*","CollisionObject3D",true,false):
		body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	main.process_mode = Node.PROCESS_MODE_DISABLED
	excluded.append(main.player.get_rid())
	space=root.world_3d.direct_space_state
	var data=main.track_data
	check(data.pit_boxes.size()==21,"20 Richmond starters plus the player have stalls")
	var stations: Node3D = main.get_node("MileOval/PitStations")
	check(stations.get_child_count()==data.pit_boxes.size(),"One canopy per stall")
	for i in range(stations.get_child_count()):
		var station := stations.get_child(i) as Node3D
		var box: Dictionary = data.pit_boxes[i]
		check(station.get_meta("pit_box_id")==box.id,"Canopy matches stall "+str(i+1))
		if i > 0:
			var distance := vec(box.position).distance_to(vec(data.pit_boxes[i-1].position))
			check(distance>16.5 and distance<18.1,"Even stall spacing at "+str(i+1))
		for x in [-2.7,2.7]:
			for z in [-1.8,1.8]:
				var corner := station.transform*Vector3(x,0,z)
				check(not data.contains_pit_lane(corner),"Canopy clears pit lane at "+str(i+1))
	check(data.contains_speed_limit_zone(data.pit_box_transform().origin),"Player spawns inside limiter zone")
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/ai/reference_paths.json"))
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/richmond/geometry.json"))
	# Regress the uncapped inside-entry approach (source station ~1001, dlat 30),
	# which previously switched on near 1044, beyond the first encountered bay.
	check(data.contains_speed_limit_zone(Vector3(200.2,1.26,-10.9)),"Inside entry limited before first stall")
	for strip in geometry.strips:
		if strip.name not in ["PitSpeedStartLine","PitSpeedEndLine"]: continue
		var first: Array = strip.rows[0]
		var last: Array = strip.rows[-1]
		var a := (vec(first[0])+vec(last[0]))*.5
		var b := (vec(first[-1])+vec(last[-1]))*.5
		check(a.distance_to(b)>14,"Limiter paint covers the full paved width: "+str(strip.name))
		var across := b-a
		across.y=0
		var forward := across.cross(Vector3.UP).normalized()
		main.player.rotation.y=atan2(-forward.x,-forward.z)
		for fraction in [.1,.3,.5,.7,.9]:
			var on_line := a.lerp(b,fraction)
			paved(on_line,"Full-width limiter line "+str(strip.name))
			for offset in [-.05,.05]:
				var p: Vector3 = on_line+forward*offset
				main.player.global_position=main.player.track.to_global(p)
				main.player.update_zone_state()
				var limited: bool = offset>0 if strip.name=="PitSpeedStartLine" else offset<0
				check(main.player_state.is_in_pit_speed_zone==limited,"Player limiter changes at paint across full width: "+str(strip.name)+" fraction="+str(fraction)+" offset="+str(offset))
	main.player.global_transform=main.player.track.global_transform*data.pit_box_transform()
	var points: Array=paths.pit_path
	var source_distances: Array=paths.pit_source_distance_m
	var body_shape:=BoxShape3D.new()
	body_shape.size=Vector3(1.85,.35,4.35)
	var shape_query:=PhysicsShapeQueryParameters3D.new()
	shape_query.shape=body_shape
	shape_query.collision_mask=1
	shape_query.exclude=excluded
	var maximum_error:=0.0
	var maximum_step:=0.0
	var length:=0.0
	for i in range(points.size()):
		var p:=vec(points[i])
		var a:=vec(points[maxi(0,i-1)])
		var b:=vec(points[mini(points.size()-1,i+1)])
		var direction:=(b-a).normalized()
		var across:=Vector3(direction.z,0,-direction.x).normalized()
		var center:=paved(p,"Route "+str(i))
		if not center.is_empty():
			maximum_error=maxf(maximum_error,absf(center.position.y-p.y+.008))
			check(absf(center.position.y-p.y+.008)<.06,"Route height at "+str(i))
		for offset in [-.95,.95]:
			paved(p+across*offset,"Tyre footprint "+str(i))
		if i>0:
			length+=p.distance_to(vec(points[i-1]))
			maximum_step=maxf(maximum_step,absf(p.y-vec(points[i-1]).y))
		shape_query.transform=Transform3D(Basis(Vector3.UP,atan2(-direction.x,-direction.z)),p+Vector3.UP*.65)
		for contact in space.intersect_shape(shape_query,32):
			check(not contact.collider.get_meta("pit_wall",false),"Vehicle footprint hits pit barrier at route "+str(i))
		var s:float=source_distances[i]
		if s>1002 and s<1505:
			check(data.contains_speed_limit_zone(p),"Limiter covers pit route "+str(i))
	for box in data.pit_boxes:
		var p:=vec(box.position)
		var hit:=paved(p,"Stall "+str(box.id))
		check(data.contains_pit_lane(p) and data.contains_speed_limit_zone(p),"Stall inside pit and speed zones: "+str(box.id))
		if not hit.is_empty():check(absf(hit.position.y-p.y+.025)<.06,"Stall height: "+str(box.id))
		var basis:=Basis(Vector3.UP,deg_to_rad(box.heading_deg))
		for x in [-.95,.95]:
			for z in [-2.2,2.2]:
				var corner:=p+basis*Vector3(x,0,z)
				paved(corner,"Stall footprint "+str(box.id))
				check(data.contains_pit_lane(corner) and data.contains_speed_limit_zone(corner),"Stall footprint inside pit and speed zones: "+str(box.id))
		shape_query.transform=Transform3D(basis,p+Vector3.UP*.65)
		for contact in space.intersect_shape(shape_query,32):
			check(not contact.collider.get_meta("pit_wall",false),"Parked vehicle hits barrier: "+str(box.id))
	for point in paths.reference_path:
		check(not data.contains_pit_lane(vec(point)),"Racing reference incorrectly classified as pits")
	for i in range(points.size()):
		var s:float=source_distances[i]
		if absf(s-998)<1 or absf(s-1510)<1:
			check(not data.contains_speed_limit_zone(vec(points[i])),"Limiter ends at physical transverse lines")
	check(length>850,"Pit route includes full approach and exit")
	print("RICHMOND PITS: samples=",points.size()," stalls=",data.pit_boxes.size()," length_m=",length," max_height_error_m=",maximum_error," max_adjacent_height_change_m=",maximum_step)
	main.free()
	for failure in failures:push_error(failure)
	print("RICHMOND PITS VALIDATION: ","PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
