extends SceneTree
## Render the integrated track and inspect the seating from several sightlines.
var road: Array = []

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.set_meta("roster_selection",{"track_id":"indianapolis","file":"res://content/rosters/irl_2001/manifest.json"})
	var main = load("res://game/main/main.tscn").instantiate()
	main.ai_enabled = false
	root.add_child(main)
	main.get_node("HUD").hide()
	for canvas in main.player.find_children("*","CanvasLayer",true,false):
		canvas.hide()
	var stands: Node3D = main.get_node("MileOval/Grandstands")
	assert(stands.get_child_count() == 16,"Missing Indianapolis stand sections")
	var previous_end := -1.0
	for name in ["Paddock","AStand","BStand","EStand"]:
		var stand := stands.get_node(name)
		assert(stand.get_meta("tiers") == 2)
		var first: float = stand.get_meta("start_distance_m")
		var end: float = stand.get_meta("end_distance_m")
		if previous_end > 0: assert(absf(first-previous_end) < .001,"Gap between covered stands")
		previous_end = end
	assert(absf(stands.get_node("Paddock").get_meta("start_distance_m")-3756.068591) < .001)
	assert(absf(previous_end-4522.974597) < .001)
	var c_stand := stands.get_node("CStand")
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
		var first: float = child.get_meta("start_distance_m")
		if upper_count > 0: assert(absf(first-upper_end-7) < .001,"Upper terrace gap")
		upper_end = child.get_meta("end_distance_m")
		upper_count += 1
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
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in data.strips:
		if strip.name == "RacingSurface": road = strip.rows
	var camera: Camera3D = main.get_node("InspectionCamera")
	camera.set_process(false)
	camera.set_physics_process(false)
	camera.near = .5
	camera.far = 6000
	camera.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for view in [["frontstretch",3890.0,55.0,16.0],
			["c_stand",3661.068591,45.0,5.0],
			["c_stand_gap",3746.068591,65.0,17.0],
			["south_vista",780.0,130.0,42.0],
			["north_vista",2810.0,160.0,48.0],
			["turn1",440.0,55.0,15.0],
			["trackside",110.0,30.0,2.5]]:
		var outer := sample(float(view[1]),0)
		var inner := sample(float(view[1]),-1)
		var inward := (inner-outer).normalized()
		inward.y = 0
		camera.position = outer+inward*float(view[2])+Vector3.UP*float(view[3])
		camera.look_at(outer-inward*24+Vector3.UP*12)
		for frame in range(3): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_stands_"+str(view[0])+".png")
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
		root.get_texture().get_image().save_png("res://tmp/indianapolis_stands_"+str(view[0])+".png")
	camera.position = Vector3(140,1400,900)
	camera.look_at(Vector3.ZERO)
	for frame in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/indianapolis_stands_overview.png")
	main.free()
	quit()

func sample(s: float, column: int) -> Vector3:
	var at := fposmod(s,4023.36)/4023.36*(road.size()-1)
	var i := int(at)
	var a: Array = road[i][column]
	var b: Array = road[i+1][column]
	return Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),at-i)
