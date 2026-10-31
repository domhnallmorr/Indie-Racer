extends Node3D
## Static photographic work poses, matching the canopy and pit-box crew.
const TEXTURE := preload("res://content/vehicles/safety_crew/recovery_workers.png")
const REGIONS := [Rect2(20, 160, 820, 750), Rect2(850, 60, 686, 880)]
const HEIGHTS := [1.15, 1.4]
var pose_index := 0
var work_target := Vector3.ZERO
var figure: Sprite3D

func _ready() -> void:
	figure = Sprite3D.new()
	figure.name = "WorkingFigure"
	figure.texture = TEXTURE
	figure.region_enabled = true
	figure.region_rect = REGIONS[pose_index]
	figure.pixel_size = HEIGHTS[pose_index] / figure.region_rect.size.y
	figure.position.y = HEIGHTS[pose_index] * .5
	figure.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	figure.shaded = true
	figure.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	figure.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(figure)

func _process(_delta: float) -> void:
	update_facing()

func update_facing() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		# Both atlas poses reach right; mirror when the car is to screen left.
		figure.flip_h = camera.global_basis.x.dot(work_target - global_position) < 0
