extends Node
## Sparse, flushed samples survive a forced exit. No growing in-memory history.
const INTERVAL_MS := 5000
const FRAME_RATE_WINDOW_MS := 1000
const SLOW_FRAME_RATE := 20.0
const RECOVERY_FRAME_RATE := 30.0
var practice: Node
var diagnostics_directory := "user://telemetry"
var diagnostics_path := ""
var file: FileAccess
var next_sample_ms := 0
var started_ms := 0
var open_attempted := false
var frame_window_started_ms := -1
var frame_window_count := 0
var first_slow_window_ms := -1
var slowdown_started_ms := -1

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not is_instance_valid(practice) or practice.session == null:
		return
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
		_write({
			"event": "start",
			"track": practice.track_session_file,
			"seed": practice.active_seed,
			"session_mode": practice.session_mode,
			"ai_cars": practice.ai_cars.size(),
			"pid": OS.get_process_id(),
			"engine": Engine.get_version_info().string,
			"display_server": DisplayServer.get_name(),
			"renderer": RenderingServer.get_current_rendering_method(),
			"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
			"note": "Engine allocation bytes are not process RAM. GPU counters are backend estimates, not total driver VRAM; zero may mean unavailable. Samples use wall time, including pauses and formation.",
		})
	if file == null:
		return
	if DisplayServer.get_name() != "headless":
		_record_process_frame(now)
	if now >= next_sample_ms:
		next_sample_ms = now + INTERVAL_MS
		_write(sample(now))

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		frame_window_started_ms = -1
		frame_window_count = 0
		first_slow_window_ms = -1

func _record_process_frame(now_ms: int) -> void:
	if frame_window_started_ms < 0:
		frame_window_started_ms = now_ms
		return
	frame_window_count += 1
	var duration_ms := now_ms - frame_window_started_ms
	if duration_ms < FRAME_RATE_WINDOW_MS:
		return

	var process_fps := frame_window_count * 1000.0 / duration_ms
	var window_started_ms := frame_window_started_ms
	frame_window_started_ms = now_ms
	frame_window_count = 0
	if process_fps <= SLOW_FRAME_RATE:
		if first_slow_window_ms < 0:
			first_slow_window_ms = window_started_ms
		elif slowdown_started_ms < 0:
			slowdown_started_ms = first_slow_window_ms
			_write_slowdown("slowdown_started", now_ms, process_fps)
	else:
		first_slow_window_ms = -1
		if slowdown_started_ms >= 0 and process_fps >= RECOVERY_FRAME_RATE:
			_write_slowdown("slowdown_recovered", now_ms, process_fps)
			slowdown_started_ms = -1

func _write_slowdown(event: String, now_ms: int, process_fps: float) -> void:
	var record := sample(now_ms)
	record.event = event
	record.process_fps = process_fps
	record.slowdown_started_elapsed_s = (slowdown_started_ms - started_ms) / 1000.0
	_write(record)

func sample(now_ms: int) -> Dictionary:
	return {
		"event": "sample",
		"elapsed_s": (now_ms - started_ms) / 1000.0,
		"utc": Time.get_datetime_string_from_system(true),
		"session_status": int(practice.session.status),
		"physics_frames": Engine.get_physics_frames(),
		"rendered_frames": Engine.get_frames_drawn(),
		"fps": Engine.get_frames_per_second(),
		"physics_monitor_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"process_monitor_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"window_focused": DisplayServer.window_is_focused(),
		"window_mode": DisplayServer.window_get_mode(),
		"window_size": str(DisplayServer.window_get_size()),
		"vsync_mode": DisplayServer.window_get_vsync_mode(),
		"engine_allocated_bytes": OS.get_static_memory_usage(),
		"engine_peak_bytes": OS.get_static_memory_peak_usage(),
		"system_memory": OS.get_memory_info(),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"video_bytes": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"texture_bytes": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"buffer_bytes": int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
	}

func _write(record: Dictionary) -> void:
	file.store_line(JSON.stringify(record))
	file.flush()

func _exit_tree() -> void:
	if file != null:
		_write({"event":"normal_exit","elapsed_s":(Time.get_ticks_msec()-started_ms)/1000.0})
		file.close()
		file = null
