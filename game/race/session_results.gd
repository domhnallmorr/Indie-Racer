extends RefCounted

static func race(timing: Node, race_laps: int) -> Dictionary:
	# Compare the measured line crossings, including laps led by drivers who later retired.
	var first_by_lap: Dictionary = {}
	var standings: Array[Dictionary] = timing.standings()
	for entry in standings:
		var crossings: Dictionary = entry.get("line_crossings", {})
		for lap in crossings:
			if lap < 1 or lap > race_laps:
				continue
			var first: Dictionary = first_by_lap.get(lap, {})
			if first.is_empty() or crossings[lap] < first.time or (crossings[lap] == first.time and entry.order < first.order):
				first_by_lap[lap] = {"car": entry.car, "time": crossings[lap], "order": entry.order}

	var led_by_car: Dictionary = {}
	for first in first_by_lap.values():
		led_by_car[first.car] = led_by_car.get(first.car, 0) + 1

	var rows: Array[Dictionary] = []
	var most_laps_led := 0
	var leaders: Array[String] = []
	for entry in standings:
		var led := int(led_by_car.get(entry.car, 0))
		if led > most_laps_led:
			most_laps_led = led
			leaders.clear()
		if led > 0 and led == most_laps_led:
			leaders.append(entry.name)
		var status := "Running at flag"
		if entry.has("checkered_time") or entry.laps >= race_laps:
			status = "Finished"
		elif entry.get("retired", false):
			var reason := str(entry.get("retirement_reason", ""))
			status = "Retired" if reason.is_empty() else "Retired — " + reason
		elif entry.car.player_state.cooling_down:
			status = "Returned to pits"
		rows.append({"name": entry.name, "grid": entry.order + 1, "laps": entry.laps,
			"best": entry.best, "led": led, "status": status, "player": entry.car.human_controlled})
	return {"rows": rows, "most_laps_led": most_laps_led, "leaders": leaders}
