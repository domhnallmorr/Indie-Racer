extends SceneTree
const Tow = preload("res://game/vehicle/slipstream.gd")
const Wake = preload("res://game/vehicle/dirty_air_wake.gd")
const NativeAi = preload("res://game/ai/native_ai.gd")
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
var failures: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func pose(distance: float, radius := 220.0) -> Transform3D:
	var angle := distance/radius
	var forward := Vector3(-sin(angle),0,cos(angle))
	return Transform3D(Basis.looking_at(forward,Vector3.UP),Vector3(radius*cos(angle),0,radius*sin(angle)))
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var track := Node3D.new()
	root.add_child(track)
	var leader := Car.new()
	var follower := Car.new()
	for car in [leader,follower]:
		track.add_child(car)
		car.track = track
		car.add_to_group(Tow.GROUP)
	for metre in range(-200,1):
		leader.global_transform = pose(metre)
		Wake.record(leader)
	check(Wake.sample_count(leader) <= 64,"History remains bounded")
	for gap in [20.0,40.0,60.0]:
		follower.global_transform = pose(-gap)
		var original_tow: float = Tow.strength(follower.global_transform,100,leader.global_transform,100)
		var curved: float = Tow.sample(follower,true)
		var expected := 1.0-smoothstep(10,75,gap)
		check(absf(curved-expected)<.01,"Curved dirty wake retains expected strength at "+str(gap))
		check(Tow.sample(follower)==original_tow,"Tow remains identical to original straight-plume calculation")
		follower.position += follower.global_basis.x*5
		check(Tow.sample(follower,true)<.00001,"Alternate groove leaves curved dirty wake")
	follower.global_transform = pose(10)
	check(Tow.sample(follower,true)==0,"No curved dirty air ahead of source")
	follower.global_transform = pose(-40)
	follower.rotate_y(PI)
	check(Tow.sample(follower,true)==0,"Oncoming cars excluded")
	follower.global_transform = pose(-40)
	follower.position.y += 4
	check(Tow.sample(follower,true)==0,"Separate level excluded")
	# Straight trajectory reproduces the original dirty-air calculation.
	Wake.reset(leader)
	for metre in range(100,-1,-1):
		leader.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,0,metre))
		Wake.record(leader)
	follower.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,0,40))
	check(absf(Tow.sample(follower,true)-Tow.strength(follower.global_transform,100,leader.global_transform,100,true))<.000001,"Straight dirty-air strength preserved")
	leader.position.x += 100
	Wake.record(leader)
	check(Wake.sample_count(leader)==1,"Teleport clears trail")
	Wake.reset(leader)
	check(not leader.has_meta(Wake.HISTORY),"Explicit reset clears source history")
	check(NativeAi.failures==0,"Native wake strength agrees with reference")
	for failure in failures: push_error(failure)
	print("DIRTY AIR PATH ","PASSED" if failures.is_empty() else "FAILED"," ",NativeAi.report())
	track.free()
	quit(0 if failures.is_empty() else 1)
