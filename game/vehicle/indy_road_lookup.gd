extends RefCounted
## Spatial index of the unchanged Indy road triangles. Heights come from their
## planes, not an interpolated race line. Certified interior cells use one plane;
## partial or nonplanar cells retain exact triangle containment queries.
const CELL_M := 1.0
const HEIGHT_ERROR_M := .00025
const NORMAL_ERROR_RAD := .003490659 # 0.2 degrees
var road: StaticBody3D
var circuit: Node3D
var planes := PackedVector4Array()
var edges := PackedVector3Array()
var vertices := PackedVector3Array()
var cells: Dictionary = {}
var interior: Dictionary = {}
var bake_ms := 0.0
var world_transform := Transform3D.IDENTITY
var world_inverse := Transform3D.IDENTITY
var local_is_world := true

static func enabled() -> bool:
	var arguments := OS.get_cmdline_user_args()
	if "--no-indy-road-lookup" in arguments: return false
	return swept_movement_enabled() or "--indy-road-lookup" in arguments or bool(ProjectSettings.get_setting("debug/performance/indy_ai_road_lookup",false))

static func swept_movement_enabled() -> bool:
	var arguments := OS.get_cmdline_user_args()
	if "--no-indy-ai-swept-movement" in arguments: return false
	return "--indy-ai-swept-movement" in arguments or bool(ProjectSettings.get_setting("debug/performance/indy_ai_swept_movement",false))

func build(surface: MeshInstance3D, track: Node3D) -> void:
	var start := Time.get_ticks_usec()
	circuit = track
	sync_transform()
	road = surface.get_child(0)
	var shape_node: CollisionShape3D = road.get_child(0)
	var faces: PackedVector3Array = shape_node.shape.get_faces()
	var transform := circuit.global_transform.affine_inverse()*shape_node.global_transform
	for i in range(0,faces.size(),3):
		var a := transform*faces[i]
		var b := transform*faces[i+1]
		var c := transform*faces[i+2]
		var normal := (b-a).cross(c-a).normalized()
		if normal.y < 0: normal = -normal
		if normal.y < .65: continue
		var index := planes.size()
		planes.append(Vector4(normal.x,normal.y,normal.z,-normal.dot(a)))
		vertices.append_array(PackedVector3Array([a,b,c]))
		# Oriented half-space inequalities in x/z, with precomputed constants.
		var orientation := signf((b.x-a.x)*(c.z-a.z)-(b.z-a.z)*(c.x-a.x))
		for pair in [[a,b],[b,c],[c,a]]:
			var u: Vector3 = pair[0]
			var v: Vector3 = pair[1]
			edges.append(Vector3(-(v.z-u.z)*orientation,(v.x-u.x)*orientation,((v.z-u.z)*u.x-(v.x-u.x)*u.z)*orientation))
		var lower := Vector2i(floori(minf(a.x,minf(b.x,c.x))/CELL_M),floori(minf(a.z,minf(b.z,c.z))/CELL_M))
		var upper := Vector2i(floori(maxf(a.x,maxf(b.x,c.x))/CELL_M),floori(maxf(a.z,maxf(b.z,c.z))/CELL_M))
		for x in range(lower.x,upper.x+1):
			for z in range(lower.y,upper.y+1):
				var key := Vector2i(x,z)
				if not cells.has(key): cells[key] = []
				cells[key].append(index)
	for key: Vector2i in cells:
		var candidates: Array = cells[key]
		var first: Vector4 = planes[candidates[0]]
		var planar := true
		var covered_area := 0.0
		for index: int in candidates:
			var plane: Vector4 = planes[index]
			if Vector3(first.x,first.y,first.z).dot(Vector3(plane.x,plane.y,plane.z)) < cos(NORMAL_ERROR_RAD):
				planar = false
				break
			# Validate height at every tile corner: a tiny normal difference can
			# otherwise hide a large plane-offset error far from the origin.
			for corner in [Vector2(key.x,key.y),Vector2(key.x+1,key.y),Vector2(key.x,key.y+1),Vector2(key.x+1,key.y+1)]:
				if absf(_height(first,corner*CELL_M)-_height(plane,corner*CELL_M)) > HEIGHT_ERROR_M:
					planar = false
			if not planar: break
			covered_area += _clipped_area(index,key)
		# This is a regular, non-overlapping triangulated road ribbon. Area
		# clipping certifies full coverage, including between sample points.
		if planar and absf(covered_area-CELL_M*CELL_M) < .00001:
			interior[key] = first
		cells[key] = PackedInt32Array(candidates)
	bake_ms = (Time.get_ticks_usec()-start)/1000.0
	print("INDY ROAD LOOKUP triangles=",planes.size()," cells=",cells.size()," interior=",interior.size()," bake_ms=",bake_ms)

func _height(plane: Vector4, at: Vector2) -> float:
	return -(plane.x*at.x+plane.z*at.y+plane.w)/plane.y

func contains(index: int, at: Vector2) -> bool:
	for i in range(index*3,index*3+3):
		var e := edges[i]
		if e.x*at.x+e.y*at.y+e.z < -.00001: return false
	return true

func sample_local(at: Vector3) -> Vector4:
	var key := Vector2i(floori(at.x/CELL_M),floori(at.z/CELL_M))
	var xz := Vector2(at.x,at.z)
	if interior.has(key):
		var plane: Vector4 = interior[key]
		return Vector4(_height(plane,xz),plane.x,plane.y,plane.z)
	if cells.has(key):
		for index: int in cells[key]:
			if contains(index,xz):
				var plane := planes[index]
				return Vector4(_height(plane,xz),plane.x,plane.y,plane.z)
	return Vector4(INF,0,1,0)

func sample_world(at: Vector3) -> Vector4:
	if local_is_world: return sample_local(at)
	var value := sample_local(world_inverse*at)
	if not is_finite(value.x): return value
	var point := world_transform*Vector3(0,value.x,0)
	var normal := world_transform.basis*Vector3(value.y,value.z,value.w)
	return Vector4(point.y,normal.x,normal.y,normal.z)

func sync_transform() -> void:
	# Cars sync once before their support/visual samples. Avoid three SceneTree
	# transform accesses per tyre/body-corner sample on the static track.
	var current := circuit.global_transform
	if current == world_transform: return
	world_transform = current
	world_inverse = current.affine_inverse()
	local_is_world = current == Transform3D.IDENTITY

func _clipped_area(index: int, key: Vector2i) -> float:
	var polygon: Array[Vector2] = []
	for i in range(index*3,index*3+3): polygon.append(Vector2(vertices[i].x,vertices[i].z))
	for side in range(4):
		var axis := side/2
		var lower := side%2 == 0
		var limit: float = (key[axis]+(0 if lower else 1))*CELL_M
		var clipped: Array[Vector2] = []
		if polygon.is_empty(): return 0
		var before: Vector2 = polygon[-1]
		var before_inside: bool = before[axis] >= limit if lower else before[axis] <= limit
		for after: Vector2 in polygon:
			var after_inside: bool = after[axis] >= limit if lower else after[axis] <= limit
			if before_inside != after_inside:
				var blend := (limit-before[axis])/(after[axis]-before[axis])
				clipped.append(before.lerp(after,blend))
			if after_inside: clipped.append(after)
			before = after
			before_inside = after_inside
		polygon = clipped
	var area := 0.0
	for i in range(polygon.size()): area += polygon[i].cross(polygon[(i+1)%polygon.size()])
	return absf(area)*.5
