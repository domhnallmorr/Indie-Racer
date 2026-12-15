extends SceneTree
## Run headless for coverage, or with a renderer and -- --preview for a contact sheet.
const Helmets := preload("res://content/vehicles/open_wheel/liveries/helmets.gd")
const Car := preload("res://content/vehicles/open_wheel/models/open_wheel.glb")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var car := Car.instantiate()
	var shell := car.find_child("DriverHelmet", true, false) as MeshInstance3D
	var visor := car.find_child("HelmetVisor", true, false) as MeshInstance3D
	var seen := {}
	var count := 0
	for folder in DirAccess.get_directories_at("res://content/rosters"):
		var roster: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
			"res://content/rosters/%s/manifest.json" % folder))
		for entry in roster.entries:
			var driver: String = Helmets.ALIASES.get(entry.driver_name, entry.driver_name)
			if folder.begins_with("irl_2001") and not Helmets.DESIGNS.has(driver):
				push_error("Missing design for " + driver)
				quit(1)
				return
			Helmets.apply(car, entry.driver_name, Color.html(entry.colour))
			if shell.material_override == null or visor.material_override != null:
				quit(1)
				return
			seen[driver] = true
			count += 1
	print("Checked %d roster entries, %d drivers" % [count, seen.size()])
	if "--preview" in OS.get_cmdline_user_args():
		await _preview(car, shell, visor)
	car.free()
	quit()

func _preview(car: Node3D, shell: MeshInstance3D, visor: MeshInstance3D) -> void:
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.size = Vector2i(1280, 960)
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.04
	camera.position.z = 2.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("202633")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.65
	view.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -30, 0)
	view.add_child(sun)
	var i := 0
	for driver in Helmets.DESIGNS:
		Helmets.apply(car, driver, Color.WHITE)
		var pivot := Node3D.new()
		view.add_child(pivot)
		pivot.scale = Vector3.ONE * 0.88
		pivot.position = Vector3((i % 8 - 3.5) * 0.34, (2.5 - floori(i / 8.0)) * 0.34 + 0.024, 0)
		pivot.rotation_degrees = Vector3(0, 125, 0)
		pivot.rotate_x(0.42)
		for part in [shell, visor]:
			var copy := MeshInstance3D.new()
			copy.mesh = part.mesh
			copy.material_override = part.material_override
			copy.position = -shell.get_aabb().get_center()
			pivot.add_child(copy)
		var label := Label.new()
		label.text = driver
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size.x = 160
		label.position = Vector2(i % 8 * 160, floori(i / 8.0) * 160 + 134)
		label.add_theme_font_size_override("font_size", 12 if driver.length() > 19 else 13)
		view.add_child(label)
		i += 1
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("res://tmp/helmets.png")
