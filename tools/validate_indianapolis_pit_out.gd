extends SceneTree
## Probe the authored apron/grass/paving skins and render reference views.
var failures := 0
var probes := 0

func _initialize() -> void:
	call_deferred("run")

func vector(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func run() -> void:
	var track = load("res://content/tracks/indianapolis/scenes/track.tscn").instantiate()
	root.add_child(track)
	await physics_frame
	await physics_frame
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var road: Array = []
	for strip in data.strips:
		if strip.name == "RacingSurface": road = strip.rows
		if strip.name not in ["Apron","PitOutGrass","PitOutPavedSeparation","PitOutInfieldGrass","PitOutInfieldAccess","PitRoad"]: continue
		for i in range(1,strip.rows.size()-1,7):
			for j in range(strip.rows[i].size()-1):
				var a := vector(strip.rows[i][j])
				var b := vector(strip.rows[i+1][j])
				var c := vector(strip.rows[i+1][j+1])
				if (b-a).cross(c-a).length() < .0001: continue
				var at := (a+b+c)/3.0
				var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP))
				probes += 1
				if hit.is_empty() or absf(hit.position.y-at.y) > .002 or hit.normal.y < .97:
					failures += 1
					if failures < 8: print("Surface mismatch ",strip.name," row ",i," at ",at," hit ",hit)
	print("INDIANAPOLIS PIT OUT: ",probes," surface probes, failures=",failures)
	if DisplayServer.get_name() == "headless":
		quit(0 if failures == 0 else 1)
		return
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
	camera.near = 2.0
	camera.far = 5000
	root.add_child(camera)
	for view in [["turn1",510.0],["short_chute",805.0],["turn2",1190.0],["exit",1455.0],
		["surface_close",510.0],["grass_close",510.0],["turn3",2500.0],["turn4",3100.0]]:
		var index := int(view[1]/4023.36*(road.size()-1))
		var edge := vector(road[index][-1])
		var inward := (edge-vector(road[index][0])).normalized()
		var forward := (vector(road[index+1][-1])-edge).normalized()
		camera.position = edge-inward*38-forward*95+Vector3.UP*65
		camera.look_at(edge+inward*8+forward*70)
		camera.near = 2.0
		if view[0] == "surface_close":
			camera.near = .15
			camera.position = edge-inward*5+Vector3.UP*2.2
			camera.look_at(edge-inward*6+forward*24)
		elif view[0] == "grass_close":
			camera.near = .15
			camera.position = edge+inward*5+Vector3.UP*2.5
			camera.look_at(edge+inward*6+forward*8)
		for frame in range(6): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tmp/indianapolis_pit_out_"+view[0]+".png")
	quit(0 if failures == 0 else 1)
