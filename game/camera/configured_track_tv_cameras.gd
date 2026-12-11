extends "res://game/camera/track_tv_cameras.gd"


func _init(config_file: String, geometry: Dictionary) -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(config_file))
	var camera_sets: Array = []
	for view in config.sets:
		var shots: Array = []
		for shot in view:
			var eye: Array = shot[1]
			var framing_lift := float(shot[3]) if shot.size() > 3 else 0.0
			shots.append([float(shot[0])/TRACK_UNIT_M, Vector3(eye[0], eye[1], eye[2]), shot[2], framing_lift])
		camera_sets.append(shots)
	var banking_file := config_file.get_base_dir().path_join("banking.json")
	var road_rows: Array = []
	if config.get("uniform_road_samples", false):
		banking_file = ""
		for strip in geometry.strips:
			if strip.name == "RacingSurface":
				road_rows = strip.rows
				break
	super(banking_file, config.lap_length_m, camera_sets, road_rows)
	var wall_stations: Array[float] = []
	wall_stations.assign(config.wall_stations_m)
	add_wall_set(geometry, wall_stations)
