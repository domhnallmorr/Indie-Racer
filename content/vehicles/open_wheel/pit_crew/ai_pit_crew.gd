extends "res://content/vehicles/open_wheel/pit_crew/pit_marker.gd"

var driver

func _approaching() -> bool:
	return driver.mode == driver.Mode.PIT_ENTRY
