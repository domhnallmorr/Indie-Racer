extends SceneTree
const Adapter = preload("res://game/ai/line_profile_adapter.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func square(size: float, height: float = 0.0) -> PackedVector3Array:
	return PackedVector3Array([Vector3(0,height,0),Vector3(size,height,0),Vector3(size,height,size),Vector3(0,height,size)])

func numbers(values: Array) -> PackedFloat64Array:
	return PackedFloat64Array(values)

func validate() -> void:
	var adapter = Adapter.new()
	var speeds := numbers([10,10,10,10])
	var factors := numbers([1,1,1,1])
	check(adapter.configure(square(10),square(8),square(12),speeds,factors,factors,5),"Valid aligned profiles must configure")
	check(is_equal_approx(adapter.forward_time(0,0,40),4),"Reference full lap includes closing edge")
	check(is_equal_approx(adapter.forward_time(-1,0,40),3.2),"Shorter groove must have shorter traversal time at equal speed")
	check(is_equal_approx(adapter.forward_time(1,0,40),4.8),"Longer groove must have longer traversal time at equal speed")
	check(is_equal_approx(adapter.forward_time(0,3,20),2),"Seam-crossing interval must retain time")
	check(is_equal_approx(adapter.forward_time(0,3,100),10),"Multiple laps must use common reference progress")
	check(is_equal_approx(adapter.forward_time(0,0,10,2),.5),"Explicit speed scale must scale traversal inversely")
	check(adapter.forward_time(0,2,0) == 0,"Zero horizon must not count a lap")
	check(is_inf(adapter.forward_time(.5,0,10)) and is_inf(adapter.forward_time(0,-1,10)) and is_inf(adapter.forward_time(0,0,-1)),"Unsupported choices and invalid bounds must reject")
	check(is_inf(adapter.forward_time(0,0,10,0)) and is_inf(adapter.forward_time(0,0,NAN)),"Invalid speed/divisor inputs must reject")
	var before: Dictionary = adapter.summary()
	adapter.forward_time(1,2,35)
	check(adapter.summary() == before,"Queries must not mutate cached profiles")
	var room: Dictionary = adapter.upcoming_conditions(0,40,1)
	check(room.valid and room.inside_narrow_index == 0 and room.outside_narrow_index == 0,"Explicit metre clearance must identify a narrow start")
	check(not adapter.upcoming_conditions(0,10,0).valid,"A zero required clearance must reject")
	check(adapter.configure(square(10),square(10),square(10),numbers([1,100,100,100]),factors,factors,1),"Braking example must configure")
	var capped: PackedFloat64Array = adapter.profiles[0].speed_mps
	check(capped[3] <= sqrt(21.0)+.00001,"Low speed at station0 must constrain last station across seam")
	for i in range(4):
		check(capped[i]*capped[i] <= capped[(i+1)%4]*capped[(i+1)%4]+20.00001,"All circular braking inequalities must hold")
	check(speeds == numbers([10,10,10,10]),"Configuration must not mutate supplied speeds")
	check(not adapter.configure(square(10),square(10),square(10),numbers([10]),factors,factors,1),"Stale station counts must reject")
	check(not adapter.ready and adapter.profiles.is_empty() and is_inf(adapter.forward_time(0,0,10)),"Failed reconfiguration must invalidate old cache")
	check(not adapter.configure(square(10),square(10),square(10),speeds,numbers([1,1,1,NAN]),factors,1),"Nonfinite factors must reject")
	check(not adapter.configure(square(10),square(10),square(10),speeds,numbers([1,1,1,1.1]),factors,1),"Groove costs must not invent faster caps")
	check(not adapter.configure(square(10),square(10),square(10),speeds,factors,factors,0),"Nonpositive braking must reject")
	var degenerate := square(10)
	degenerate[1] = degenerate[0]
	check(not adapter.configure(degenerate,square(10),square(10),speeds,factors,factors,1),"Duplicate consecutive points must reject")
	var sloped := PackedVector3Array([Vector3(0,0,0),Vector3(3,4,0),Vector3(3,4,5),Vector3(0,0,5)])
	check(adapter.configure(sloped,sloped,sloped,speeds,factors,factors,5),"3D profile must configure")
	check(is_equal_approx(adapter.summary().reference_length_m,20) and is_equal_approx(adapter.forward_time(0,0,20),2),"Profiles must use3D length including vertical rise")
	check(is_equal_approx(adapter.forward_time(0,0,2.5),.25),"Partial segment must use common-progress fraction")
	if failures.is_empty():
		print("LINE PROFILE ADAPTER PASSED: aligned SI travel, seams, scale, braking and cache validation.")
		quit(0)
	else:
		for failure in failures: push_error(failure)
		quit(1)
