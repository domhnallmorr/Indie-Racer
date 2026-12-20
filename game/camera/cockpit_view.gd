extends Node3D
## Visual cockpit only. Mirror cameras share the main world; no vehicle physics.
const DASH = preload("res://game/ui/cockpit_dashboard.gd")
const MIRROR_GLASS = preload("res://game/camera/mirror_glass.gdshader")
const DEFAULT_POSITION := Vector3(0, .80, .28)
const MAX_DEPTH_OFFSET := .12
const MIN_EYE_HEIGHT := .73
const MAX_EYE_HEIGHT := .94
const MAX_SIDE_OFFSET := .12
const SEAT_STEP := .01
const DEFAULT_FOV := 65.0
var preferences_path := "user://cockpit_view.cfg"
var camera: Camera3D
var interior: Node3D
var mirror_views: Array[SubViewport] = []
var active := false
var rear_cameras: Array[Camera3D] = []
var rear_local_poses: Array[Transform3D] = []
var dashboard_view: SubViewport
var dashboard: DASH
var virtual_mirror: PanelContainer
var gear_lever: Node3D
var fuel_mix_dial: Node3D
var last_gear := ""
var shift_pulse := 0.0
var shift_direction := 1.0

func _ready() -> void:
	var visual = get_parent().get_node("Visual")
	position = visual.get_meta("cockpit_offset",Vector3.ZERO)
	interior = load("res://content/vehicles/open_wheel/models/cockpit.glb").instantiate()
	add_child(interior)
	var exterior_nose := visual.find_child("Nose",true,false) as MeshInstance3D
	for mesh in interior.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 4
		if mesh.name.begins_with("Mirror"):
			mesh.hide()
		for surface in range(mesh.mesh.get_surface_count()):
			var original := mesh.get_active_material(surface) as StandardMaterial3D
			if original == null:
				continue
			# Tune only the interior. Several surfaces share imported resources.
			var finish := original.duplicate() as StandardMaterial3D
			finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			finish.vertex_color_use_as_albedo = (mesh.mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR) != 0
			finish.vertex_color_is_srgb = true
			match original.resource_name:
				"WindDeflector", "PolishedEdge":
					finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					finish.cull_mode = BaseMaterial3D.CULL_DISABLED
					mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				"CockpitRed":
					var body := exterior_nose.get_active_material(0) as StandardMaterial3D if exterior_nose else null
					if visual.has_meta("cockpit_trim_colour"):
						finish.albedo_color = visual.get_meta("cockpit_trim_colour")
					elif body != null:
						finish.albedo_color = body.albedo_color * Color(.91,.59,.56)
					finish.roughness = .36
					finish.clearcoat_enabled = true
					finish.clearcoat = .26
					finish.clearcoat_roughness = .3
					finish.metallic_specular *= .62
				"CockpitCarbon":
					finish.albedo_color *= Color(.98,.97,.95)
					finish.metallic_specular *= .72
				"SatinAluminium":
					finish.albedo_color *= Color(1,.95,.9)
					finish.metallic = .54
					finish.roughness = .4
				"GreyBraidedLoom":
					finish.metallic = .37
					finish.metallic_specular = .62
				_:
					finish.albedo_color *= Color(.90,.86,.81)
					finish.metallic_specular *= .69
			mesh.set_surface_override_material(surface,finish)
	gear_lever = interior.find_child("GearLeverPivot", true, false)
	fuel_mix_dial = interior.get_node("FuelMixMount/FuelMixPivot")
	# Hide the exterior driver and small placeholder cockpit parts only from this camera.
	for mesh in visual.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2
		if mesh.name.begins_with("Driver") or mesh.name.begins_with("Helmet") or mesh.name.begins_with("Mirror") or mesh.name.begins_with("SteeringWheel") or mesh.name.begins_with("CockpitRim") or mesh.name.begins_with("CockpitLining"):
			mesh.layers = 16
	var nose_mesh: ArrayMesh = visual.cockpit_nose_mesh()
	if nose_mesh != null:
		# Parent both views together so the player livery and suspension apply
		# to both. Only the complete exterior casts a shadow.
		var nose := MeshInstance3D.new()
		nose.name = "CockpitNose"
		nose.mesh = nose_mesh
		nose.set_surface_override_material(0, exterior_nose.get_active_material(0))
		nose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nose.layers = 4
		exterior_nose.layers = 16
		exterior_nose.add_child(nose)
	camera = Camera3D.new()
	camera.name = "DriverEye"
	camera.doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	_load_view()
	camera.rotation_degrees.x = -6
	camera.near = .025
	camera.far = 3000
	camera.cull_mask = 7
	add_child(camera)
	var display := SubViewport.new()
	dashboard_view = display
	display.size = Vector2i(960,440)
	display.disable_3d = true
	display.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(display)
	dashboard = DASH.new()
	dashboard.player = get_parent()
	display.add_child(dashboard)
	_surface("Dashboard", Vector3(0,.58,-.181), Vector2(.358,.172), display, false)
	var mirror := SubViewport.new()
	mirror.name = "VirtualMirrorView"
	mirror.size = Vector2i(960, 180)
	mirror.world_3d = get_viewport().world_3d
	# Only the main camera listens; the mirror must not duplicate spatial audio.
	mirror.audio_listener_enable_3d = false
	mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mirror)
	mirror_views.append(mirror)
	var rear := Camera3D.new()
	rear.name = "VirtualMirrorCamera"
	rear.position = Vector3(0, .90, .28)
	rear.rotation.y = PI
	# A wide horizontal field of view, independent of cockpit seat/FOV changes.
	rear.keep_aspect = Camera3D.KEEP_WIDTH
	rear.fov = 100
	rear.near = .08
	rear.far = 1500
	rear.cull_mask = 1
	mirror.add_child(rear)
	rear_cameras.append(rear)
	rear_local_poses.append(rear.transform)
	rear.global_transform = global_transform * rear.transform
	rear.current = true
	_add_virtual_mirror(mirror)
	activate()

func _add_virtual_mirror(view: SubViewport) -> void:
	var overlay := CanvasLayer.new()
	overlay.name = "VirtualMirrorOverlay"
	overlay.layer = -1 # Below the race menus and HUD, above the 3D world.
	add_child(overlay)
	virtual_mirror = PanelContainer.new()
	virtual_mirror.name = "VirtualMirror"
	overlay.add_child(virtual_mirror)
	virtual_mirror.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	virtual_mirror.offset_left = -246
	virtual_mirror.offset_right = 246
	virtual_mirror.offset_top = 18
	virtual_mirror.offset_bottom = 120
	virtual_mirror.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("15181a")
	frame.border_color = Color("363d40")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(15)
	const BEZEL_WIDTH := 6.0
	frame.set_content_margin_all(BEZEL_WIDTH)
	virtual_mirror.add_theme_stylebox_override("panel", frame)
	var image := TextureRect.new()
	image.texture = view.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_SCALE
	image.flip_h = true
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glass := ShaderMaterial.new()
	glass.shader = MIRROR_GLASS
	var frame_size := Vector2(
		virtual_mirror.offset_right - virtual_mirror.offset_left,
		virtual_mirror.offset_bottom - virtual_mirror.offset_top,
	)
	glass.set_shader_parameter("glass_size", frame_size - Vector2.ONE * (2.0 * BEZEL_WIDTH))
	image.material = glass
	virtual_mirror.add_child(image)
	var stem := Polygon2D.new()
	stem.name = "MirrorStem"
	stem.color = Color("1b1f22")
	stem.z_index = -1
	stem.position.x = frame_size.x * .5
	var stem_top := -virtual_mirror.offset_top
	stem.polygon = PackedVector2Array([
		Vector2(-24, stem_top), Vector2(24, stem_top), Vector2(20, 2), Vector2(-20, 2),
	])
	virtual_mirror.add_child(stem)

func _process(delta: float) -> void:
	# SubViewport cameras do not inherit the car transform. Follow spawn/repositioning.
	for i in range(rear_cameras.size()):
		rear_cameras[i].global_transform = global_transform * rear_local_poses[i]
	# A small spring-return movement follows accepted gear changes, including auto.
	var gear: String = get_parent().gear_text
	if gear != last_gear:
		if not last_gear.is_empty() and active:
			var next_index := -1 if gear == "R" else gear.to_int()
			var previous_index := -1 if last_gear == "R" else last_gear.to_int()
			shift_direction = 1.0 if next_index > previous_index else -1.0
			shift_pulse = .24
		last_gear = gear
	shift_pulse = maxf(0.0, shift_pulse - delta)
	if gear_lever != null:
		gear_lever.rotation.x = sin(shift_pulse / .24 * PI) * .09 * shift_direction
	# The selector stays put when saving is suspended under yellow or in the pits.
	var state = get_parent().player_state
	if state != null:
		var target := deg_to_rad(60.0 * (state.FuelMix.LEAN - state.fuel_mix))
		fuel_mix_dial.rotation.z = move_toward(fuel_mix_dial.rotation.z, target, deg_to_rad(600.0) * delta)

func _surface(label: String, pos: Vector3, dimensions: Vector2, viewport: SubViewport, flip: bool) -> void:
	var panel := MeshInstance3D.new()
	panel.name = label
	# Match the 4 mm tool radius in the instrument seal.
	var half := dimensions * .5
	const RADIUS := .004
	var outline := PackedVector2Array()
	var corners := [Vector2(1,1), Vector2(-1,1), Vector2(-1,-1), Vector2(1,-1)]
	for corner in range(4):
		var center: Vector2 = corners[corner] * (half - Vector2.ONE * RADIUS)
		for step in range(5):
			var angle := (float(corner) + float(step) / 4.0) * PI * .5
			outline.append(center + Vector2.from_angle(angle) * RADIUS)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for point in outline:
		vertices.append(Vector3(point.x,point.y,0))
		normals.append(Vector3(0,0,1))
		uvs.append(Vector2(point.x/dimensions.x+.5,.5-point.y/dimensions.y))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var indices := PackedInt32Array()
	for i in range(1, outline.size() - 1):
		indices.append_array(PackedInt32Array([0, i + 1, i]))
	arrays[Mesh.ARRAY_INDEX] = indices
	var screen_mesh := ArrayMesh.new()
	screen_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	panel.mesh = screen_mesh
	panel.position = pos
	panel.layers = 4
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = viewport.get_texture()
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	if flip:
		material.uv1_scale.x = -1
		material.uv1_offset.x = 1
	panel.material_override = material
	add_child(panel)

func activate() -> void:
	active = true
	virtual_mirror.show()
	camera.make_current()
	dashboard.set_process(true)
	dashboard.refresh()
	for mirror in mirror_views:
		mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS

func deactivate() -> void:
	active = false
	virtual_mirror.hide()
	dashboard.set_process(false)
	dashboard_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for mirror in mirror_views:
		mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _select_mix_at(pixel: Vector2) -> bool:
	# Hit the fixed face in mount space, independent of seat position and dial angle.
	var mount: Node3D = fuel_mix_dial.get_parent()
	var origin := mount.to_local(camera.project_ray_origin(pixel))
	var direction := mount.global_basis.inverse() * camera.project_ray_normal(pixel)
	var hit = Plane(Vector3.BACK, 0).intersects_ray(origin, direction)
	if hit == null or hit.length() > .0185:
		return false
	var state = get_parent().player_state
	var selection: int = state.FuelMix.LEAN
	if hit.x < -.006:
		selection = state.FuelMix.NORMAL
	elif hit.x > .006:
		selection = state.FuelMix.EXTRA_LEAN
	return get_parent().adjust_live_mix(selection - state.fuel_mix)

func _load_view() -> void:
	camera.position = DEFAULT_POSITION
	camera.fov = DEFAULT_FOV
	var config := ConfigFile.new()
	if preferences_path.is_empty() or config.load(preferences_path) != OK:
		return
	var seat = config.get_value("view", "position", DEFAULT_POSITION)
	if seat is Vector3 and seat.is_finite():
		camera.position = _limit_seat(seat)
	var fov = config.get_value("view", "fov", DEFAULT_FOV)
	if (fov is float or fov is int) and is_finite(fov):
		camera.fov = clampf(fov, 45, 85)

func _limit_seat(seat: Vector3) -> Vector3:
	return seat.clamp(
		Vector3(-MAX_SIDE_OFFSET, MIN_EYE_HEIGHT, DEFAULT_POSITION.z - MAX_DEPTH_OFFSET),
		Vector3(MAX_SIDE_OFFSET, MAX_EYE_HEIGHT, DEFAULT_POSITION.z + MAX_DEPTH_OFFSET))

func _save_view() -> void:
	if preferences_path.is_empty():
		return
	var config := ConfigFile.new()
	config.set_value("view", "position", camera.position)
	config.set_value("view", "fov", camera.fov)
	var error := config.save(preferences_path)
	if error != OK:
		push_warning("Could not save cockpit view: " + error_string(error))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and active and camera.current and get_parent().driving_enabled:
		if _select_mix_at(event.position):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and active and camera.current and get_parent().driving_enabled:
		var seat_key: Key = event.keycode if event.keycode != 0 else event.physical_keycode
		if event.physical_keycode in [KEY_KP_ADD, KEY_KP_SUBTRACT]:
			seat_key = event.physical_keycode
		var direction := Vector3.ZERO
		match seat_key:
			KEY_2, KEY_KP_2: direction = Vector3.DOWN
			KEY_8, KEY_KP_8: direction = Vector3.UP
			KEY_4, KEY_KP_4: direction = Vector3.LEFT
			KEY_6, KEY_KP_6: direction = Vector3.RIGHT
			KEY_EQUAL, KEY_PLUS: direction = Vector3.FORWARD
			KEY_MINUS: direction = Vector3.BACK
		if direction != Vector3.ZERO:
			var seat := _limit_seat(camera.position + direction * SEAT_STEP)
			if seat != camera.position:
				camera.position = seat
				_save_view()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.keycode if event.keycode != 0 else event.physical_keycode
		if event.physical_keycode in [KEY_KP_ADD,KEY_KP_SUBTRACT]:
			key = event.physical_keycode
		if key in [KEY_5, KEY_RIGHT]:
			activate()
		elif key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_6, KEY_7, KEY_LEFT, KEY_PAGEUP, KEY_PAGEDOWN, KEY_KP_ADD, KEY_KP_SUBTRACT] and (not active or key not in [KEY_2, KEY_4, KEY_6]):
			deactivate()
		elif active:
			match key:
				KEY_BRACKETLEFT: camera.fov = maxf(45, camera.fov - 2)
				KEY_BRACKETRIGHT: camera.fov = minf(85, camera.fov + 2)
				KEY_HOME:
					camera.position = DEFAULT_POSITION
					camera.fov = DEFAULT_FOV
				_: return
			_save_view()
