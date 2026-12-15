extends RefCounted
## Player choices shared by the weekend menu and the in-session roster panel.

const PATH := "user://weekend_preferences.cfg"
const SECTION := "weekend"
const DEFAULTS := {
	"track_id": "mile_oval",
	"file": "res://content/rosters/irl_2001/manifest.json",
	"race_laps": 10,
	"spectator": false,
	"max_fuel_capacity_gal": 35.0,
	"ai_strength": 100,
	"incident_mode": "everyone",
	"scale_incidents_with_race_length": false,
	"wind_mode": "constant",
	"wind_direction": 0,
	"wind_speed_mph": 0.0,
	"seed": -1,
}

static func read() -> Dictionary:
	var config := ConfigFile.new()
	var preferences := {}
	if config.load(PATH) != OK:
		return preferences
	for key in DEFAULTS:
		var value: Variant = config.get_value(SECTION, key, DEFAULTS[key])
		if typeof(value) == typeof(DEFAULTS[key]) and (not value is float or is_finite(value)):
			preferences[key] = value
	return preferences

static func save_changes(changes: Dictionary) -> Error:
	if changes.is_empty():
		return OK
	var preferences := read()
	preferences.merge(changes, true)
	var config := ConfigFile.new()
	for key in DEFAULTS:
		if preferences.has(key):
			config.set_value(SECTION, key, preferences[key])
	var temporary_path := "%s.%d.tmp" % [PATH, OS.get_process_id()]
	var error := config.save(temporary_path)
	if error == OK:
		error = DirAccess.rename_absolute(temporary_path, PATH)
	if error != OK:
		if FileAccess.file_exists(temporary_path):
			DirAccess.remove_absolute(temporary_path)
		push_warning("Could not save weekend preferences (%s)." % error_string(error))
	return error
