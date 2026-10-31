extends Node
## Sparse, flushed samples survive a forced exit. No growing in-memory history.
const INTERVAL_MS := 5000
var practice: Node
var diagnostics_directory := "user://telemetry"
var diagnostics_path := ""
var file: FileAccess
var next_sample_ms := 0
var started_ms := 0
var open_attempted := false

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < next_sample_ms or not is_instance_valid(practice) or practice.session == null:
		return
	next_sample_ms = now+INTERVAL_MS
	if not open_attempted:
		open_attempted = true
		started_ms = now
		if DirAccess.make_dir_recursive_absolute(diagnostics_directory) != OK:
			return
		diagnostics_path = diagnostics_directory+"/resources_"+Time.get_datetime_string_from_system().replace(":","-")+"_"+str(OS.get_process_id())+"_"+str(now)+".jsonl"
		file = FileAccess.open(diagnostics_path,FileAccess.WRITE)
		if file == null:
			push_warning("Could not save resource diagnostics")
			return
		print("Resource diagnostics: ",ProjectSettings.globalize_path(diagnostics_path))
		_write({"event":"start","track":practice.track_session_file,"seed":practice.active_seed,"session_mode":practice.session_mode,"ai_cars":practice.ai_cars.size(),"pid":OS.get_process_id(),"engine":Engine.get_version_info().string,"display_server":DisplayServer.get_name(),"renderer":ProjectSettings.get_setting("rendering/renderer/rendering_method"),"note":"Engine allocation bytes are not process RAM. GPU counters are backend estimates, not total driver VRAM; zero may mean unavailable. Samples use wall time, including pauses and formation."})
	if file != null:
		_write(sample(now))

func sample(now_ms: int) -> Dictionary:
	return {"event":"sample","elapsed_s":(now_ms-started_ms)/1000.0,"utc":Time.get_datetime_string_from_system(true),"session_status":int(practice.session.status),"physics_frames":Engine.get_physics_frames(),"rendered_frames":Engine.get_frames_drawn(),"fps":Engine.get_frames_per_second(),"engine_allocated_bytes":OS.get_static_memory_usage(),"engine_peak_bytes":OS.get_static_memory_peak_usage(),"system_memory":OS.get_memory_info(),"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"orphan_nodes":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"texture_bytes":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"buffer_bytes":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}

func _write(record: Dictionary) -> void:
	file.store_line(JSON.stringify(record))
	file.flush()

func _exit_tree() -> void:
	if file != null:
		_write({"event":"normal_exit","elapsed_s":(Time.get_ticks_msec()-started_ms)/1000.0})
		file.close()
		file = null
