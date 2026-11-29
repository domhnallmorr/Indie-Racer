extends SceneTree
const TrackData = preload("res://game/race/track_session_data.gd")
var failures: Array[String] = []

func _initialize() -> void:
	var data = TrackData.new()
	for value in [0,-.1,"0.95",null,true,INF,NAN]:
		check(not TrackData.valid_grip_multiplier(value), "Reject invalid grip: "+str(value))
	for value in [.95,1,1.1]:
		check(TrackData.valid_grip_multiplier(value), "Accept positive grip")
	check(data.load_config("res://content/tracks/atlanta/session.json") == OK, "Atlanta loads")
	var configured_grip: float = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/session.json")).get("grip_multiplier",1.0)
	check(is_equal_approx(data.grip_multiplier,configured_grip), "Atlanta overrides grip")
	check(data.exclude_racing_surface_from_pits, "Atlanta excludes racing surface from pits")
	# Reusing the loader must restore the default rather than leak Atlanta's value.
	check(data.load_config("res://content/tracks/michigan/session.json") == OK, "Michigan loads")
	check(is_equal_approx(data.grip_multiplier,1.0), "Default restored on another track")
	check(not data.exclude_racing_surface_from_pits, "Pit exclusion defaults restore on another track")
	for failure in failures: push_error(failure)
	print("TRACK GRIP VALIDATION: ","PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)

func check(ok: bool,message: String) -> void:
	if not ok: failures.append(message)
