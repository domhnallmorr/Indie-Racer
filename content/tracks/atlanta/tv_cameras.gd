extends "res://game/camera/track_tv_cameras.gd"
## The atlan99.scr cut distances use the same units and origin as the TRK.
const LAP_LENGTH_M := 2452.1411968
# Original cut start, Godot camera position, and vertical frame height in metres.
const SETS := [
	[
		[5150000, Vector3(300, 32, 55), 34.0],
		[16400000, Vector3(125, 22, -205), 31.0],
		[28000000, Vector3(-308, 29, -130), 29.0],
		[37000000, Vector3(-290, 32, 190), 31.0],
		[45500000, Vector3(35, 21, 195), 24.0],
	],
	[
		[4720000, Vector3(531, 64, 18), 42.0],
		[17000000, Vector3(-125, 27, -217), 30.0],
		[29000000, Vector3(-243, 60, -35), 43.0],
		[41000000, Vector3(10, 52, 232), 41.0],
	],
]

func _init(geometry: Dictionary) -> void:
	super("res://content/tracks/atlanta/banking.json", LAP_LENGTH_M, SETS)
	add_wall_set(geometry, [105.0, 350.0, 620.0, 900.0, 1180.0, 1450.0, 1720.0, 1985.0, 2210.0])
