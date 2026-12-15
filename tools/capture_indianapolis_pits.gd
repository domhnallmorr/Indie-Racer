extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	root.add_child(sun)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("9babbb")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = .65
	root.add_child(environment)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.near = .5
	camera.far = 5000
	var pylon: Node3D = track.get_node("ScoringPylon")
	var forward := -pylon.basis.z
	var inside := pylon.basis.x
	for view in [["overview",-150.0,-38.0,36.0],["driver",-100.0,10.0,1.4]]:
		camera.position = pylon.position+forward*float(view[1])+inside*float(view[2])+Vector3.UP*float(view[3])
		camera.look_at(pylon.position+Vector3.UP*(9 if view[0] == "overview" else 10))
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_pits_"+str(view[0])+".png")
	var pagoda: Node3D = track.get_node("Pagoda")
	for view in [["pagoda",Vector3(65,22,12),Vector3(0,23,0)],
		["bricks",Vector3(65,7,6),Vector3(43,0,0)]]:
		camera.position = pagoda.to_global(view[1])
		camera.look_at(pagoda.to_global(view[2]))
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_"+str(view[0])+".png")
	var suites: Node3D = track.get_node("Turn2Suites")
	assert(suites.find_children("*","CollisionObject3D",true,false).is_empty())
	assert(suites.find_children("*","MeshInstance3D",true,false).size() == 9)
	for view in [["suites",Vector3(-110,15,0),Vector3(0,8,0)],
		["suites_trackside",Vector3(-27,2,105),Vector3(-5,8,0)]]:
		camera.fov = 42 if view[0] == "suites" else 75
		camera.position = suites.to_global(view[1])
		if view[0] == "suites_trackside":
			var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/reference_paths.json"))
			var p: Array = paths.reference_path[int(1220.0/4023.36*(paths.reference_path.size()-1))]
			camera.position = Vector3(p[0],p[1]+1.5,p[2])
		camera.look_at(suites.to_global(view[2]))
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_"+str(view[0])+".png")
	print("INDIANAPOLIS SUITES: 9 material batches, no collision bodies; exterior/trackside captured")
	var trees = track.get_node("BackstretchTrees")
	var tree_count := 0
	for batch in trees.get_children():
		tree_count += batch.multimesh.instance_count
	assert(tree_count == 88 and tree_count == trees.placements.size() and trees.get_child_count() == 10)
	# Check the backstretch extension of Northeast Vista against the trees and poles.
	var road: Array
	for strip in JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json")).strips:
		if strip.name == "RacingSurface": road = strip.rows
	var stands := track.get_node("Grandstands") as Node3D
	var layout: Array = stands.VISTAS["Northeast Vista"]
	var rear: float = layout[0]+stands.get_node("NortheastVista").get_meta("rows")*stands.VISTA_TREAD+10.2
	var sites: Array = track.get_node("BackstraightPowerLine").pole_positions.duplicate()
	for tree in trees.placements: sites.append(tree.origin)
	for site: Vector3 in sites:
		for i in range(ceili(stands.NE_START/4023.36*(road.size()-1)),ceili(2525.0/4023.36*(road.size()-1))):
			var outer: Array = road[i][0]
			var inner: Array = road[i][-1]
			var edge := Vector2(outer[0],outer[2])
			var outward := (edge-Vector2(inner[0],inner[2])).normalized()
			var offset := Vector2(site.x,site.z)-edge
			assert(absf(outward.cross(offset)) > 2.0 or offset.dot(outward) > rear,"Northeast Vista obstruction at "+str(site))
	assert(trees.find_children("*","CollisionObject3D",true,false).is_empty())
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/reference_paths.json"))
	var origin: Array = paths.reference_path[int(1550.0/4023.36*(paths.reference_path.size()-1))]
	var target: Array = paths.reference_path[int(1800.0/4023.36*(paths.reference_path.size()-1))]
	camera.fov = 65
	camera.position = Vector3(origin[0],origin[1]+4,origin[2])
	camera.look_at(Vector3(target[0],target[1]+7,target[2]))
	for frame in range(4): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tmp/indianapolis_backstretch_trees.png")
	print("INDIANAPOLIS TREES: ",tree_count," trees, 10 shared mesh batches, no collision bodies")
	var paddock: Node3D = track.get_node("GasolineAlley")
	assert(paddock.find_children("*","CollisionObject3D",true,false).is_empty())
	var terrace: Node3D = track.get_node("Grandstands/PitRoadTerrace")
	for mesh: MeshInstance3D in terrace.find_children("*","MeshInstance3D",false,false):
		var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			var station := paddock.to_local(mesh.to_global(vertex)).z
			assert(absf(station-paddock.ENTRANCE_STATION) > paddock.ENTRANCE_WIDTH*.5-.07,
				"Pit Road Terrace geometry crosses the Gasoline Alley opening")
	var bay_numbers := {}
	for label: Label3D in paddock.find_children("*","Label3D",false,false):
		if label.text.length() == 4 and label.text[1] == "-":
			bay_numbers[label.text] = true
	assert(bay_numbers.size() == 96,"Missing or duplicate Indianapolis garage bays")
	assert(paddock.get_node("PaddockTransporters/TeamTransporters").multimesh.instance_count == 24)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 480
	for view in [
		["paddock_overview",Vector3(-137,218,58),Vector3(85,0,158),54.0],
		["gasoline_alley",Vector3(-47,3.8,117),Vector3(16,3.4,122),54.0],
		["gasoline_alley_rear",Vector3(36,4,108),Vector3(0,4.0,125),63.0],
		["garage_blocks",Vector3(36,9,119),Vector3(106,2.4,182),64.0],
		["garage_lane",Vector3(69,2.5,145),Vector3(48,2.3,178),64.0],
	]:
		camera.fov = view[3]
		camera.position = paddock.to_global(view[1])
		camera.look_at(paddock.to_global(view[2]))
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		var error := root.get_texture().get_image().save_png("res://tmp/indianapolis_"+str(view[0])+".png")
		assert(error == OK)
	print("INDIANAPOLIS PADDOCK: 96 numbered bays, 24 transporters, no added collision bodies")
	track.free()
	quit()
