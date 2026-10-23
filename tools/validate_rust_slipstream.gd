extends SceneTree
const NativeAi = preload("res://game/ai/native_ai.gd")
const Reference = preload("res://tools/fixtures/gdscript_ai_reference.gd")
var cases := 0
var nonzero := 0

func _initialize() -> void:
	call_deferred("validate")

func compare(follower: Transform3D, speed: float, leaders: Array[Transform3D], speeds: PackedFloat64Array, dirty: bool) -> void:
	var packed := PackedVector3Array()
	# Include unused tail data to exercise the reusable-buffer count boundary.
	packed.resize((leaders.size()+1)*4)
	var expected := 0.0
	for i in range(leaders.size()):
		var leader := leaders[i]
		packed[i*4] = leader.origin
		packed[i*4+1] = leader.basis.x
		packed[i*4+2] = leader.basis.y
		packed[i*4+3] = leader.basis.z
		expected = maxf(expected,Reference.strength(follower,speed,leader,speeds[i],dirty))
	var actual: float = NativeAi.slipstream_kernel.sample_slipstream(follower.origin,follower.basis.z,speed,packed,speeds,leaders.size(),dirty)
	NativeAi.check_slipstream(actual,expected)
	cases += 1
	if expected > 0: nonzero += 1

func validate() -> void:
	assert("--no-telemetry" in OS.get_cmdline_user_args())
	NativeAi.initialize()
	if NativeAi.slipstream_kernel == null:
		push_error("Run with --ai-kernels=rust")
		quit(1)
		return
	var identity: Array[Transform3D] = [Transform3D.IDENTITY]
	for speed in [0.0,19.99,20.0,20.001,44.999,45.0,70.0,110.0]:
		for gap in [-1.0,0.0,.0001,4.4999,4.5,4.5001,7.0,10.0,74.9999,75.0,76.0]:
			for lateral in [0.0,1.0,3.0]:
				for dirty in [false,true]:
					compare(Transform3D(Basis.IDENTITY,Vector3(lateral,0,gap)),speed,identity,PackedFloat64Array([70.0]),dirty)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1180272082
	for iteration in range(3000):
		var follower := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-.2,.2),rng.randf_range(-PI,PI),rng.randf_range(-.2,.2))),Vector3(rng.randf_range(-2000,2000),rng.randf_range(-10,10),rng.randf_range(-2000,2000)))
		var leaders: Array[Transform3D] = []
		var speeds := PackedFloat64Array()
		for i in range(iteration%34):
			var basis := follower.basis.rotated(Vector3.UP,rng.randf_range(-.65,.65)).scaled(Vector3.ONE*rng.randf_range(.7,1.3))
			var position := follower*Vector3(rng.randf_range(-4,4),rng.randf_range(-3,3),rng.randf_range(-80,5))
			leaders.append(Transform3D(basis,position))
			speeds.append(rng.randf_range(0,115))
		var speed := rng.randf_range(0,115)
		for dirty in [false,true]: compare(follower,speed,leaders,speeds,dirty)
	print("RUST SLIPSTREAM cases=",cases," nonzero=",nonzero," ",JSON.stringify(NativeAi.report()))
	quit(0 if NativeAi.failures == 0 else 1)
