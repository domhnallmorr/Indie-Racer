extends RefCounted
## Preserve the imported road skin, including every shared boundary vertex.
## Collapsing nearly straight strips to two triangles opened hairline gaps:
## suspension rays reached Ground below the asphalt and launched the player.
const STRIP_VERTICES := 8*6

static func simplified_faces(source: PackedVector3Array) -> PackedVector3Array:
	# Keep this entry point for coverage validation and callers. Any future
	# reduction must preserve shared edge topology, not just area and height.
	return source

static func apply(_surface: MeshInstance3D) -> void:
	# create_trimesh_collision already installed the original, continuous skin.
	pass
