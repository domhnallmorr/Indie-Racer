extends SceneTree
const Smoothing = preload("res://game/render/ai_motion_smoothing.gd")
const Clock = preload("res://game/ai/update_clock.gd")
var failures: Array[String] = []

class CarProbe extends Node3D:
	var human_controlled := false
	var player_state := {"cooling_down": false}
	var speed_mps := 90.0

class DriverProbe extends "res://game/ai/oval_driver.gd":
	func _drive_step(delta: float) -> void:
		car.position.x += car.speed_mps*delta

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _initialize() -> void:
	call_deferred("validate")

func validate() -> void:
	Engine.physics_ticks_per_second = 120
	for render_hz in [30,60,90,120,144,240]:
		var car := CarProbe.new()
		var visual := Node3D.new()
		visual.name = "Visual"
		visual.transform = Transform3D(Basis(Vector3.FORWARD,.1),Vector3(0,.05,0))
		car.add_child(visual)
		var mesh := Node3D.new()
		mesh.position = Vector3(1,2,3)
		visual.add_child(mesh)
		root.add_child(car)
		var driver := DriverProbe.new()
		driver.car = car
		car.add_child(driver)
		driver.set_physics_process(false)
		var smoothing := Smoothing.new()
		car.add_child(smoothing)
		smoothing.configure(car,driver)
		smoothing.set_process(false)
		driver.visual_smoothing = smoothing
		var original_visual := visual.transform
		var ticks := 0
		var max_relative_error := 0.0
		for frame in range(1,render_hz*2+1):
			var target_tick := int(floor(float(frame)*120.0/render_hz+1e-8))
			while ticks < target_tick:
				driver._physics_process(1.0/120.0)
				ticks += 1
			var body_before := car.transform
			smoothing._process(1.0/render_hz)
			check(car.transform == body_before and visual.transform == original_visual,"Rendering changed physics/grounding pose")
			if ticks < 120/Clock.physics_hz(): continue # Need one actual AI movement sample.
			var expected := Transform3D(Basis.IDENTITY,Vector3(90.0*ticks/120.0,0,0))*original_visual
			max_relative_error = maxf(max_relative_error,mesh.global_position.distance_to(expected*mesh.position))
		check(max_relative_error < .001,"Camera-relative motion at "+str(render_hz)+" FPS: "+str(max_relative_error))
		check(driver.simulation_tick == Clock.physics_hz()*2 and is_equal_approx(driver.simulated_seconds,2.0),"Simulation retains selected AI rate")
		check(is_equal_approx(car.position.x,180.0),"Simulation distance changed")
		# Turning prediction follows the shortest arc, including across +/- PI.
		smoothing.previous = Transform3D(Basis(Vector3.UP,PI-.01),Vector3.ZERO)
		smoothing.current = Transform3D(Basis(Vector3.UP,PI+.01),Vector3(1.5,0,0))
		smoothing.valid_motion = true
		smoothing.step_seconds = 1.0/60.0
		var turning := smoothing.presented_pose(1.0/120.0)
		check(turning.basis.is_equal_approx(Basis(Vector3.UP,PI+.02)),"Heading prediction at wrap")
		check(smoothing.presented_pose(10.0).origin.is_equal_approx(Vector3(3,0,0)),"Prediction must be bounded")
		# A teleport between simulation and rendering snaps immediately.
		car.position = Vector3(500,0,0)
		smoothing._process(0.0)
		check(smoothing.presentation.transform.is_equal_approx(Transform3D.IDENTITY),"Teleport offset was retained")
		smoothing.begin_step()
		car.position.x += 100.0
		smoothing.end_step(1.0/60.0)
		check(not smoothing.valid_motion,"In-step recovery was extrapolated")
		# A stopped car and a reset have no residual motion.
		car.speed_mps = 0.0
		smoothing.reset()
		smoothing.begin_step()
		smoothing.end_step(1.0/60.0)
		check(smoothing.presented_pose(.01).is_equal_approx(car.global_transform),"Stopped car drifts")
		car.free()
	for failure in failures.slice(0,20): push_error(failure)
	print("AI MOTION SMOOTHING ","PASSED" if failures.is_empty() else "FAILED",": 30-240 FPS, ",Clock.physics_hz()," Hz simulation, camera-relative motion, grounding, turns, resets and bounded prediction")
	quit(0 if failures.is_empty() else 1)
