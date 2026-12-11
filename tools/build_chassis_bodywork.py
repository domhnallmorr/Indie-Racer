"""Build the 2001 chassis bodywork meshes from the shipped open-wheel model."""

import math
from collections import Counter
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector


MODELS = Path(__file__).resolve().parents[1] / 'content/vehicles/open_wheel/models'
CENTER_X = -0.0055
PEAK_OFFSET = 0.102
PEAK_FORWARD = 0.625
HALF_WIDTH = 0.078
HALF_LENGTH = 0.155
RISE = 0.038

# Blender uses +Y forward and +Z up. These three points locate the back of
# the intake duct on the base mesh. The duct faces themselves define the rim.
DUCT_BACK = tuple(Vector(point) for point in (
    (-.0026, -.3554, .9233), (.0528, -.4132, .7876), (-.0639, -.4132, .7876),
))
MOUTH_CENTER = Vector((-.0055, .853))
OVAL_RADII = (.063, .072)
TRIANGLE = tuple(Vector(point) for point in ((0, .051), (-.052, -.038), (.052, -.038)))
CORNER_RADIUS = .022
LIP_SEGMENTS = 4
CARBON_TILE = .048  # Match the cockpit's 1.5 mm twill tows.
MIRROR_CENTER_X = -.0055
MIRROR_FORE = .445
MIRROR_TOP = .565
MIRROR_OFFSET = .36


def shape_front_deck(geometry):
    # Refine the upper deck locally. The subdivision interpolates the existing
    # livery UVs, so both versions of the car can use the same paint textures.
    deck = [face for face in geometry.faces if face.normal.z > 0.65
            and max(v.co.z for v in face.verts) > 0.50
            and min(v.co.y for v in face.verts) < PEAK_FORWARD + HALF_LENGTH
            and max(v.co.y for v in face.verts) > PEAK_FORWARD - HALF_LENGTH
            and min(v.co.x for v in face.verts) < CENTER_X + PEAK_OFFSET + HALF_WIDTH
            and max(v.co.x for v in face.verts) > CENTER_X - PEAK_OFFSET - HALF_WIDTH]
    assert deck, 'No upper deck found on the open-wheel mesh'
    bmesh.ops.subdivide_edges(geometry, edges=face_edges(geometry, deck),
                              cuts=11, use_grid_fill=True)
    # Blender coordinates use +Y forward and +Z up. Cosine profiles give each
    # blister a rounded crown and zero slope where it meets the original deck.
    for vertex in geometry.verts:
        x, forward, height = vertex.co
        across = abs(abs(x - CENTER_X) - PEAK_OFFSET) / HALF_WIDTH
        along = abs(forward - PEAK_FORWARD) / HALF_LENGTH
        if height > 0.50 and across < 1 and along < 1:
            vertex.co.z += RISE * (1 + math.cos(math.pi * across)) * (1 + math.cos(math.pi * along)) / 4


def face_edges(geometry, faces):
    geometry.edges.index_update()
    return sorted({edge for face in faces for edge in face.edges}, key=lambda edge: edge.index)


def location_on_ray(direction, a, b):
    """Return the distance where a ray from the mouth centre crosses a segment."""
    edge = b - a
    divisor = direction.cross(edge)
    if abs(divisor) < 1e-8:
        return 0
    along_edge = a.cross(direction) / divisor
    if -1e-5 <= along_edge <= 1 + 1e-5:
        return a.cross(edge) / divisor
    return 0


def triangle_radius(direction):
    # Offset the three sides outwards and join them with circular corners.
    radius = 0
    for a, b in zip(TRIANGLE, TRIANGLE[1:] + TRIANGLE[:1]):
        edge = b - a
        offset = Vector((edge.y, -edge.x)).normalized() * CORNER_RADIUS
        radius = max(radius, location_on_ray(direction, a + offset, b + offset))
        corner_distance = abs(a.cross(direction))
        if corner_distance < CORNER_RADIUS:
            radius = max(radius, a.dot(direction) + math.sqrt(CORNER_RADIUS**2 - corner_distance**2))
    return radius


def smoothstep(start, end, value):
    fraction = min(1, max(0, (value - start) / (end - start)))
    return fraction**2 * (3 - 2 * fraction)


def shape_airbox_point(position, outline, g_force):
    x, y, z = position
    point = Vector((x, z)) - MOUTH_CENTER
    if point.length_squared < 1e-10:
        return position.copy()
    direction = point.normalized()
    source_radius = max(location_on_ray(direction, a, b) for a, b in outline)
    assert source_radius > 0, 'The original intake does not enclose its centre'
    target_radius = triangle_radius(direction) if g_force else 1 / math.hypot(
        direction.x / OVAL_RADII[0], direction.y / OVAL_RADII[1]
    )
    blend = smoothstep(-.54, -.30, y) * smoothstep(.72, .775, z)
    blend *= 1 - smoothstep(.11, .16, abs(x))
    delta = point * ((target_radius / source_radius - 1) * blend)
    return Vector((x + delta.x, y, z + delta.y))


def build_intake_duct(geometry, rim, outline, g_force, material_index):
    corners = [Vector(point) for point in {point for edge in rim for point in edge}]
    corners.sort(key=lambda point: math.atan2(point.z - MOUTH_CENTER.y, point.x - MOUTH_CENTER.x))
    # Follow the same samples as the subdivided lip. A tapered tube with a
    # recessed back keeps livery seams and the engine cover out of the opening.
    mouth = [shape_airbox_point(a.lerp(b, step / LIP_SEGMENTS), outline, g_force)
             for a, b in zip(corners, corners[1:] + corners[:1]) for step in range(LIP_SEGMENTS)]
    front = [geometry.verts.new(point) for point in mouth]
    rear = [geometry.verts.new((MOUTH_CENTER.x + .90 * (v.x - MOUTH_CENTER.x), v.y - .035,
                                MOUTH_CENTER.y + .90 * (v.z - MOUTH_CENTER.y))) for v in mouth]
    # Wrap whole tiles around the duct to join the weave at the seam.
    lengths = [(b - a).length for a, b in zip(mouth, mouth[1:] + mouth[:1])]
    perimeter = sum(lengths)
    repeats = round(perimeter / CARBON_TILE)
    uv_layer = geometry.loops.layers.uv.verify()
    distance = 0
    for index in range(len(front)):
        next_index = (index + 1) % len(front)
        face = geometry.faces.new((front[index], rear[index], rear[next_index], front[next_index]))
        face.material_index = material_index
        face.smooth = True
        u = distance * repeats / perimeter
        distance += lengths[index]
        next_u = distance * repeats / perimeter
        depth = (rear[index].co - front[index].co).length / CARBON_TILE
        next_depth = (rear[next_index].co - front[next_index].co).length / CARBON_TILE
        for loop, uv in zip(face.loops, ((u, 0), (u, depth), (next_u, next_depth), (next_u, 0))):
            loop[uv_layer].uv = uv
    cap = geometry.faces.new(tuple(reversed(rear)))
    cap.material_index = material_index
    for loop in cap.loops:
        point = loop.vert.co
        loop[uv_layer].uv = ((point.x - MOUTH_CENTER.x) / CARBON_TILE, (point.z - MOUTH_CENTER.y) / CARBON_TILE)


def shape_airbox(geometry, g_force, duct_material_index):
    back = {vertex for vertex in geometry.verts if any((vertex.co - point).length < .0003 for point in DUCT_BACK)}
    duct = {face for vertex in back for face in vertex.link_faces}
    # The GLB splits some vertices at UV and shading seams. Compare positions
    # to find the edges used by just one duct face across those seams.
    edges = Counter(tuple(sorted(tuple(round(coord, 6) for coord in v.co) for v in edge.verts))
                    for face in duct for edge in face.edges)
    rim = [edge for edge, count in edges.items() if count == 1]
    assert len(rim) == 10, f'Unexpected intake topology: {len(rim)} rim edges'
    for face in duct:
        face.material_index = duct_material_index

    outline = [tuple(Vector((x, z)) - MOUTH_CENTER for x, _, z in edge) for edge in rim]
    # Refine the lip, recess and local fairing together. Subdivision keeps the
    # original livery UVs and leaves the exterior continuous around the mouth.
    local_faces = [face for face in geometry.faces if any(v.co.y > -.315 for v in face.verts) and all(
        abs(v.co.x) < .165 and -.56 < v.co.y < -.26 and v.co.z > .71 for v in face.verts
    )]
    bmesh.ops.subdivide_edges(geometry, edges=face_edges(geometry, local_faces),
                              cuts=LIP_SEGMENTS - 1, use_grid_fill=True)
    bmesh.ops.delete(geometry, geom=[face for face in geometry.faces if face.material_index == duct_material_index],
                     context='FACES')

    for vertex in geometry.verts:
        x, y, z = vertex.co
        if abs(x) < .165 and -.56 < y < -.26 and z > .71:
            vertex.co = shape_airbox_point(vertex.co, outline, g_force)
    build_intake_duct(geometry, rim, outline, g_force, duct_material_index)


def build_mirror_housing(paint):
    # The donor's left housing and angled mount are one mesh. Trim only the
    # mount so the original painted housing and its livery UVs stay usable.
    housing = bpy.data.objects['Mirror_040'].copy()
    housing.data = housing.data.copy()
    housing.name = 'MirrorLeftHousing'
    bpy.context.collection.objects.link(housing)
    geometry = bmesh.new()
    geometry.from_mesh(housing.data)
    mount = [vertex for vertex in geometry.verts if vertex.co.z < .52]
    assert mount, 'The original mirror mount has changed'
    bmesh.ops.delete(geometry, geom=mount, context='VERTS')
    geometry.to_mesh(housing.data)
    geometry.free()
    housing.data.materials[0] = paint
    return housing


def build_mirror_stalks(carbon, g_force):
    geometry = bmesh.new()
    root_offset = MIRROR_OFFSET if g_force else .326
    root_height = .455 if g_force else .498
    for side in (-1, 1):
        root = Vector((MIRROR_CENTER_X + side * root_offset, MIRROR_FORE, root_height))
        tip = Vector((MIRROR_CENTER_X + side * MIRROR_OFFSET, MIRROR_FORE, MIRROR_TOP))
        axis = tip - root
        transform = Matrix.Translation((root + tip) / 2) @ axis.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        bmesh.ops.create_cone(geometry, cap_ends=True, segments=12, radius1=.006, radius2=.005,
                              depth=axis.length, matrix=transform)
    for face in geometry.faces:
        face.smooth = len(face.verts) == 4
    geometry.normal_update()
    mesh = bpy.data.meshes.new('MirrorStalks')
    geometry.to_mesh(mesh)
    geometry.free()
    mesh.materials.append(carbon)
    stalks = bpy.data.objects.new('MirrorStalks', mesh)
    bpy.context.collection.objects.link(stalks)
    return stalks


def build_chassis(source, mirror_housing, name, filename, g_force):
    nose = source.copy()
    nose.data = source.data.copy()
    bpy.context.collection.objects.link(nose)
    nose.name = name
    nose.data.name = name
    geometry = bmesh.new()
    geometry.from_mesh(nose.data)
    if g_force:
        shape_front_deck(geometry)
    shape_airbox(geometry, g_force, len(nose.data.materials) - 1)
    geometry.normal_update()
    geometry.to_mesh(nose.data)
    geometry.free()
    nose.data.update()

    stalks = build_mirror_stalks(source.data.materials['Carbon'], g_force)
    bpy.ops.object.select_all(action='DESELECT')
    for part in (nose, mirror_housing, stalks):
        part.select_set(True)
    bpy.context.view_layer.objects.active = nose
    bpy.ops.export_scene.gltf(filepath=str(MODELS / filename), export_format='GLB',
                              use_selection=True)
    bpy.data.objects.remove(stalks, do_unlink=True)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(MODELS / 'open_wheel.glb'), merge_vertices=True)
    source = bpy.data.objects['Nose']
    # Godot assigns the shared paint and carbon materials by name. Export
    # placeholders so the meshes do not carry copies of the textures.
    for index, material in enumerate(source.data.materials):
        name = material.name
        material.name = f'{name}_original'
        source.data.materials[index] = bpy.data.materials.new(name)
    source.data.materials.append(bpy.data.materials.new('AirboxInterior'))
    mirror_housing = build_mirror_housing(source.data.materials['Livery_RacingRed'])
    build_chassis(source, mirror_housing, 'DallaraNose', 'dallara_nose.glb', False)
    build_chassis(source, mirror_housing, 'GForceNose', 'g_force_nose.glb', True)


if __name__ == '__main__':
    build()
