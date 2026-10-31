extends SceneTree
## Fixed 32-car corner pack with fully populated histories; no rendering noise.
const Tow = preload("res://game/vehicle/slipstream.gd")
class State extends RefCounted:
	var is_in_pit_lane := false
	var is_in_pit_speed_zone := false
class Car extends Node3D:
	var physics_ready := true
	var slipstream_enabled := true
	var collision_layer := 2
	var player_state := State.new()
	var track: Node3D
	func slipstream_forward_speed() -> float: return 100.0
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var track := Node3D.new()
	root.add_child(track)
	var cars: Array = []
	for i in range(32):
		var car := Car.new()
		track.add_child(car)
		car.track = track
		car.add_to_group(Tow.GROUP)
		cars.append(car)
		for metre in range(-100,1):
			var angle := (i*12.0+metre)/220.0
			car.global_transform = Transform3D(Basis.looking_at(Vector3(-sin(angle),0,cos(angle)),Vector3.UP),Vector3(220*cos(angle),0,220*sin(angle)))
			Tow.DirtyAirWake.record(car)
	# Warm runtime bindings and buffers before sampling repeated field batches.
	for car in cars:
		Tow.sample(car)
		Tow.sample(car,true)
	var result := {"cars":32,"layout":"12 m spacing on radius 220 m corner; full real trajectory histories","repeats":100,"unit":"milliseconds per complete field batch"}
	for operation in ["record","tow","dirty"]:
		var samples: Array[float] = []
		var checksum := 0.0
		for repeat in range(100):
			var start := Time.get_ticks_usec()
			for car in cars:
				if operation=="record": Tow.DirtyAirWake.record(car)
				else: checksum += Tow.sample(car,operation=="dirty")
			samples.append((Time.get_ticks_usec()-start)/1000.0)
		samples.sort()
		result[operation] = {"median_ms":samples[50],"p95_ms":samples[95],"checksum":checksum}
	var output := "res://builds/dirty_air_optimisation/wake_cpu.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"  "))
	print("DIRTY WAKE CPU ",JSON.stringify(result))
	track.free()
	quit()
