extends SceneTree
## Bake two TV shots of the project's cars. Rebuild only when changing the replay.
const DIR := "res://content/tracks/indianapolis/"
const CARS := "res://content/vehicles/open_wheel/"
const TILE := Vector2i(192,144)

func _initialize() -> void:
	call_deferred("_render")

func _render() -> void:
	root.size = TILE*2
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	root.add_child(world)
	var track = load(DIR+"scenes/track.tscn").instantiate()
	root.add_child(track)
	var points: Array = JSON.parse_string(FileAccess.get_file_as_string(DIR+"ai/race_line.json")).points
	var cars: Array[Node3D] = []
	for skin in ["sam_hornish","gil_de_ferran","buddy_lazier","greg_ray"]:
		var car = load(CARS+"models/open_wheel.glb").instantiate()
		root.add_child(car)
		preload("res://content/vehicles/open_wheel/liveries/apply_livery.gd").apply(car,load(CARS+"liveries/"+skin+"_2001.png"))
		cars.append(car)
	var camera := Camera3D.new()
	root.add_child(camera)
	var atlas := Image.create_empty(TILE.x*8,TILE.y*8,false,Image.FORMAT_RGB8)
	for frame in range(64):
		# Two 2-second passes on the backstraight and the run to the bricks.
		var shot: Array = track.tv_cameras.sets[0][3 if frame < 32 else 7]
		var first := (740 if frame < 32 else 1800)+(frame%32)*3
		for i in range(cars.size()):
			var idx := first-i*4
			var at := _point(points[idx])
			var forward := (_point(points[idx+1])-at).normalized()
			var offset := forward.cross(Vector3.UP)*(1.8 if i%2 else -1.0)
			cars[i].look_at_from_position(at+offset,at+offset+forward)
			cars[i].reset_physics_interpolation()
		var focus := cars[0].position.lerp(cars[1].position,.4)+Vector3.UP*.48
		camera.look_at_from_position(shot[1],focus)
		# Widen the shot as the leading pair pass underneath the camera.
		var distance := camera.position.distance_to(focus)
		var half_height := 4.8 if frame < 32 else lerpf(6.6,3.2,smoothstep(28,92,distance))
		camera.fov = rad_to_deg(2*atan(half_height/distance))
		camera.reset_physics_interpolation()
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.resize(TILE.x,TILE.y,Image.INTERPOLATE_LANCZOS)
		image.convert(Image.FORMAT_RGB8)
		atlas.blit_rect(image,Rect2i(Vector2i.ZERO,TILE),Vector2i(frame%8,frame>>3)*TILE)
	var error := atlas.save_webp(DIR+"turn_four_replay.webp",true,.87)
	print("IMS replay saved: ",error_string(error))
	quit(error)

func _point(p: Array) -> Vector3:
	return Vector3(p[0],p[1]+.015,p[2])
