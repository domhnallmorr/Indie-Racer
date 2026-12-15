"""Rebuild the 2001 speedway rear wing with Blender 5.1 in background mode.

The wing uses the original open_wheel paint islands. Its carbon uprights
are part of each chassis, so only their two intermediate sections change.
"""
import json
from math import cos, radians, sin, tau
from pathlib import Path
import struct

import bpy
import numpy as np


MODELS = Path(__file__).resolve().parents[1] / 'content/vehicles/open_wheel/models'


def fit_stays(path, sections):
    """Adjust two rows in the carbon surface without re-exporting unrelated parts."""
    data = bytearray(path.read_bytes())
    end = 20 + struct.unpack_from('<I', data, 12)[0]
    doc = json.loads(data[20:end].decode())
    node = next(n for n in doc['nodes'] if n['name'] == 'ChassisDetails_Carbon')
    surface = doc['meshes'][node['mesh']]['primitives'][0]
    assert doc['materials'][surface['material']]['name'] == 'Carbon'

    def vectors(name):
        accessor = doc['accessors'][surface['attributes'][name]]
        view = doc['bufferViews'][accessor['bufferView']]
        assert accessor['type'] == 'VEC3' and accessor['componentType'] == 5126
        assert view.get('byteStride', 12) == 12
        offset = end + 8 + view.get('byteOffset', 0) + accessor.get('byteOffset', 0)
        return np.frombuffer(data, '<f', accessor['count'] * 3, offset).reshape(-1, 3)

    points, normals = vectors('POSITION'), vectors('NORMAL')
    # Keep the cross-brace, the feet and the full-width mounting pads intact.
    # Absolute chord limits make this step repeatable on either chassis.
    for height, leading, trailing in sections:
        for centre in (-.0855, .0745):
            mask = ((abs(points[:, 0] - centre) < .011) &
                    (abs(points[:, 1] - height) < .00001) & (points[:, 2] > 2))
            z = points[mask, 2]
            assert 6 <= len(z) <= 24 and .09 < np.ptp(z) < .20
            if abs(z.min() - leading) < 1e-6 and abs(z.max() - trailing) < 1e-6:
                continue
            scale = (trailing - leading) / np.ptp(z)
            points[mask, 2] = leading + scale * (z - z.min())
            normals[mask, 2] /= scale
            normals[mask] /= np.linalg.norm(normals[mask], axis=1, keepdims=True)
    if data != path.read_bytes():
        path.write_bytes(data)


def main_plane(obj):
    # Chord stations and upper/lower surfaces in mm. Keep the 1080 x 360
    # planform, roll the leading edge and finish with a 1.4 mm trailing edge.
    sections = [
        (0, 830, 830), (.5, 832.3, 828.2), (2, 834.6, 826.6),
        (5, 836.8, 825.2), (10, 839, 824), (18, 841, 823.1),
        (32, 843, 822.1), (55, 844.4, 821.2), (80, 845, 820.6),
        (108, 844.7, 820.2), (147, 843.6, 819.8), (188, 841.9, 819.8),
        (232, 839.4, 820.2), (278, 836.5, 821.7), (318, 833.3, 824.2),
        (345, 830.8, 826.5), (360, 829.3, 827.9),
    ]
    # Read the atlas coordinates from the existing upper and lower strips.
    old = obj.data
    strips = {True: {}, False: {}}
    for face in old.polygons:
        if abs(face.normal.x) > .5 or abs(face.normal.z) < .25:
            continue
        for i in face.loop_indices:
            x, y, _ = old.vertices[old.loops[i].vertex_index].co
            strips[face.normal.z > 0][x > 0, round(-y*1000 - 2120, 2)] = old.uv_layers.active.data[i].uv[:]
    profile = [(d, top) for d, top, _ in sections] + [(d, bottom) for d, _, bottom in sections[:0:-1]]
    count = len(profile)
    points = [(x, -2.12 - d*.001, h*.001) for x in (-.54, .54) for d, h in profile]
    faces = [(i, i+count, (i+1) % count+count, (i+1) % count) for i in range(count)]
    # The upper run travels towards -Y in Blender.
    mesh = bpy.data.meshes.new('SpeedwayWing')
    mesh.from_pydata(points, [], [face[::-1] for face in faces])
    mesh.update()
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=radians(55))
    uv = mesh.uv_layers.new(name='LiveryUV')
    for face in mesh.polygons:
        strip = strips[face.index < len(sections)-1]
        for i in face.loop_indices:
            idx = mesh.loops[i].vertex_index
            side = idx >= count
            chord = sorted(d for right, d in strip if right == side)
            assert chord[0] == 0 and chord[-1] == 360
            uv.data[i].uv = [np.interp(profile[idx % count][0], chord,
                                       [strip[side, d][axis] for d in chord]) for axis in (0, 1)]
    obj.data = mesh


def endplate(obj, side):
    # Retain the stock panel's local origin. Move its centre 4 mm inwards
    # and 55 mm down. The inside face stays flush with the 540 mm wing tip.
    mesh = obj.data
    uv = mesh.uv_layers.active.data
    outside = [i for face in mesh.polygons if face.normal.x*side > .99 for i in face.loop_indices]
    corner = min(outside, key=lambda i: sum(mesh.vertices[mesh.loops[i].vertex_index].co[1:]))
    centre = np.mean([uv[i].uv[:] for i in outside], axis=0)
    # The lower corner of the outside island carries the team's base colour.
    # Keep a small UV footprint so inside faces never repeat the sponsor.
    paint = .94 * np.array(uv[corner].uv[:]) + .06 * centre
    for face in mesh.polygons:
        # Also keep lettering off the narrow rim and its bevels.
        if face.normal.x*side < .99:
            for i in face.loop_indices:
                _, y, z = mesh.vertices[mesh.loops[i].vertex_index].co
                uv[i].uv = paint + np.array([y, z]) * .001
    for vertex in mesh.vertices:
        vertex.co.x = vertex.co.x * 3/7 - side*.004
        vertex.co.z -= .055
    mesh.update()


class Hardware:
    """Small metal fittings sharing the other chassis fasteners' vertex layout."""
    def __init__(self):
        self.points, self.faces, self.shades = [], [], []

    def loft(self, rings, shades):
        previous = None
        for points, shade in zip(rings, shades, strict=True):
            start = len(self.points)
            self.points.extend((x*.001, -z*.001, h*.001) for x, h, z in points)
            ring = list(range(start, len(self.points)))
            if previous:
                self.faces.extend((previous[i-1], ring[i-1], ring[i], previous[i]) for i in range(len(ring)))
            else:
                self.faces.append(ring)
            self.shades.extend([shade] * (len(self.faces) - len(self.shades)))
            previous = ring
        self.faces.append(ring[::-1])
        self.shades.append(shade)

    def socket(self, side, x, h, z, radius):
        # A dark seat, chamfer, metal rim and inset socket.
        angles = [tau*i/8 for i in range(8)]
        steps = [(1, -.6), (1, .10), (.84, .34), (.68, .38), (.38, .38), (.38, .04)]
        self.loft([[(x + side*depth, h + r*radius*sin(a), z + side*r*radius*cos(a))
                    for a in angles] for r, depth in steps], [.01, .02, .10, .45, .28, .012])

    def bracket(self, x, side):
        # Clevis cheeks meet the underside of the stock carbon mounting pads.
        outline = [(2152, 814), (2161, 792), (2172, 781), (2205, 781),
                   (2256, 792), (2292, 809)]
        self.loft([[(x + side*w, h, z) for z, h in (outline if side > 0 else outline[::-1])]
                   for w in (6, 11, 12)], [.05, .16, .31])
        for z, h in [(2176, 795), (2222, 798)]:
            self.socket(side, x + side*12, h, z, 5)

    def export(self, name, material):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.update()
        assert not mesh.validate()
        uv = mesh.uv_layers.new(name='UVMap')
        colour = mesh.color_attributes.new('Color', 'FLOAT_COLOR', 'CORNER')
        for face, shade in zip(mesh.polygons, self.shades, strict=True):
            for i in face.loop_indices:
                _, y, z = self.points[mesh.loops[i].vertex_index]
                uv.data[i].uv = (y+2.6, z)
                colour.data[i].color = (shade, shade, shade, 1)
        mesh.materials.append(material)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.select_set(True)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(MODELS / 'open_wheel.glb'))
    bpy.ops.object.select_all(action='DESELECT')
    wing = bpy.data.objects['RearWing']
    main_plane(wing)
    metal = bpy.data.materials.new('DallaraFasteners')
    mounts = Hardware()
    for side, label in [(-1, 'Left'), (1, 'Right')]:
        plate = bpy.data.objects['RearEndplate' + label]
        endplate(plate, side)
        screws = Hardware()
        for z, h in [(2131, 834), (2278, 836), (2395, 829)]:
            screws.socket(side, 546*side, h, z, 3.25)
        screws.export('RearWingScrews' + label, metal)
        for face in (-1, 1):
            mounts.bracket(-5.5 + 80*side, face)
    mounts.export('RearWingBrackets', metal)
    for obj in [wing, bpy.data.objects['RearEndplateLeft'], bpy.data.objects['RearEndplateRight']]:
        obj.select_set(True)
        material = 'Livery_Ivory' if obj == wing else 'Livery_RacingRed'
        obj.data.materials.clear()
        obj.data.materials.append(bpy.data.materials[material])
    # The original in-game materials supply the atlas. Do not embed its textures.
    bpy.ops.export_scene.gltf(filepath=str(MODELS / 'rear_wing_2001.glb'), export_format='GLB',
                              use_selection=True, export_vertex_color='ACTIVE', export_image_format='NONE')
    fit_stays(MODELS / 'dallara_2001_nose.glb', [(.55, 2.077, 2.203), (.775, 2.154, 2.266)])
    fit_stays(MODELS / 'g_force_2001.glb', [(.55, 2.068, 2.207), (.775, 2.144, 2.264)])


if __name__ == '__main__':
    build()
