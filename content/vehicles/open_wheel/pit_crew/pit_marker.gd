extends Node3D
## Photographic, camera-facing crew for an assigned pit box.
const CREW_TEXTURE := preload("res://content/vehicles/open_wheel/pit_crew/crew_sprites.png")
const CREW_SHADER := preload("res://content/vehicles/open_wheel/pit_crew/pit_crew.gdshader")
const GUIDE_OFFSET := Vector3(-1.7, 0, -3.7)
const GUIDE_REGION := Rect2(35, 0, 480, 840)
const CHANGER_REGIONS := [Rect2(570, 325, 570, 515), Rect2(1230, 325, 520, 515)]
const WAVE_SECONDS := 1.25

var guide: Sprite3D
var tyre_changers: Array[Sprite3D] = []
var wave_remaining := 0.0
var wave_material: ShaderMaterial
var crew_material: ShaderMaterial

func configure(pit_pose: Transform3D, box_id: String, overall_colour := Color.TRANSPARENT) -> void:
	transform = pit_pose * Transform3D(Basis.IDENTITY, GUIDE_OFFSET)
	set_meta("pit_box_id", box_id)
	wave_material = ShaderMaterial.new()
	wave_material.shader = CREW_SHADER
	wave_material.set_shader_parameter("crew_texture", CREW_TEXTURE)
	wave_material.set_shader_parameter("overall_colour", overall_colour)
	if overall_colour.a > 0.0:
		crew_material = wave_material.duplicate()

func _ready() -> void:
	guide = _add_figure("StandingGuide", GUIDE_REGION, 1.88, Vector3.ZERO)
	# Local pit coordinates: the car points along -Z, front axle ahead of centre.
	for axle in range(2):
		for side in [-1.0, 1.0]:
			var slot := axle * 2 + (0 if side < 0 else 1)
			var wheel_z := -1.55 if axle == 0 else 1.55
			var figure := _add_figure("TyreChanger%d" % (slot + 1), CHANGER_REGIONS[slot % 2],
				1.15, Vector3(side * 1.95, 0, wheel_z) - GUIDE_OFFSET)
			figure.set_meta("faces_right", slot % 2 == 0)
			tyre_changers.append(figure)
	_update_facing()

func watch_departure(state: Node) -> void:
	state.pit_stall_changed.connect(_on_pit_stall_changed.bind(state))

func _on_pit_stall_changed(state: Node) -> void:
	if state.pit_stall_state == state.StallState.RELEASING:
		wave_remaining = WAVE_SECONDS
	elif state.pit_stall_state != state.StallState.NONE:
		wave_remaining = 0.0

func _process(delta: float) -> void:
	if wave_remaining > 0.0:
		var elapsed := WAVE_SECONDS - wave_remaining
		var sweep := sin(elapsed * TAU * 2.4) * smoothstep(0.0, 0.16, wave_remaining)
		wave_material.set_shader_parameter("wave_angle", deg_to_rad(26.0) * sweep)
		guide.material_override = wave_material
		wave_remaining = maxf(0.0, wave_remaining - delta)
	elif guide.material_override != crew_material:
		guide.material_override = crew_material
	_update_facing()

func _update_facing() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var car_centre := to_global(-GUIDE_OFFSET)
	for figure in tyre_changers:
		# Keep the tools directed toward the car as the camera moves around it.
		var toward_car := camera.global_basis.x.dot(car_centre - figure.global_position) > 0
		figure.flip_h = toward_car != bool(figure.get_meta("faces_right"))

func _add_figure(label: String, region: Rect2, height: float, foot: Vector3) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.name = label
	sprite.texture = CREW_TEXTURE
	sprite.region_enabled = true
	sprite.region_rect = region
	sprite.pixel_size = height / region.size.y
	sprite.position = foot + Vector3.UP * height * .5
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.material_override = crew_material
	add_child(sprite)
	return sprite
