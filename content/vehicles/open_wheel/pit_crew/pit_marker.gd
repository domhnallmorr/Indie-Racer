extends Node3D
## Photographic, camera-facing crew for the player's assigned pit box.
const CREW_TEXTURE := preload("res://content/vehicles/open_wheel/pit_crew/crew_sprites.png")
const GUIDE_OFFSET := Vector3(-1.7, 0, -3.7)
const GUIDE_REGION := Rect2(80, 0, 390, 840)
const CHANGER_REGIONS := [Rect2(570, 325, 570, 515), Rect2(1230, 325, 520, 515)]
var tyre_changers: Array[Sprite3D] = []

func configure(pit_pose: Transform3D, box_id: String) -> void:
	transform = pit_pose * Transform3D(Basis.IDENTITY, GUIDE_OFFSET)
	set_meta("pit_box_id", box_id)

func _ready() -> void:
	_add_figure("StandingGuide", GUIDE_REGION, 1.88, Vector3.ZERO)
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

func _process(_delta: float) -> void:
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
	add_child(sprite)
	return sprite
