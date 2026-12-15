extends SceneTree
## Render the integrated track and inspect the seating from several sightlines.
var road: Array = []
var suffix := ""

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := "practice"
	if "--race-crowd" in args: mode = "race"
	elif "--qualifying" in args: mode = "qualifying"
	elif "--empty" in args: mode = "private_testing"
	suffix = "_"+mode if mode != "practice" else ""
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001_indy500/manifest.json",
		"session_mode":mode,"player_telemetry":false})
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	main.player_telemetry_enabled = false
	main.get_node("SpotterAudio").enabled = false
	root.add_child(main)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false):
		canvas.hide()
	var stands: Node3D = main.get_node("MileOval/Grandstands")
	assert(stands.get_child_count() == 17,"Missing Indianapolis stand sections")
	var spectators := 0
	for stand in stands.get_children():
		assert(not stand.has_node("Spectators"),"Legacy crowd mesh at "+str(stand.name))
		spectators += _check_crowd(stand,mode)
	assert(stands.get_node("SouthwestVista/Timber").get_aabb().has_volume())
	assert(stands.get_node("Paddock/SuiteGlass").get_aabb().has_volume())
	for name in ["SouthwestVista","SouthVista","SoutheastVista","NortheastVista","NorthVista","NorthwestVista"]:
		var stand := stands.get_node(name)
		assert(stand.get_node("Aluminum").get_aabb().has_volume())
		_check_flags(stand)
	var previous_end := -1.0
	var previous_roof := INF
	for name in ["Paddock","AStand","BStand","EStand"]:
		var stand := stands.get_node(name)
		assert(stand.get_meta("tiers") == 2)
		_check_flags(stand)
		var first: float = stand.get_meta("start_distance_m")
		var end: float = stand.get_meta("end_distance_m")
		assert(stand.get_meta("upper_rows") == {"Paddock":12,"AStand":12,"BStand":8,"EStand":5}[name])
		var roof := float(stand.get_meta("roof_height_m"))
		assert(stand.get_node("Girder").get_aabb().has_volume())
		assert(stand.get_node("Eaves").get_aabb().has_volume())
		assert(roof <= previous_roof if name == "AStand" else roof < previous_roof)
		previous_roof = roof
		var covered: float = stand.get_meta("upper_end_m")-first
		assert(is_equal_approx(covered/(end-first),.75 if name == "EStand" else 1.0))
		if previous_end > 0: assert(absf(first-previous_end) < .001,"Gap between covered stands")
		previous_end = end
	assert(absf(stands.get_node("Paddock").get_meta("start_distance_m")-3756.068591) < .001)
	assert(absf(previous_end-4522.974597) < .001)
	var c_stand := stands.get_node("CStand")
	for name in ["CStand","Paddock","AStand","BStand","EStand"]:
		var west := stands.get_node(name)
		assert(west.get_meta("lower_rows")+west.get_meta("upper_rows") == west.get_meta("rows"))
		assert(west.get_node("Gallery").get_aabb().has_volume())
		assert(west.get_node("Soffit").get_aabb().has_volume())
		if name != "EStand":
			assert(west.get_node("Foundation").get_aabb().has_volume())
			assert(west.get_node("Verge").get_aabb().size.z > 3.0)
			# One rectangular landing per flight, with two triangles on top.
			var vertices: PackedVector3Array = west.get_node("Foundation").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var pad_y: float = -.09-west.position.y
			var pad_triangles := 0
			for i in range(0,vertices.size(),3):
				if is_equal_approx(vertices[i].y,pad_y) and is_equal_approx(vertices[i+1].y,pad_y) and is_equal_approx(vertices[i+2].y,pad_y):
					pad_triangles += 1
			assert(pad_triangles == 2*{"CStand":9,"Paddock":18,"AStand":7,"BStand":7}[name])
	assert(c_stand.get_meta("upper_rows") == 10 and not c_stand.get_meta("seating_canopy"))
	assert(not c_stand.has_node("GrandstandFlags"))
	assert(c_stand.get_meta("tiers") == 2 and c_stand.get_meta("enclosed_upper_rear"))
	assert(absf(c_stand.get_meta("end_distance_m")-c_stand.get_meta("start_distance_m")-170) < .001)
	assert(absf(stands.get_node("Paddock").get_meta("start_distance_m")-c_stand.get_meta("end_distance_m")-10) < .001)
	var terrace := stands.get_node("TowerTerrace")
	assert(absf(terrace.get_meta("end_distance_m")-terrace.get_meta("start_distance_m")-380) < .001)
	assert(absf(4023.36-33.225-terrace.get_meta("end_distance_m")-20) < .001)
	var upper_count := 0
	var upper_end := 0.0
	for child in terrace.get_children():
		if not child.name.begins_with("UpperSection"): continue
		spectators += _check_crowd(child,mode)
		var first: float = child.get_meta("start_distance_m")
		if upper_count > 0: assert(absf(first-upper_end-7) < .001,"Upper terrace gap")
		upper_end = child.get_meta("end_distance_m")
		upper_count += 1
	print("IMS spectators in ",mode,": ",spectators)
	match mode:
		"race": assert(spectators > 160000)
		"qualifying": assert(spectators > 70000 and spectators < 115000)
		"practice": assert(spectators > 15000 and spectators < 45000)
		"private_testing": assert(spectators == 0)
	assert(upper_count == 6)
	assert(absf(upper_end-terrace.get_meta("end_distance_m")) < .001)
	print("TOWER TERRACE: 380 m, six upper sections, five 7 m gaps, 20 m to Pagoda roof edge")
	assert(stands.find_children("*","CollisionObject3D",true,false).is_empty(),"Scenery must not add track obstacles")
	var vertices := 0
	for instance in stands.find_children("*","MeshInstance3D",true,false):
		assert(instance.mesh != null)
		for surface in range(instance.mesh.get_surface_count()):
			vertices += instance.mesh.surface_get_array_len(surface)
	print("INDIANAPOLIS GRANDSTANDS: ",stands.get_child_count()," groups, ",vertices/3," triangles; no added collision bodies")
	if DisplayServer.get_name() == "headless":
		main.free()
		quit()
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in data.strips:
		if strip.name == "RacingSurface": road = strip.rows
	root.msaa_3d = Viewport.MSAA_4X
	if "--tower-terrace" in OS.get_cmdline_user_args():
		await _capture_tower_terrace(main,terrace)
		main.free()
		quit()
		return
	var camera: Camera3D = main.get_node("InspectionCamera")
	camera.set_process(false)
	camera.set_physics_process(false)
	camera.near = .5
	camera.far = 6000
	camera.make_current()
	for view in [["frontstretch",3890.0,55.0,16.0],
			["front_steps",3838.66,2.0,3.8],
			["c_stand",3661.068591,45.0,5.0],
			["c_stand_gap",3746.068591,65.0,17.0],
			["south_vista",780.0,130.0,42.0],
			["turn3",2535.0,85.0,18.0],
			["turn3_deck",2635.0,56.0,12.0],
			["north_vista",2810.0,160.0,48.0],
			["turn4",3120.0,85.0,18.0],
			["turn1",440.0,55.0,15.0],
			["trackside",110.0,30.0,2.5]]:
		var outer := sample(float(view[1]),0)
		var inner := sample(float(view[1]),-1)
		var inward := (inner-outer).normalized()
		inward.y = 0
		camera.position = outer+inward*float(view[2])+Vector3.UP*float(view[3])
		if view[0] == "front_steps":
			camera.look_at(outer-inward*6+Vector3.UP*1.65)
		else:
			camera.look_at(outer-inward*24+Vector3.UP*12)
		for frame in range(3): await process_frame
		await RenderingServer.frame_post_draw
		_save_capture(str(view[0]))
	var turn3_outer := sample(2535.0,0)
	var turn3_outward := (turn3_outer-sample(2535.0,-1)).slide(Vector3.UP).normalized()
	camera.position = turn3_outer+turn3_outward*105.0+Vector3.UP*18.0
	camera.look_at(turn3_outer+turn3_outward*28.0+Vector3.UP*8.0)
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	_save_capture("turn3_rear")
	for s in [2470.0,3055.0]:
		var outside := sample(s,0)
		var inside := sample(s,-1)
		camera.position = outside.lerp(inside,.26)+Vector3.UP*1.35
		camera.look_at(sample(s+58.0,0).lerp(sample(s+58.0,-1),.26)+Vector3.UP*2.7)
		for frame in range(3): await process_frame
		await RenderingServer.frame_post_draw
		_save_capture("turn3_driver" if s < 2500.0 else "turn4_driver")
	for view in [["tower_terrace",3780.135,8.0,5.0],
			["tower_terrace_overview",3780.135,-70.0,100.0],
			["tower_terrace_pagoda_gap",3980.135,0.0,40.0]]:
		var outer := sample(float(view[1]),0)
		var inner := sample(float(view[1]),-1)
		var inward := (inner-outer).normalized()
		inward.y = 0
		camera.position = outer+inward*float(view[2])+Vector3.UP*float(view[3])
		camera.look_at(inner+inward*47.525+Vector3.UP*11)
		for frame in range(3): await process_frame
		await RenderingServer.frame_post_draw
		_save_capture(str(view[0]))
	camera.position = Vector3(140,1400,900)
	camera.look_at(Vector3.ZERO)
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	_save_capture("overview")
	camera.fov = 34.0
	for view in [["north_flags",2810.0,27.0,18.0,36.0,14.5],
			["front_flags",4160.0,48.0,24.0,18.0,25.0]]:
		var outside := sample(view[1],0)
		var inward := (sample(view[1],-1)-outside).slide(Vector3.UP).normalized()
		camera.position = outside+inward*float(view[2])+Vector3.UP*float(view[3])
		camera.look_at(outside-inward*float(view[4])+Vector3.UP*float(view[5]))
		for frame in range(3): await process_frame
		await RenderingServer.frame_post_draw
		_save_capture(view[0])
		await create_timer(.23).timeout
		await RenderingServer.frame_post_draw
		_save_capture(view[0]+"_breeze")
	main.free()
	quit()

func _capture_tower_terrace(main: Node3D, terrace: Node3D) -> void:
	var track := main.get_node("MileOval") as Node3D
	var player: Node3D = main.get("player")
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.get_node("PitMonitor").hardware.hide()
	var middle := (float(terrace.get_meta("start_distance_m"))+float(terrace.get_meta("end_distance_m")))*.5
	var station := middle-67.0
	var car_pose := sample(station,-1).lerp(sample(station,0),.38)
	var next := sample(station+2.0,-1).lerp(sample(station+2.0,0),.38)
	player.global_transform = track.global_transform*Transform3D(Basis.looking_at(next-car_pose),car_pose+Vector3.UP*.025)
	player.reset_dynamics()
	player.get_node("Cockpit").dashboard.refresh()
	var cockpit: Camera3D = main.get("driver_eye")
	cockpit.rotation_degrees = Vector3(3,34,0)
	cockpit.make_current()
	for frame in range(6): await process_frame
	await RenderingServer.frame_post_draw
	_save_capture("tower_terrace_cockpit")

	var inner := sample(middle,-1)
	var inward := (inner-sample(middle,0)).slide(Vector3.UP).normalized()
	var target := inner+inward*(float(terrace.get_meta("front_offset_m"))+12.0)+Vector3.UP*10.0
	var overhead := Camera3D.new()
	overhead.fov = 60.0
	overhead.near = 1.0
	root.add_child(overhead)
	overhead.position = track.to_global(target-inward*162.0+Vector3.UP*115.0)
	overhead.look_at(track.to_global(target))
	overhead.make_current()
	for frame in range(6): await process_frame
	await RenderingServer.frame_post_draw
	_save_capture("tower_terrace_overhead")
	overhead.queue_free()

func _check_crowd(stand: Node3D, mode: String) -> int:
	var expected := mode != "private_testing"
	var count := 0
	var batches := stand.find_children("RaceCrowd*","MultiMeshInstance3D",false,false)
	assert(batches.is_empty() != expected,"Unexpected crowd state at "+str(stand.name))
	for batch in batches:
		count += batch.multimesh.instance_count
		if mode == "race":
			var distant := batch.get_node(batch.visibility_parent) as MeshInstance3D
			assert(distant != null and distant.visibility_range_begin > 0 and distant.mesh != null)
		else:
			assert(batch.visibility_parent.is_empty())
		var material: ShaderMaterial = batch.multimesh.mesh.material
		assert(batch.multimesh.instance_count > 0)
		assert(material.shader.resource_path == "res://content/tracks/phoenix/crowd_sprite.gdshader")
		assert(material.get_shader_parameter("shade_from_instance_alpha") == true)
	return count

func _check_flags(stand: Node3D) -> void:
	var flags: MultiMesh = stand.get_node("GrandstandFlags").multimesh
	assert(flags.instance_count > 0,"Missing IMS flags at "+str(stand.name))
	# The headless renderer does not expose per-instance custom data.
	if DisplayServer.get_name() == "headless":
		return
	var designs := {}
	for flag in range(flags.instance_count):
		designs[roundi(flags.get_instance_custom_data(flag).r*8.0)] = true
	assert(designs.size() == 7,"Missing IMS flag design at "+str(stand.name))
	print(stand.name," flags: ",flags.instance_count,", seven designs")

func _save_capture(name: String) -> void:
	var filename := "res://tmp/indianapolis_stands_"+name+suffix+".png"
	var error := root.get_texture().get_image().save_png(filename)
	assert(error == OK,"Could not save "+filename)

func sample(s: float, column: int) -> Vector3:
	var at := fposmod(s,4023.36)/4023.36*(road.size()-1)
	var i := int(at)
	var a: Array = road[i][column]
	var b: Array = road[i+1][column]
	return Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),at-i)
