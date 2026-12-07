extends "res://game/camera/track_tv_cameras.gd"
## Original miami.scr cut start, Godot camera position, and vertical frame height.
const LAP_LENGTH_M := 2421.5902292
const SETS := [
	[
		[4700000, Vector3(325, 23, 105), 29.0],
		[13400000, Vector3(303, 30, -121), 31.0],
		[23000000, Vector3(-190, 22, -171), 29.0],
		[33150000, Vector3(-407, 17, -2), 24.0],
		[38358848, Vector3(-344, 24, 142), 27.0],
		[41946848, Vector3(38, 27, 178), 30.0],
	],
	[
		[6700000, Vector3(495, 38, 177), 34.0],
		[12150000, Vector3(508, 43, -124), 37.0],
		[19750000, Vector3(105, 25, -234), 33.0],
		[29340000, Vector3(-337, 28, -102), 30.0],
		[35645684, Vector3(-530, 45, 115), 37.0],
		[41294976, Vector3(-12, 50, 154), 43.0],
	],
]


func _init(geometry: Dictionary) -> void:
	super("res://content/tracks/homestead/banking.json", LAP_LENGTH_M, SETS)
	add_wall_set(geometry, [92.0, 350.0, 625.0, 895.0, 1160.0, 1435.0, 1705.0, 1950.0, 2205.0])
