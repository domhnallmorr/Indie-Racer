extends SceneTree

class SessionStub extends RefCounted:
	var status := 0

class PracticeStub extends Node:
	var session := SessionStub.new()
	var track_session_file := "test_track"
	var active_seed := 42
	var session_mode := "race"
	var ai_cars := []

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	var practice := PracticeStub.new()
	root.add_child(practice)
	var logger := preload("res://game/render/resource_diagnostics.gd").new()
	logger.practice = practice
	logger.diagnostics_directory = "res://tmp/resource_diagnostics_test_"+str(Time.get_ticks_usec())
	practice.add_child(logger)
	logger.set_process(false)
	logger._process(0.0)
	var path := logger.diagnostics_path
	var records := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	assert(records.size() == 2, "Metadata and first sample must be readable before shutdown")
	var context: Dictionary = JSON.parse_string(records[0])
	var sample: Dictionary = JSON.parse_string(records[1])
	assert(context.track == "test_track" and context.seed == 42 and context.session_mode == "race")
	assert(sample.event == "sample" and sample.session_status == 0)
	assert(sample.has("system_memory") and sample.has("texture_bytes") and sample.has("engine_allocated_bytes"))
	logger._process(0.0)
	assert(FileAccess.get_file_as_string(path).strip_edges().split("\n").size() == 2, "Throttle writes between wall-clock samples")
	practice.session.status = 2
	logger.next_sample_ms = 0
	logger._process(0.0)
	records = FileAccess.get_file_as_string(path).strip_edges().split("\n")
	assert(records.size() == 3)
	assert(JSON.parse_string(records[-1]).session_status == 2, "Record formation, running and inactive states")
	practice.free()
	records = FileAccess.get_file_as_string(path).strip_edges().split("\n")
	assert(records.size() == 4 and JSON.parse_string(records[-1]).event == "normal_exit")
	print("RESOURCE DIAGNOSTICS PASSED: flushed live samples, context, wall-clock throttling, session state and clean shutdown.")
	quit()
