extends SceneTree
## Verify the exported asset and render it with Godot's runtime materials.
func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var car = load("res://content/vehicles/open_wheel/models/open_wheel.glb").instantiate()
	scene.add_child(car)
	var sharpe := "--sharpe" in OS.get_cmdline_user_args()
	var hornish := "--hornish" in OS.get_cmdline_user_args()
	var lazier := "--lazier" in OS.get_cmdline_user_args()
	var boat := "--boat" in OS.get_cmdline_user_args()
	var salazar := "--salazar" in OS.get_cmdline_user_args()
	var giaffone := "--giaffone" in OS.get_cmdline_user_args()
	var unser := "--unser" in OS.get_cmdline_user_args()
	var cheever := "--cheever" in OS.get_cmdline_user_args()
	var calkins := "--calkins" in OS.get_cmdline_user_args()
	var dare := "--dare" in OS.get_cmdline_user_args()
	var ward := "--ward" in OS.get_cmdline_user_args()
	var buhl := "--buhl" in OS.get_cmdline_user_args()
	var hattori := "--hattori" in OS.get_cmdline_user_args()
	var dismore := "--dismore" in OS.get_cmdline_user_args()
	var beechler := "--beechler" in OS.get_cmdline_user_args()
	var mcgehee := "--mcgehee" in OS.get_cmdline_user_args()
	var jaques := "--jaques" in OS.get_cmdline_user_args()
	var ray := "--ray" in OS.get_cmdline_user_args()
	var fisher := "--fisher" in OS.get_cmdline_user_args()
	var andre := "--andre" in OS.get_cmdline_user_args()
	var gordon := "--gordon" in OS.get_cmdline_user_args()
	var deferran := "--deferran" in OS.get_cmdline_user_args()
	var castroneves := "--castroneves" in OS.get_cmdline_user_args()
	var luyendyk := "--luyendyk" in OS.get_cmdline_user_args()
	var junqueira := "--junqueira" in OS.get_cmdline_user_args()
	var stewart := "--stewart" in OS.get_cmdline_user_args()
	var vasser := "--vasser" in OS.get_cmdline_user_args()
	var herb := "--herb" in OS.get_cmdline_user_args()
	var michael := "--michael" in OS.get_cmdline_user_args()
	var schroeder := "--schroeder" in OS.get_cmdline_user_args()
	var hamilton := "--hamilton" in OS.get_cmdline_user_args()
	var witherill := "--witherill" in OS.get_cmdline_user_args()
	var custom_skin := deferran or castroneves or gordon or andre or fisher or ray or jaques or sharpe or hornish or lazier or boat or salazar or giaffone or unser or cheever or calkins or dare or ward or buhl or hattori or dismore or beechler or mcgehee
	var prefix := "lazier_2001_" if lazier else ("hornish_2001_" if hornish else ("sharpe_2001_" if sharpe else "car_2001_"))
	custom_skin = custom_skin or luyendyk or junqueira or stewart or vasser or herb or michael or schroeder or hamilton
	if hamilton:
		prefix = "hamilton_2001_"
	if witherill:
		custom_skin = true
		prefix = "witherill_2001_"
	if schroeder:
		prefix = "schroeder_2001_"
	if michael:
		prefix = "michael_2001_"
	if herb:
		prefix = "herb_2001_"
	if vasser:
		prefix = "vasser_2001_"
	if junqueira:
		prefix = "junqueira_2001_"
	if stewart:
		prefix = "stewart_2001_"
	if luyendyk:
		prefix = "luyendyk_2001_"
	if boat:
		prefix = "boat_2001_"
	if salazar:
		prefix = "salazar_2001_"
	if giaffone:
		prefix = "giaffone_2001_"
	if unser:
		prefix = "unser_2001_"
	if cheever:
		prefix = "cheever_2001_"
	if calkins:
		prefix = "calkins_2001_"
	if dare:
		prefix = "dare_2001_"
	if ward:
		prefix = "ward_2001_"
	if buhl:
		prefix = "buhl_2001_"
	if hattori:
		prefix = "hattori_2001_"
	if dismore:
		prefix = "dismore_2001_"
	if beechler:
		prefix = "beechler_2001_"
	if mcgehee:
		prefix = "mcgehee_2001_"
	if jaques:
		prefix = "jaques_2001_"
	if ray:
		prefix = "ray_2001_"
	if fisher:
		prefix = "fisher_2001_"
	if andre:
		prefix = "andre_2001_"
	if gordon:
		prefix = "gordon_2001_"
	if deferran:
		prefix = "deferran_2001_"
	if castroneves:
		prefix = "castroneves_2001_"
	if custom_skin:
		var skin := "buddy_lazier_2001.png" if lazier else ("sam_hornish_2001.png" if hornish else "scott_sharpe_2001.png")
		if boat:
			skin = "billy_boat_2001.png"
		if salazar:
			skin = "eliseo_salazar_2001.png"
		if giaffone:
			skin = "felipe_giaffone_2001.png"
		if unser:
			skin = "al_unser_jr_2001.png"
		if cheever:
			skin = "eddie_cheever_2001.png"
		if calkins:
			skin = "buzz_calkins_2001.png"
		if dare:
			skin = "airton_dare_2001.png"
		if ward:
			skin = "jeff_ward_2001.png"
		if buhl:
			skin = "robbie_buhl_2001.png"
		if hattori:
			skin = "shigeaki_hattori_2001.png"
		if dismore:
			skin = "mark_dismore_2001.png"
		if beechler:
			skin = "donnie_beechler_2001.png"
		if mcgehee:
			skin = "robbie_mcgehee_2001.png"
		if jaques:
			skin = "jaques_lazier_2001.png"
		if ray:
			skin = "greg_ray_2001.png"
		if fisher:
			skin = "sarah_fisher_2001.png"
		if andre:
			skin = "didier_andre_2001.png"
		if gordon:
			skin = "robby_gordon_2001.png"
		if deferran:
			skin = "gil_de_ferran_2001.png"
		if castroneves:
			skin = "helio_castroneves_2001.png"
		if luyendyk:
			skin = "arie_luyendyk_2001.png"
		if junqueira:
			skin = "bruno_junqueira_2001.png"
		if stewart:
			skin = "tony_stewart_2001.png"
		if vasser:
			skin = "jimmy_vasser_2001.png"
		if herb:
			skin = "jon_herb_2001.png"
		if michael:
			skin = "michael_andretti_2001.png"
		if schroeder:
			skin = "jeret_schroeder_2001.png"
		if hamilton:
			skin = "davey_hamilton_2001.png"
		if witherill:
			skin = "cory_witherill_2001.png"
		assert(preload("res://content/vehicles/open_wheel/liveries/apply_livery.gd").apply(car,load("res://content/vehicles/open_wheel/liveries/"+skin)) == 14)
	var low := Vector3(INF,INF,INF)
	var high := Vector3(-INF,-INF,-INF)
	var paint_count := 0
	for node in car.find_children("*","MeshInstance3D",true,false):
		for s in range(node.mesh.get_surface_count()):
			var arrays: Array = node.mesh.surface_get_arrays(s)
			for vertex in arrays[Mesh.ARRAY_VERTEX]:
				var p: Vector3 = node.global_transform * vertex
				low = low.min(p)
				high = high.max(p)
			var mat = node.get_active_material(s)
			if mat.resource_name.begins_with("Livery_"):
				paint_count += 1
				assert(mat.albedo_texture != null,"Paint must retain a replaceable atlas")
				assert(arrays[Mesh.ARRAY_TEX_UV].size() == arrays[Mesh.ARRAY_VERTEX].size())
				for uv in arrays[Mesh.ARRAY_TEX_UV]:
					assert(uv.x >= -0.001 and uv.y >= -0.001 and uv.x <= 1.001 and uv.y <= 1.001)
	var size := high-low
	assert(absf(size.z-4.775)<0.015 and absf(size.x-2.0)<0.015)
	var front = car.find_child("WheelFrontLeft",true,false)
	var front_right = car.find_child("WheelFrontRight",true,false)
	var rear = car.find_child("WheelRearLeft",true,false)
	assert(front != null and front_right != null and rear != null)
	assert(absf(front_right.global_position.x-front.global_position.x-1.65)<0.001)
	assert(absf(front.global_position.z-rear.global_position.z+3.1)<0.001)
	assert(absf(front.global_position.z+1.342882)<0.001)
	assert(absf(rear.global_position.z-1.757118)<0.001)
	assert(absf(front.global_position.z-low.z-0.932118)<0.002)
	assert(paint_count == 14)
	for wing_name in ["FrontWing","RearWing"]:
		var wing = car.find_child(wing_name,true,false)
		assert(wing != null)
		var wing_size: Vector3 = wing.mesh.get_aabb().size
		assert(absf(wing_size.x-(1.62 if wing_name == "FrontWing" else 1.08))<0.002)
		assert(absf(wing_size.z-(0.32 if wing_name == "FrontWing" else 0.36))<0.002)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.10,0.13,0.17)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.8,0.87,1)
	world.environment.ambient_light_energy = 0.65
	scene.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-30,0)
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200,200)
	ground.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.14,0.17,0.21)
	ground.material_override = ground_mat
	ground.position.y = -0.01
	scene.add_child(ground)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.2
	camera.make_current()
	for view in (["front","rear","side","opposite"] if custom_skin else ["front","rear","side"]):
		camera.position = Vector3(5,3.1,-7) if view == "front" else (Vector3(4,2.3,7) if view == "rear" else Vector3(8,1.3,0))
		if view == "opposite":
			camera.position = Vector3(-8,1.3,0)
		camera.look_at(Vector3(0,0.45,0))
		for i in range(6):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://builds/"+prefix+view+".png")
	if custom_skin:
		print(prefix.to_upper(), " CAPTURE PASSED: 14 textured panels and vehicle geometry checks.")
		quit()
		return
	# Exercise the future skin path with a diagnostic texture on this instance only.
	var atlas := Image.create(256,256,false,Image.FORMAT_RGBA8)
	for y in range(256):
		for x in range(256):
			atlas.set_pixel(x,y,Color(0.08,0.3,0.8) if (x/16+y/16)%2 == 0 else Color.WHITE)
	var texture := ImageTexture.create_from_image(atlas)
	assert(preload("res://content/vehicles/open_wheel/liveries/apply_livery.gd").apply(car,texture) == 14)
	var untouched = load("res://content/vehicles/open_wheel/models/open_wheel.glb").instantiate()
	var original_nose = untouched.find_child("Nose",true,false)
	assert(original_nose.get_active_material(0).albedo_texture != texture,"Livery overrides must stay instance-local")
	untouched.free()
	camera.position = Vector3(5,3.1,-7)
	camera.look_at(Vector3(0,0.45,0))
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://builds/car_2001_uv_check.png")
	print("IR05 OVAL PASSED: bounds ",size,"; 3.1 m wheelbase; ",paint_count," textured paint panels with valid UVs.")
	quit()
