extends Node3D
## Static photographic work poses, matching the canopy and pit-box crew.
enum Pose { INSPECTOR, MECHANIC, RADIO, EXTINGUISHER, EQUIPMENT }
const CAR_CREW := preload("res://content/vehicles/safety_crew/recovery_workers.png")
const SUPPORT_CREW := preload("res://content/vehicles/safety_crew/recovery_support.png")
const POSES := {
	Pose.INSPECTOR: [CAR_CREW, Rect2(20, 160, 820, 750), 1.15],
	Pose.MECHANIC: [CAR_CREW, Rect2(850, 60, 686, 880), 1.4],
	Pose.RADIO: [SUPPORT_CREW, Rect2(211, 5, 310, 712), 1.80],
	Pose.EXTINGUISHER: [SUPPORT_CREW, Rect2(788, 9, 500, 704), 1.74],
	Pose.EQUIPMENT: [SUPPORT_CREW, Rect2(1465, 40, 570, 673), 1.62],
}
var pose := Pose.INSPECTOR
var work_target := Vector3.ZERO
var figure: Sprite3D

func _ready() -> void:
	figure = Sprite3D.new()
	figure.name = "WorkingFigure"
	var artwork: Array = POSES[pose]
	figure.texture = artwork[0]
	figure.region_enabled = true
	figure.region_rect = artwork[1]
	var height: float = artwork[2]
	figure.pixel_size = height / figure.region_rect.size.y
	figure.position.y = height * .5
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
		# All poses face right in the artwork.
		figure.flip_h = camera.global_basis.x.dot(work_target - global_position) < 0
