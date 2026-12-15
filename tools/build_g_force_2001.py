"""Build the 2001 G-Force visual in Blender using the project's 2001 oval trim.

Run blender --background --factory-startup --python-exit-code 1 --python tools/build_g_force_2001.py
All dimensions are visual estimates in metres. Blender uses +Y forward, +Z up.
"""

from pathlib import Path

import bmesh
import bpy
import numpy as np


MODELS = Path(__file__).resolve().parents[1] / 'content/vehicles/open_wheel/models'
CENTER = -.0055
# Distance forward, donor crown, GF05 crown. The nose becomes a low wedge
# ahead of the front axle, keeping the floor and wing attachment height.
SECTIONS = np.array([
    (.32, .610, .610), (.45, .619, .612), (.54, .627, .612), (.66, .619, .606),
    (.80, .608, .592), (.95, .595, .571), (1.05, .583, .548), (1.20, .563, .513),
    (1.34, .539, .474), (1.45, .518, .441), (1.60, .483, .392), (1.75, .440, .341),
    (1.90, .386, .286), (2.00, .342, .247), (2.10, .288, .207), (2.16, .247, .181),
    (2.23, .185, .147), (2.26, .148, .130), (2.275, .113, .113),
]).T
# Endplate outline relative to the original damage node, aft and up.
PLATE = [
    (-.060, -.039), (-.056, -.050), (-.046, -.057), (-.030, -.060),
    (.282, -.065), (.289, -.062), (.290, -.055), (.282, .105), (.279, .112),
    (.274, .112), (.251, .099), (.199, .077), (.079, .038), (-.014, .012),
    (-.039, .003), (-.053, -.007), (-.060, -.020),
]


def load(filename):
    bpy.ops.import_scene.gltf(filepath=str(MODELS / filename), merge_vertices=False)
    return {obj.name.split('.')[0]: obj for obj in bpy.context.selected_objects}


def ease(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def dome(t):
    return (1 + np.cos(np.pi * np.clip(t, -1, 1))) / 2


def body_shape(points, suspension=False):
    x, forward, h = points.T
    r = np.abs(x - CENTER)
    stations, original, target = SECTIONS
    crown = np.interp(forward, stations, original)
    drop = np.interp(forward, stations, target - original)
    # Carry the inboard pickups with the nose. Fade to zero before the hubs.
    across = ease((.64 - r) / .37) if suspension else ease((.35 - r) / .043)
    nose = ease((forward - .33) / .19) * across
    dx = -.14 * (x - CENTER) * nose * ease((forward - 1.42) / .51)
    dx *= ease((2.275 - forward) / .082) * ease((h - .10) / .155)
    dy = .066 * nose * ease((forward - 2.084) / .19)
    dh = drop * nose * (h - .081) / np.maximum(.035, crown - .081) * ease((h - .07) / .011)
    if suspension:
        return points + np.column_stack((dx, dy, dh))

    # Rounded covers on either side of the centreline. Leave the leading
    # edge of the cockpit, the mirror feet and the steering wheel clear.
    dh += .038 * dome((r - .142) / .070) * dome((forward - .815) / .272) * ease((h - crown + .14) / .12)

    # Flatten the upturned inlet brows, fill the shoulder behind them and
    # pull the cooling outlets inwards as the floor approaches the rear tyre.
    pod = ease((r - .36) / .23) * ease((h - .12) / .31)
    dh += pod * (.020 * dome((forward + .31) / .61) - .040 * dome((forward - .34) / .42))
    outlet = ease((-forward - .72) / .66) * ease((r - .43) / .17)
    dx -= .045 * np.sign(x - CENTER) * outlet * ease((h - .09) / .30)
    dh -= .036 * outlet * ease((h - .09) / .36)

    # Give the airbox a broader spine and a lower, shorter tail. Keep the
    # duct, headrest, gearbox interface and roll-hoop mount at their datums.
    cover = ease((.25 - r) / .14) * ease((h - .40) / .22)
    dx += .038 * np.tanh((x - CENTER) / .038) * cover * dome((forward + .89) / .45)
    dh -= .051 * cover * dome((forward + 1.28) / .65)
    dy += .062 * cover * dome((forward + 1.32) / .64)
    return points + np.column_stack((dx, dy, dh))


def airbox(mesh):
    """The two original noses have matching intake rings, split at UV seams."""
    return [v for v in mesh.vertices if abs(v.co.x) < .17 and -.56 < v.co.y < -.26 and v.co.z > .71]


def transfer_intake(mesh, oval, triangle):
    # The detailed donor reorders the rings. Use positions, not vertex
    # indices, to transfer the complete lip, its fairing and the recessed duct.
    old, new = airbox(oval), airbox(triangle)
    assert len(airbox(mesh)) == len(old) == len(new) and len(old) > 0
    mapping = {}
    for a, b in zip(old, new):
        assert abs(a.co.y - b.co.y) < 1e-6
        mapping[tuple(a.co)] = b.co.copy()
    for v in airbox(mesh):
        v.co = mapping[tuple(v.co)]
    mesh.update()


def editable(mesh):
    # Keep split normals in object space while BMesh changes the topology.
    # Blender's encoded custom normals depend on the original neighbouring edges.
    normals = np.empty(len(mesh.loops) * 3, dtype='f')
    mesh.corner_normals.foreach_get('vector', normals)
    mesh.attributes.new('profile_normals', 'FLOAT_VECTOR', 'CORNER').data.foreach_set('vector', normals)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    return bm


def commit(bm, mesh):
    bm.to_mesh(mesh)
    bm.free()
    normals = np.empty(len(mesh.loops) * 3, dtype='f')
    channel = mesh.attributes['profile_normals']
    channel.data.foreach_get('vector', normals)
    mesh.attributes.remove(channel)
    normals = normals.reshape(-1, 3)
    normals /= np.maximum(1e-8, np.linalg.norm(normals, axis=1, keepdims=True))
    mesh.update()
    mesh.normals_split_custom_set(normals)


def refine_profiles(mesh):
    """Split long donor triangles before shaping the blisters and engine cover."""
    bm = editable(mesh)
    for _ in range(4):
        edges = set()
        for v in bm.verts:
            x, forward, h = v.co
            if h < .48 or abs(x - CENTER) > .27:
                continue
            if .53 < forward < 1.10:
                limit = .033
            elif -1.86 < forward < -.54:
                limit = .085
            else:
                continue
            edges.update(e for e in v.link_edges if e.calc_length() > limit)
        if not edges:
            break
        bmesh.ops.subdivide_edges(bm, edges=sorted(edges, key=lambda e: e.index),
                                  cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
        bm.edges.index_update()
    commit(bm, mesh)


def reshape(mesh, suspension=False):
    # Transform the imported split normals through the same deformation as
    # the geometry to keep smooth highlights across separate UV islands.
    points = np.array([v.co[:] for v in mesh.vertices])
    normals = np.array([n.vector[:] for n in mesh.corner_normals])
    indices = np.array([loop.vertex_index for loop in mesh.loops])
    delta = .001
    jacobian = np.stack([(body_shape(points + step, suspension) - body_shape(points - step, suspension))
                         / (2 * delta) for step in np.eye(3) * delta], axis=2)
    assert np.min(np.linalg.det(jacobian)) > .1, f'Folded bodywork in {mesh.name}'
    normals = np.einsum('ni,nij->nj', normals, np.linalg.inv(jacobian)[indices])
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    mesh.vertices.foreach_set('co', body_shape(points, suspension).astype('f').ravel())
    mesh.update()
    mesh.normals_split_custom_set(normals)


def endplate(obj, source):
    """Retain the donor fasteners and sample the two original atlas islands."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == 0], context='FACES')
    rings = [[bm.verts.new((side * .0038, -aft, h)) for aft, h in PLATE] for side in (-1, 1)]
    faces = [bm.faces.new(rings[0]), bm.faces.new(list(reversed(rings[1])))]
    for i in range(len(PLATE)):
        faces.append(bm.faces.new((rings[0][i-1], rings[1][i-1], rings[1][i], rings[0][i])))
    bm.normal_update()
    # Project onto the flat sides of the original oval endplate, scaling
    # the swept profile into its paint area. Never borrow another car's paint.
    uv = bm.loops.layers.uv.active
    for face in faces:
        side = 1 if face.normal.x > .5 else -1
        for loop in face.loops:
            _, y, z = loop.vert.co
            point = (side * .01, (y + .115) * .93, (z - .0235) * .78)
            hit, pos, _, index = source.closest_point_on_mesh(point)
            assert hit
            poly = source.data.polygons[index]
            coords = np.array([source.data.vertices[v].co[:] for v in poly.vertices])
            tex = np.array([source.data.uv_layers.active.data[i].uv[:] for i in poly.loop_indices])
            weights = np.linalg.solve(np.column_stack((coords[:, 1:], np.ones(3))).T, (*pos[1:], 1))
            loop[uv].uv = weights @ tex
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def darken_gearbox(material):
    material.name = 'GForceGearbox'
    shader = material.node_tree.nodes.get('Principled BSDF')
    color = shader.inputs['Base Color']
    if color.is_linked:
        # The casing multiplies its base colour by the imported vertex colours.
        mix = color.links[0].from_node
        color = next(s for s in mix.inputs if s.enabled and s.name == 'B')
    color.default_value = (.085, .080, .102, 1)
    shader.inputs['Roughness'].default_value = .43
    shader.inputs['Metallic'].default_value = .29


def simplify(mesh):
    """Remove redundant subdivisions on flat panels without crossing paint seams."""
    bm = editable(mesh)
    bmesh.ops.dissolve_limit(bm, angle_limit=np.deg2rad(1.15), verts=list(bm.verts),
                             edges=list(bm.edges), delimit={'NORMAL', 'MATERIAL', 'UV', 'SHARP'})
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    commit(bm, mesh)


class glTF2ExportUserExtension:
    """Keep the same vertex layout for surfaces the AI renderer draws together."""

    def gather_mesh_hook(self, mesh, *_):
        for surface in mesh.primitives:
            name = surface.material.name
            # Blender adds the bolts' colours to all surfaces on the same object.
            if name not in {'DallaraFasteners', 'GForceGearbox'}:
                surface.attributes.pop('COLOR_0', None)
            if name == 'Carbon':
                surface.attributes.pop('TEXCOORD_0', None)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = load('dallara_2001_nose.glb')
    original = load('dallara_nose.glb')
    gf = load('g_force_nose.glb')
    nose = parts['DallaraNose']
    transfer_intake(nose.data, original['DallaraNose'].data, gf['GForceNose'].data)
    gf['GForceNose'].name = 'IntakeSource'
    nose.name = nose.data.name = 'GForceNose'
    refine_profiles(nose.data)
    for obj in (nose, parts['SidepodExit_045'], parts['SidepodExit_047']):
        reshape(obj.data)
    details = parts['ChassisDetails_Carbon']
    reshape(details.data, suspension=True)
    bpy.data.materials['DallaraSuspension'].user_remap(bpy.data.materials['Carbon'])
    darken_gearbox(bpy.data.materials['DallaraGearbox'])
    for obj in parts.values():
        if not obj.name.startswith('FrontEndplate'):
            simplify(obj.data)

    # Retain both stock glass faces. Extend the upright stalks down to the
    # sidepod deck after lifting the complete assembly by 45 mm at runtime.
    stalks = gf['MirrorStalks']
    original['MirrorStalks'].name = 'StalkSource'
    stalks.name = 'MirrorStalks'
    stalks.data.materials[0] = bpy.data.materials['Carbon']
    for v in stalks.data.vertices:
        if v.co.z < .50:
            v.co.z = .390
    source = load('open_wheel.glb')
    for side in ('Left', 'Right'):
        name = 'FrontEndplate' + side
        endplate(parts[name], source[name])

    bpy.ops.object.select_all(action='DESELECT')
    for obj in (*parts.values(), stalks):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = nose
    # Register only for this export, without installing an add-on.
    addons = bpy.context.preferences.addons
    extension = addons.new()
    extension.module = __name__
    try:
        bpy.ops.export_scene.gltf(filepath=str(MODELS / 'g_force_2001.glb'), export_format='GLB',
                                  use_selection=True)
    finally:
        addons.remove(extension)


if __name__ == '__main__':
    build()
