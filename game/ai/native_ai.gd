@static_unload
extends RefCounted
## Required Rust calculations; controllers retain live state and update order.
## GDScript reference formulas are loaded only for explicit verification.
static var initialized := false
static var verification_reference: Script
static var verify := false
static var slipstream_kernel: RefCounted
static var speed_checks := 0
static var slipstream_checks := 0
static var max_speed_error := 0.0
static var max_slipstream_error := 0.0
static var failures := 0
static var attack_forecast_checks := 0
static var max_attack_forecast_error := 0.0
static var dirty_air_path_checks := 0
static var max_dirty_air_path_error := 0.0

static func initialize() -> void:
	if initialized: return
	initialized = true
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--ai-kernels=") and arg != "--ai-kernels=rust":
			push_error("Rust is the production AI backend. Use --verify-ai-kernels for GDScript reference checks.")
			failures += 1
			Engine.get_main_loop().quit(1)
			return
	verify = "--verify-ai-kernels" in args
	if not ClassDB.class_exists("IndyAiKernels"):
		var error := GDExtensionManager.load_extension("res://game/ai/native/indy_ai.gdextension")
		if error != GDExtensionManager.LOAD_STATUS_OK and error != GDExtensionManager.LOAD_STATUS_ALREADY_LOADED:
			push_error("Rust AI kernels could not load. Build with tools/build_rust_ai.ps1 before opening the project.")
			failures += 1
			Engine.get_main_loop().quit(1)
			return
	if not ClassDB.class_exists("IndyDirtyAirTrail"):
		push_error("Rust dirty-air trail is missing. Close Godot, run tools/build_rust_ai.ps1, then reopen the project.")
		failures += 1
		Engine.get_main_loop().quit(1)
		return
	slipstream_kernel = ClassDB.instantiate("IndyAiKernels")
	if verify:
		verification_reference = load("res://tools/fixtures/gdscript_ai_reference.gd")
	print("AI KERNELS rust verification=",verify)

static func create_speed_profile() -> RefCounted:
	initialize()
	return ClassDB.instantiate("IndySpeedProfile") if slipstream_kernel != null else null

static func check_speed(actual: float, expected: float) -> void:
	speed_checks += 1
	var error := absf(actual-expected)
	max_speed_error = maxf(max_speed_error,error)
	if not is_finite(actual) or error > 1e-8:
		failures += 1
		if failures <= 5: push_error("Rust speed preview differs: "+str(actual)+" vs "+str(expected))

static func check_slipstream(actual: float, expected: float) -> void:
	slipstream_checks += 1
	var error := absf(actual-expected)
	max_slipstream_error = maxf(max_slipstream_error,error)
	if not is_finite(actual) or error > 1e-7:
		failures += 1
		if failures <= 5: push_error("Rust slipstream differs: "+str(actual)+" vs "+str(expected))

static func check_attack_forecast(actual: Dictionary, expected: Dictionary) -> void:
	attack_forecast_checks += 1
	var error := maxf(absf(actual.gain_m-expected.gain_m),absf(actual.closing_mps-expected.closing_mps))
	max_attack_forecast_error = maxf(max_attack_forecast_error,error)
	if actual.viable != expected.viable or actual.seconds != expected.seconds or error > .0001:
		failures += 1
		if failures <= 5: push_error("Native attack forecast differs: "+str(actual)+" vs "+str(expected))

static func report() -> Dictionary:
	return {"mode":"rust","verify":verify,"speed_checks":speed_checks,"slipstream_checks":slipstream_checks,"max_speed_error_mps":max_speed_error,"max_slipstream_error":max_slipstream_error,"attack_forecast_checks":attack_forecast_checks,"max_attack_forecast_error":max_attack_forecast_error,"dirty_air_path_checks":dirty_air_path_checks,"max_dirty_air_path_error":max_dirty_air_path_error,"failures":failures}

static func check_dirty_air_path(actual: Transform3D, expected: Transform3D) -> void:
	dirty_air_path_checks += 1
	var error := maxf(actual.origin.distance_to(expected.origin),maxf(actual.basis.x.distance_to(expected.basis.x),maxf(actual.basis.y.distance_to(expected.basis.y),actual.basis.z.distance_to(expected.basis.z))))
	max_dirty_air_path_error = maxf(max_dirty_air_path_error,error)
	if not actual.is_finite() or error > .00001:
		failures += 1
		if failures <= 5: push_error("Native dirty-air path differs: "+str(error))
