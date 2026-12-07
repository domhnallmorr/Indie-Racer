extends RefCounted
## Owns one recording's files. The game thread only hands over snapshots.

# Two minutes at 120 Hz, so a prolonged storage failure cannot grow memory indefinitely.
const MAX_QUEUED_ROWS := 14400
const FLUSH_INTERVAL_USEC := 1000000

var _thread := Thread.new()
var _mutex := Mutex.new()
var _wake := Semaphore.new()
var _rows: Array[Array] = []
var _closing := false
var _dropped_rows := 0
var _peak_write_usec := 0
var _peak_flush_usec := 0
var _peak_queued_rows := 0

func start(path: String, header: PackedStringArray, metadata: String) -> Error:
	return _thread.start(_write_recording.bind(path,header,metadata))

func is_running() -> bool:
	return _thread.is_alive()

func enqueue(row: Array) -> void:
	_mutex.lock()
	var wake_writer := _rows.is_empty()
	if _rows.size() < MAX_QUEUED_ROWS:
		_rows.append(row)
		_peak_queued_rows = maxi(_peak_queued_rows,_rows.size())
	else:
		_dropped_rows += 1
	_mutex.unlock()
	if wake_writer:
		_wake.post()

func finish() -> void:
	_mutex.lock()
	_closing = true
	_mutex.unlock()
	_wake.post()

func join() -> void:
	_thread.wait_to_finish()

func take_frame_stats() -> Vector3i:
	_mutex.lock()
	var stats := Vector3i(_peak_write_usec,_peak_flush_usec,_peak_queued_rows)
	_peak_write_usec = 0
	_peak_flush_usec = 0
	_peak_queued_rows = _rows.size()
	_mutex.unlock()
	return stats

func _write_recording(path: String, header: PackedStringArray, metadata: String) -> void:
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		push_error("Could not create player telemetry directory: "+error_string(error))
		return
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		push_error("Could not open player telemetry: "+error_string(FileAccess.get_open_error()))
		return
	if not file.store_csv_line(header):
		push_error("Could not write player telemetry header: "+path)
		return
	var config := FileAccess.open(path.get_basename()+".cfg",FileAccess.WRITE)
	if config == null or not config.store_string(metadata):
		push_warning("Could not write player telemetry metadata: "+path.get_basename()+".cfg")
	if config != null:
		config.close()
	print("Telemetry recording: ",path)

	var next_flush := Time.get_ticks_usec()+FLUSH_INTERVAL_USEC
	while true:
		_wake.wait()
		_mutex.lock()
		var rows := _rows
		_rows = []
		var closing := _closing
		var dropped := _dropped_rows
		_dropped_rows = 0
		_mutex.unlock()
		if dropped > 0:
			push_warning("Player telemetry storage fell behind. Dropped %d rows." % dropped)

		var peak_write_usec := 0
		for row in rows:
			var started := Time.get_ticks_usec()
			if not file.store_csv_line(PackedStringArray(row)):
				push_error("Player telemetry write failed: "+path)
				return
			peak_write_usec = maxi(peak_write_usec,Time.get_ticks_usec()-started)
		var flush_usec := 0
		var now := Time.get_ticks_usec()
		if closing or now >= next_flush:
			file.flush()
			flush_usec = Time.get_ticks_usec()-now
			next_flush = now+FLUSH_INTERVAL_USEC
		_mutex.lock()
		_peak_write_usec = maxi(_peak_write_usec,peak_write_usec)
		_peak_flush_usec = maxi(_peak_flush_usec,flush_usec)
		_mutex.unlock()
		if closing:
			file.close()
			print("Telemetry saved: ",path)
			return
