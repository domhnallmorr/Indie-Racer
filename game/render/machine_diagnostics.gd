extends Node
## One independent Windows recorder per game process, including release exports.
const RECORDER := "res://tools/start_game_diagnostics.ps1"
var recorder_pid := -1

func _ready() -> void:
	if OS.get_name() != "Windows":
		return
	if "--chassis-showroom" in OS.get_cmdline_user_args():
		return
	# Automated headless tools should not start background machine recorders.
	if DisplayServer.get_name() == "headless" and not "--test-machine-diagnostics" in OS.get_cmdline_user_args():
		return
	var directory := "user://telemetry"
	if "--test-machine-diagnostics" in OS.get_cmdline_user_args():
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--test-machine-diagnostics-output="):
				directory = argument.trim_prefix("--test-machine-diagnostics-output=")
	start_recorder(directory)

func start_recorder(directory := "user://telemetry") -> void:
	if recorder_pid > 0:
		return
	var source := FileAccess.get_file_as_string(RECORDER)
	if source.is_empty():
		push_warning("Machine diagnostics recorder is missing")
		return
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_warning("Could not create machine diagnostics directory")
		return
	# PowerShell needs a real file outside the PCK. Versioned filenames prevent
	# a second game instance from overwriting a script while it is starting.
	var path := directory+"/machine_recorder_"+source.sha256_text().substr(0,16)+".ps1"
	if not FileAccess.file_exists(path):
		var file := FileAccess.open(path,FileAccess.WRITE)
		if file == null:
			push_warning("Could not extract machine diagnostics recorder")
			return
		file.store_string(source)
		file.close()
	var arguments := PackedStringArray(["-NoProfile","-NonInteractive","-WindowStyle","Hidden","-ExecutionPolicy","Bypass","-File",ProjectSettings.globalize_path(path),"-AttachProcessId",str(OS.get_process_id()),"-OutputDirectory",ProjectSettings.globalize_path(directory)])
	recorder_pid = OS.create_process("powershell.exe",arguments,false)
	if recorder_pid <= 0:
		push_warning("Could not start machine diagnostics recorder")
	else:
		print("Automatic machine diagnostics started for PID ",OS.get_process_id())
	# Deliberately do not stop the child on shutdown: it records 30 seconds
	# after game exit, including desktop sluggishness and forced game exits.
