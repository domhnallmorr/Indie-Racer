extends Node3D
## Model-space skeleton controls. Targets are in metres, with -Z ahead.
const MODEL := preload("res://content/vehicles/open_wheel/pit_crew/pit_mechanic.glb")
static var equipment: Dictionary[String, Mesh] = {}
var rig: Skeleton3D
var suit: MeshInstance3D
var tool: MeshInstance3D
var seed_phase: float
var waist: Vector3
var torso: Basis
var joints: Dictionary[String, int] = {}

func setup(finish: Material, phase: float, item: String, scene: PackedScene = MODEL) -> void:
	seed_phase = phase
	var model := scene.instantiate()
	rig = model.get_node("CrewRig/Skeleton3D")
	suit = rig.get_node("Mechanic")
	suit.material_override = finish
	suit.owner = null
	rig.owner = null
	rig.get_parent().remove_child(rig)
	add_child(rig)
	for i in rig.get_bone_count():
		joints[rig.get_bone_name(i)] = i
	if equipment.is_empty() and scene == MODEL:
		for part in model.get_children():
			if part is MeshInstance3D:
				equipment[part.name] = part.mesh
	model.free()
	if not item.is_empty():
		tool = MeshInstance3D.new()
		tool.name = item
		tool.mesh = equipment[item]
		tool.material_override = finish
		add_child(tool)

func _joint(key: String, point: Vector3, axes: Basis) -> void:
	rig.set_bone_pose(joints[key], Transform3D(axes, point))

# The bend lies in the plane defined by the target and the elbow/knee pole.
func _bend(start: Vector3, end: Vector3, pole: Vector3, a: float, b: float) -> Vector3:
	var d := end - start
	var length := clampf(d.length(), absf(a-b)+.001, a+b-.001)
	var axis := d.normalized()
	var along := (a*a - b*b + length*length) / (2.0*length)
	return start + along*axis + pole.slide(axis).normalized()*sqrt(maxf(0, a*a-along*along))

func _down(direction: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.DOWN, direction.normalized()))

func body(time: float, stride: float, run: float, kneel: float, lean: float, twist := 0.0) -> void:
	var breath := sin(time*2.7 + seed_phase)
	var swing := sin(stride)*run
	# Shift weight over a planted boot and glance up pit lane while waiting.
	var idle := (1.0-run)*(1.0-kneel) if tool else 0.0
	var sway := sin(time*.83+seed_phase)
	var hip := Vector3(.01*breath+.032*sway*idle, .93 + .006*breath - .056*absf(swing), 0)
	hip = hip.lerp(Vector3(.026,.505,.04), kneel)
	_joint("Hips", hip, Basis(Vector3.UP, swing*.13))
	torso = Basis(Vector3.UP, twist - swing*.18) * Basis(Vector3.RIGHT, -lean - run*.23 + .012*breath)
	waist = hip + torso.y*.10
	_joint("Chest", waist, torso)
	var glance := .32*sin(time*1.38+seed_phase)*idle
	var look := Basis(Vector3.UP, twist*1.25 + glance) * Basis(Vector3.RIGHT, -lean*.93 - .07 + .034*breath)
	_joint("Head", waist + torso.y*.51, look)
	for s in [-1.0,1.0]:
		var suffix := "L" if s < 0 else "R"
		# In the planted half of the step the boot travels back relative to the hips.
		var stagger := .064 + .06*sin(seed_phase)*idle
		var foot := Vector3(s*.163,.095 + .17*maxf(0,-s*cos(stride))*run,s*(stagger + .36*swing))
		var toe := 0.0
		if s < 0:
			foot = foot.lerp(Vector3(-.25,.095,-.34), kneel)
		else:
			foot = foot.lerp(Vector3(.19,.205,.603), kneel)
			toe = -1.28*kneel
		var thigh := hip + Vector3(.105*s,0,0)
		var knee := _bend(thigh,foot,Vector3(s*.24,0,-1),.43,.415)
		_joint("Leg"+suffix, thigh, _down(knee-thigh))
		_joint("Shin"+suffix, knee, _down(foot-knee))
		_joint("Boot"+suffix, foot, Basis(Vector3.UP,-s*.13)*Basis(Vector3.RIGHT,toe))

func arm(side: float, wrist: Vector3, fingers := Vector3.DOWN) -> void:
	var suffix := "L" if side < 0 else "R"
	var shoulder := waist + torso*Vector3(.222*side,.395,0)
	var reach := shoulder + (wrist - shoulder).limit_length(.60)
	var elbow := _bend(shoulder, reach, Vector3(side*.65,-1,.52), .315,.27)
	_joint("Arm"+suffix, shoulder, _down(elbow-shoulder))
	_joint("Sleeve"+suffix, elbow, _down(reach-elbow))
	_joint("Hand"+suffix, reach, _down(fingers))

func signal_stop(time: float, amount: float, wave: float, walk: float) -> void:
	body(time,time*13,walk,0,.03)
	var sweep := sin(wave*TAU*1.65) * smoothstep(0,.22,wave)
	arm(-1, Vector3(-.29,.9,-.15).lerp(Vector3(-.41,.99,-.33),amount))
	arm(1, Vector3(.30,.9,-.15).lerp(Vector3(.36+.31*sweep,1.904-.13*absf(sweep),-.21),amount),
		Vector3(0,-1,-.28).lerp(Vector3(sweep*.75,1,-.16),amount))

func handle_line(time: float, stride: float, run: float, amount: float, target: Vector3, fuel: bool) -> void:
	body(time,stride,run,.64*amount if fuel else .88*amount,.12+.4*amount)
	var tip := Vector3(0,1.02,-.64).lerp(target,amount)
	tool.position = tip
	for s in [-1.0,1.0]:
		var grip := Vector3(s*.15,.025,.31) if fuel else Vector3(s*.04,.025,.17+s*.073)
		arm(s,tip + grip,Vector3(0,-.24,-1))

func change(time: float, stride: float, run: float, kneel: float, tip: Vector3, gun: float,
		tyre: Vector3, hold: float, turning: float, impact: float) -> void:
	body(time,stride,run,kneel,.09+kneel*.46,turning*.68)
	var holster := Vector3(.26,waist.y-.35,.11)
	tool.position = holster.lerp(tip,gun)
	tool.rotation.x = lerpf(-1.5,0,gun) + .022*sin(time*121)*impact
	tool.rotation.z = PI*(1.0-gun)
	for s in [-1.0,1.0]:
		var rest := Vector3(s*.32,waist.y-.115,-.255)
		var handle := tip + (Vector3(.055,-.059,.275) if s>0 else Vector3(-.059,.018,.173))
		var grip := tyre + Vector3(s*.205,.223,.126)
		var wrist := rest.lerp(handle,gun).lerp(grip,hold)
		arm(s,wrist,Vector3(0,-.62,-1))
