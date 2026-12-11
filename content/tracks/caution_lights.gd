@tool
extends Node3D

const SPACING_M := 120.0
const HALF_CYCLE_SECONDS := 0.4
const LIT_ENERGY := 2.4

var _mounts: Array[Transform3D] = []
var _next_mount_m := SPACING_M * 0.5
var _left := StandardMaterial3D.new()
var _right := StandardMaterial3D.new()
var _flash_seconds := 0.0

func mount_at_post(distance_m: float, point: Vector3, trackward: Vector3) -> void:
	if distance_m < _next_mount_m:
		return
	var inward := trackward.slide(Vector3.UP).normalized()
	if inward.is_zero_approx():
		return
	var basis := Basis(Vector3.UP.cross(inward), Vector3.UP, inward)
	_mounts.append(Transform3D(basis, point + inward * 0.14))
	_next_mount_m += SPACING_M

func build(parent: Node3D) -> void:
	if _mounts.is_empty():
		# Release builds expose immediate destruction through Object.call().
		call(&"free")
		return
	name = "TrackCautionLights"
	set_process(false)
	var housing := BoxMesh.new()
	housing.size = Vector3(1.02, 0.54, 0.25)
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color("25292b")
	shell.roughness = 0.8
	housing.material = shell
	_add_batch("Housings", housing, Vector3.ZERO)
	_add_lenses("LeftLamps", _left, -0.24)
	_add_lenses("RightLamps", _right, 0.24)
	parent.add_child(self)

func configure(session: Node, race_control: Node) -> void:
	race_control.yellow_out.connect(_set_flashing.bind(true))
	race_control.yellow_out_debris.connect(_set_flashing.bind(true))
	race_control.green_flag.connect(_set_flashing.bind(false))
	session.green_flag.connect(_set_flashing.bind(false))
	session.finished.connect(_set_flashing.bind(false))
	session.checkered_flag.connect(_set_flashing.bind(false))
	_set_flashing(session.status == session.Status.FORMATION or race_control.active())

func _add_lenses(label: String, material: StandardMaterial3D, x: float) -> void:
	material.albedo_color = Color("754206")
	material.roughness = 0.36
	material.emission_enabled = true
	material.emission = Color("ffac19")
	material.emission_energy_multiplier = 0.0
	var lens := SphereMesh.new()
	lens.radius = 0.2
	lens.height = 0.4
	lens.radial_segments = 12
	lens.rings = 6
	lens.material = material
	_add_batch(label, lens, Vector3(x, 0.0, 0.16), Vector3(1.0, 1.0, 0.45))

func _add_batch(label: String, mesh: Mesh, offset: Vector3, scale: Vector3 = Vector3.ONE) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = _mounts.size()
	var local := Transform3D(Basis.from_scale(scale), offset)
	for i in range(_mounts.size()):
		multimesh.set_instance_transform(i, _mounts[i] * local)
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = multimesh
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)

func _set_flashing(enabled: bool) -> void:
	set_process(enabled)
	_flash_seconds = 0.0
	_left.emission_energy_multiplier = LIT_ENERGY if enabled else 0.0
	_right.emission_energy_multiplier = 0.0

func _process(delta: float) -> void:
	var left_was_lit := _flash_seconds < HALF_CYCLE_SECONDS
	_flash_seconds = fposmod(_flash_seconds + delta, 2.0 * HALF_CYCLE_SECONDS)
	var left_is_lit := _flash_seconds < HALF_CYCLE_SECONDS
	if left_was_lit != left_is_lit:
		_left.emission_energy_multiplier = LIT_ENERGY if left_is_lit else 0.0
		_right.emission_energy_multiplier = 0.0 if left_is_lit else LIT_ENERGY
