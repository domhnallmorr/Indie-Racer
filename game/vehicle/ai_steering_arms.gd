extends Skeleton3D
## Two-bone arm poses with a continuous sleeve weighted across each elbow.
const UPPER_ARM_LENGTH := 0.26
const FOREARM_LENGTH := 0.24
const SHOULDERS := [Vector3(-0.121, 0.453, 0.065), Vector3(0.109, 0.453, 0.065)]
const SLEEVE_RINGS := [
	Vector2(-0.023, 0.032), Vector2(0.0, 0.049), Vector2(0.036, 0.052), Vector2(0.10, 0.047),
	Vector2(0.18, 0.042), Vector2(0.225, 0.038), Vector2(0.248, 0.038),
	Vector2(0.272, 0.035), Vector2(0.295, 0.037), Vector2(0.34, 0.035),
	Vector2(0.42, 0.030), Vector2(0.48, 0.024), Vector2(0.50, 0.023)
]
const RING_SEGMENTS := 12

static var sleeve_mesh: ArrayMesh
static var sleeve_skin: Skin

func install(material: Material) -> void:
	name = "DriverArmRig"
	for side in ["Left", "Right"]:
		add_bone(side + "UpperArm")
		add_bone(side + "Forearm")
		set_bone_rest(get_bone_count() - 1, Transform3D(Basis.IDENTITY, Vector3.UP * UPPER_ARM_LENGTH))
	if sleeve_mesh == null:
		sleeve_mesh = _build_sleeve_mesh(material)
		sleeve_skin = Skin.new()
		for bone in range(get_bone_count()):
			sleeve_skin.add_bind(bone, get_bone_rest(bone).affine_inverse())
	var sleeves := MeshInstance3D.new()
	sleeves.name = "DriverSleeves"
	sleeves.mesh = sleeve_mesh
	sleeves.skin = sleeve_skin
	sleeves.skeleton = NodePath("..")
	# Culling uses this bound for all steering poses, including the bent sleeves.
	sleeves.custom_aabb = AABB(Vector3(-0.24, -0.22, -0.08), Vector3(0.48, 0.45, 0.63))
	add_child(sleeves)

func pose(cuffs: Array[Vector3], to_wheel: Transform3D) -> void:
	for side in range(SHOULDERS.size()):
		var shoulder: Vector3 = to_wheel * SHOULDERS[side]
		var wrist := cuffs[side]
		var toward_wrist := wrist - shoulder
		var distance := toward_wrist.length()
		var axis := toward_wrist / distance
		var bend_direction := to_wheel.basis * Vector3((side * 2.0 - 1.0) * 0.25, -1.0, 0.0)
		var pole := bend_direction.slide(axis).normalized()
		# Intersect the two fixed-length arm segments. The pole keeps the elbows down and out.
		var reach := minf(distance, UPPER_ARM_LENGTH + FOREARM_LENGTH)
		var along := (UPPER_ARM_LENGTH * UPPER_ARM_LENGTH - FOREARM_LENGTH * FOREARM_LENGTH + reach * reach) / (2.0 * reach)
		var bend := sqrt(maxf(0.0, UPPER_ARM_LENGTH * UPPER_ARM_LENGTH - along * along))
		var elbow := shoulder + axis * along + pole * bend
		_pose_bone(side * 2, shoulder, elbow)
		_pose_bone(side * 2 + 1, elbow, wrist)

func _pose_bone(bone: int, from: Vector3, to: Vector3) -> void:
	var up := (to - from).normalized()
	var right := up.cross(Vector3.UP).normalized()
	set_bone_pose_position(bone, from)
	set_bone_pose_rotation(bone, Basis(right, up, right.cross(up)).get_rotation_quaternion())

func _build_sleeve_mesh(material: Material) -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(material)
	for side in range(SHOULDERS.size()):
		var first_vertex := side * (SLEEVE_RINGS.size() * RING_SEGMENTS + 1)
		var bones := PackedInt32Array([side * 2, side * 2 + 1, 0, 0])
		builder.set_bones(bones)
		for ring: Vector2 in SLEEVE_RINGS:
			var forearm_weight := smoothstep(0.223, 0.297, ring.x)
			builder.set_weights(PackedFloat32Array([1.0 - forearm_weight, forearm_weight, 0.0, 0.0]))
			for segment in range(RING_SEGMENTS):
				var angle := TAU * segment / RING_SEGMENTS
				builder.add_vertex(Vector3(cos(angle) * ring.y, ring.x, sin(angle) * ring.y * 0.88))
		for ring_index in range(SLEEVE_RINGS.size() - 1):
			var row := first_vertex + ring_index * RING_SEGMENTS
			for segment in range(RING_SEGMENTS):
				var bottom := row + segment
				var next_bottom := row + (segment + 1) % RING_SEGMENTS
				var top := bottom + RING_SEGMENTS
				var next_top := next_bottom + RING_SEGMENTS
				for index in [bottom, next_top, top, bottom, next_bottom, next_top]:
					builder.add_index(index)
		var shoulder_cap := first_vertex + SLEEVE_RINGS.size() * RING_SEGMENTS
		builder.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		builder.add_vertex(Vector3(0.0, -0.036, 0.0))
		for segment in range(RING_SEGMENTS):
			builder.add_index(shoulder_cap)
			builder.add_index(first_vertex + (segment + 1) % RING_SEGMENTS)
			builder.add_index(first_vertex + segment)
	builder.generate_normals()
	return builder.commit()
