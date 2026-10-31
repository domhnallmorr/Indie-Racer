extends SceneTree
const Clock = preload("res://game/ai/update_clock.gd")
var failures: Array[String] = []

class CarProbe extends Node3D:
	var human_controlled := false

class TrafficProbe extends RefCounted:
	var calls := 0
	var nearby := []
	var own := Vector2.ZERO
	func update(_driver, _delta: float) -> void: calls += 1

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _initialize() -> void:
	for engine_hz in [60,120,240]:
		Engine.physics_ticks_per_second = engine_hz
		for phase in range(8):
			var car := CarProbe.new()
			var driver = load("res://tools/fixtures/ai_update_rate_probe.gd").new()
			driver.car = car
			driver.mode = driver.Mode.RACING
			driver.planning_full_rate_safety = true # Exercise the optional legacy guards.
			driver.racecraft = TrafficProbe.new()
			driver.speed_plan_hz = 15
			driver.steering_plan_hz = 30
			driver.traffic_phase = phase
			for tick in range(engine_hz): driver._physics_process(1.0/engine_hz)
			var start: int = driver.simulation_tick
			driver.speed_calls = 0
			driver.steering_calls = 0
			driver.racecraft.calls = 0
			for tick in range(engine_hz*2): driver._physics_process(1.0/engine_hz)
			check(driver.simulation_tick-start == Clock.physics_hz()*2,"AI update cap at engine "+str(engine_hz))
			check(is_equal_approx(driver.simulated_seconds+driver.update_clock.pending,3.0),"AI elapsed time preserved")
			check(driver.speed_calls == 30 and driver.steering_calls == 60 and driver.racecraft.calls == 30,"No starved planning/traffic phase "+str(phase))
			driver.racecraft.nearby.assign([{"gap":10.0,"lateral":0.0}])
			driver.speed_calls = 0
			for tick in range(engine_hz): driver._physics_process(1.0/engine_hz)
			check(driver.speed_calls == Clock.physics_hz(),"Close-car override cannot exceed AI rate")
			driver.planning_full_rate_safety = false
			driver.speed_calls = 0
			for tick in range(engine_hz): driver._physics_process(1.0/engine_hz)
			check(driver.speed_calls == 15,"Strict experiment keeps requested planning rate near traffic")
			driver.planning_full_rate_safety = true
			driver.mode = driver.Mode.PIT_EXIT
			driver.speed_calls = 0
			for tick in range(engine_hz): driver._physics_process(1.0/engine_hz)
			check(driver.speed_calls == Clock.physics_hz(),"Pit planning cannot exceed AI rate")
			driver.planning_full_rate_safety = false
			driver.speed_calls = 0
			for tick in range(engine_hz): driver._physics_process(1.0/engine_hz)
			check(driver.speed_calls == 15,"Strict experiment keeps requested planning rate in pits")
			driver.planning_full_rate_safety = true
			car.human_controlled = true
			start = driver.simulation_tick
			for tick in range(engine_hz): driver._physics_process(1.0/engine_hz)
			check(driver.simulation_tick-start == engine_hz,"Player pilot retains engine rate")
			driver.free()
			car.free()
	# The same clock caps AI render-side updates while preserving elapsed time.
	for render_hz in [60,120,144,240]:
		var clock = Clock.new()
		var calls := 0
		var elapsed := 0.0
		for frame in range(render_hz*3):
			var dt: float = clock.advance(1.0/render_hz)
			if dt > 0.0:
				calls += 1
				elapsed += dt
		check(calls == mini(render_hz,Clock.rate_hz)*3,"AI render work capped at "+str(render_hz)+" FPS")
		check(is_equal_approx(elapsed+clock.pending,3.0),"Render elapsed time preserved")
	for failure in failures: push_error(failure)
	print("AI UPDATE RATE ","PASSED" if failures.is_empty() else "FAILED",": cap, elapsed time, all planning phases, close traffic, pits, player and render work")
	quit(0 if failures.is_empty() else 1)
