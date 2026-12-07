extends SceneTree
## Inspect the Turn 3 approach from the in-game cockpit and above the bank.

const LAP := 4023.36
var _road: Array = []

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var race := "--practice" not in OS.get_cmdline_user_args()
	root.set_meta("roster_selection",{"track_id":"indianapolis","session_mode":"race" if race else "practice","seed":20010527})
	var preview = load("res://game/main/main.tscn").instantiate()
	preview.ai_enabled = false
	preview.player_telemetry_enabled = false
	root.add_child(preview)
	var track: Node3D = preview.get_node("MileOval")
	var spectators := track.get_node_or_null("InfieldSpectators")
	assert((spectators != null) == race,"The bank dressing should appear on race day")
	var bank: MeshInstance3D = track.get_node("InfieldSpectatorBank")
	var grass: ShaderMaterial = bank.get_active_material(0)
	assert(grass.get_shader_parameter("show_worn_paths"),"Missing bank footpaths")
	var path_mask: Texture2D = grass.get_shader_parameter("worn_paths")
	assert(path_mask != null and path_mask.get_width() > 0)
	if race:
		_check_groups(spectators,24)
	for name in ["FirstTurnMound","SecondTurnMound"]:
		var mound := track.get_node(name) as MeshInstance3D
		assert(mound.mesh.get_aabb().size.y > 2.0)
		var groups := track.get_node_or_null(name+"Spectators")
		assert((groups != null) == race,"Unexpected crowd state at "+name)
		if race:
			_check_groups(groups,7)
	var terrace := track.get_node("Grandstands/FirstTurnTerrace")
	assert(terrace.find_children("RaceCrowd*","MultiMeshInstance3D",false,false).is_empty() != race)
	var fence := track.get_node("CatchFence/TurnFourInfieldFence")
	assert(fence.get_child_count() == 2)
	assert(fence.find_children("*","CollisionObject3D",true,false).is_empty())
	print("INDIANAPOLIS BANK: ",spectators.get_child_count() if race else 0," groups; scenery only")
	if DisplayServer.get_name() == "headless":
		preview.free()
		quit()
		return

	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in data.strips:
		if strip.name == "RacingSurface":
			_road = strip.rows
			break
	preview.process_mode = Node.PROCESS_MODE_DISABLED
	preview.get_node("HUD").hide()
	preview.get_node("PitMonitor").hardware.hide()
	for layer in preview.player.find_children("*","CanvasLayer",true,false):
		layer.hide()
	root.msaa_3d = Viewport.MSAA_4X
	if "--turns" in OS.get_cmdline_user_args():
		await _capture_turns(track)
		preview.free()
		quit()
		return

	var station := 2146.0
	var forward := (_lane_point(station+2)-_lane_point(station)).normalized()
	preview.player.global_transform = track.global_transform*Transform3D(
		Basis.looking_at(forward),_lane_point(station)+Vector3.UP*.025)
	preview.player.reset_dynamics()
	preview.player.get_node("Cockpit").dashboard.refresh()
	var cockpit: Camera3D = preview.driver_eye
	cockpit.make_current()
	# A brief glance inward keeps the approach and the first groups in view.
	cockpit.rotation_degrees = Vector3(-2,20,0)
	var suffix := "" if race else "_practice"
	await _save_view("cockpit"+suffix)

	var center := _point(2252, -1)
	var inward := (center-_point(2252,0)).slide(Vector3.UP).normalized()
	var target := center+inward*42.0+Vector3.UP*2.0
	var overhead := Camera3D.new()
	overhead.fov = 58.0
	root.add_child(overhead)
	overhead.position = track.to_global(target-inward*61.0+Vector3.UP*60.0)
	overhead.look_at(track.to_global(target))
	overhead.make_current()
	await _save_view("overhead"+suffix)
	preview.free()
	quit()

func _check_groups(groups: Node3D, count: int) -> void:
	assert(groups.get_child_count() == count,"Missing groups at "+str(groups.name))
	assert(groups.find_children("*","CollisionObject3D",true,false).is_empty())
	for group: MeshInstance3D in groups.get_children():
		assert(group.mesh.get_aabb().has_volume())

func _capture_turns(track: Node3D) -> void:
	var camera := Camera3D.new()
	camera.near = .75
	camera.fov = 58.0
	root.add_child(camera)
	camera.make_current()
	var suffix := "" if "--practice" not in OS.get_cmdline_user_args() else "_practice"
	# The north end needs wider framing to show the Turn 3 bank and Turn 4 fence.
	for view in [[1,550.0,98.0,115.0],[2,1065.0,78.0,96.0],
			[3,2460.0,126.0,142.0],[4,3120.0,128.0,164.0]]:
		var station: float = view[1]
		var inner := _point(station,-1)
		var inward := (inner-_point(station,0)).slide(Vector3.UP).normalized()
		var focus := inner+inward*(42.0 if view[0] != 4 else 31.0)
		camera.position = track.to_global(focus-inward*float(view[2])+Vector3.UP*float(view[3]))
		camera.look_at(track.to_global(focus))
		await _save_view("turn_"+str(view[0])+suffix)
	camera.queue_free()

func _save_view(view: String) -> void:
	for frame in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://tmp/indianapolis_spectator_bank_"+view+".png"
	assert(root.get_texture().get_image().save_png(path) == OK,"Could not save "+path)
	print("Saved ",path)

func _lane_point(station: float) -> Vector3:
	return _point(station,-1).lerp(_point(station,0),.38)

func _point(station: float, column: int) -> Vector3:
	var at := station/LAP*(_road.size()-1)
	var i := floori(at)
	var a: Array = _road[i][column]
	var b: Array = _road[i+1][column]
	return Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),at-i)
