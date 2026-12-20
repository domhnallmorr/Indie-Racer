extends SceneTree

func _initialize() -> void:
	var checked := 0
	for track in DirAccess.get_directories_at("res://content/tracks"):
		var path := "res://content/tracks/%s/session.json" % track
		if not FileAccess.file_exists(path):
			continue
		var data := preload("res://game/race/track_session_data.gd").new()
		if data.load_config(path) != OK:
			push_error(path)
			quit(1)
			return
		var player := data.pit_box_transform()
		var count := data.pit_boxes.size()
		var used := [data.player_pit_index]
		for i in range(count):
			if data.ai_pit_index(i, true) != i:
				push_error(track + " spectator assignment")
				quit(1)
				return
			if i == count - 1:
				break
			var slot := data.ai_pit_index(i, false)
			var other := data.pit_box_transform(slot)
			if slot in used or (other.origin - player.origin).dot(player.basis.z) <= 0.0:
				push_error(track + " duplicate or downstream AI stall " + str(slot))
				quit(1)
				return
			used.append(slot)
		print(track, " player stall ", data.player_pit_index + 1, "/", count)
		checked += 1
	quit(0 if checked > 0 else 1)
