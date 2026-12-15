"""Rebuild both 2001 rim meshes with Blender 5.1 in background mode.

Work in millimetres. Axial distances are outwards from the tyre centre.
The stock RimAssembly nodes put local +Y outwards, 111 mm off centre.
"""
from math import cos, radians, sin, tau
from pathlib import Path

import bpy


TARGET = Path(__file__).resolve().parents[1] / 'content/vehicles/open_wheel/models/rims_2001.glb'


class Wheel:
    def __init__(self):
        self.points = []
        self.quads = []
        self.finish = []

    def loop(self, points):
        indices = []
        for x, y, depth, shade, roughness in points:
            indices.append(len(self.points))
            self.points.append((x * .001, y * .001, (depth - 111) * .001))
            # One surface for the entire rotating assembly. glTF flips UV.y.
            self.finish.append((shade, 1 - roughness))
        return indices

    def join(self, rings):
        for a, b in zip(rings, rings[1:]):
            for i in range(len(a)):
                self.quads.append((a[i - 1], b[i - 1], b[i], a[i]))

    def turn(self, profile, segments=64, centre=(0, 0), phase=0):
        """Turn (radius, depth, reflectance, roughness) stations about the axle."""
        angles = [phase + tau * i / segments for i in range(segments)]
        self.join([self.loop((centre[0] + r * cos(a), centre[1] + r * sin(a), z, value, rough)
                             for a in angles) for r, z, value, rough in profile])

    def barrel(self, rear):
        # A broad spun face at the front. The rear has a much deeper well.
        throat = 182 if rear else 164
        seat = 87 if rear else 142
        self.turn([
            (throat-4, seat-8, .048, .43), (throat-3, seat, .12, .32),
            (throat, seat+5, .25, .26), (throat, 166, .39, .21),
            (throat+1, 170, .42, .20), (throat+3, 172, .65, .19),
            (throat+6, 173, .73, .20), (198, 175, .79, .19),
            (199, 174.8, .36, .34), (200, 175, .69, .21),
            (202, 175, .72, .20), (205, 174, .57, .24),
            (208, 171, .18, .34), (208, -170, .05, .6),
            (205, -174, .10, .45), (198, -174, .13, .43),
            (194, -170, .055, .5), (192, -157, .025, .57),
            (183, -134, .014, .64), (183, seat-17, .009, .62),
            (throat-4, seat-8, .048, .43),
        ], 72)
        # Valve at the outer edge, between two pairs of spokes.
        a = radians(150)
        r = 192 if rear else 178
        self.turn([(.2, 187, .08, .48), (3, 187, .07, .45),
                   (3.4, 186, .046, .42), (3.4, 180, .024, .48),
                   (4.5, 179, .38, .32), (5, 177, .26, .31),
                   (6.2, 176, .026, .62), (6.4, 171, .018, .64)],
                  12, (r*cos(a), r*sin(a)))
        # Fine moulded ridges on the sidewall were part of the old rim mesh.
        for r in (216, 282):
            self.turn([(r-1.6, 173.8, .012, .83), (r, 175.2, .019, .8),
                       (r+1.6, 173.8, .009, .87)], 60)

    def spokes(self, rear):
        # Six double spokes, with flared roots, radiused edges and a narrow
        # centre section. Each pair opens towards the hub in angular space.
        depth = 89 if rear else 144
        foot = 182 if rear else 164
        for pair in range(6):
            for sign in (-1, 1):
                rings = []
                for r, angle, width, z, value in [
                    (68, 11.6, 11, -1, .41), (77, 11.5, 7.5, 0, .51),
                    (88, 10.6, 5.4, .5, .54), (119, 9.0, 4.3, .6, .56),
                    (foot-15, 7.6, 4.8, 0, .49), (foot-6, 7.4, 6.3, -1, .37),
                    (foot+1, 7.4, 10, -2, .21),
                ]:
                    a = radians(60 * pair + sign * angle)
                    w = width
                    section = [(-w+1.5, 0, value), (w-1.5, 0, value),
                               (w, -1.6, .34), (w+.4, -5, .14),
                               (w, -21, .051), (-w, -21, .051),
                               (-w-.4, -5, .14), (-w, -1.6, .34)]
                    rings.append(self.loop((r*cos(a) - t*sin(a), r*sin(a) + t*cos(a),
                                            depth + z + dz, shade, .27)
                                           for t, dz, shade in section))
                self.join(rings)
        self.turn([(34, depth-8, .04, .4), (46, depth-8, .067, .36),
                   (53, depth-5, .12, .32), (57, depth-1, .37, .26),
                   (61, depth, .55, .24), (71, depth, .53, .24),
                   (74, depth-1, .38, .29), (76, depth-4, .15, .34),
                   (76, depth-23, .046, .42), (35, depth-23, .03, .44)], 48)

    def centre_lock(self, rear):
        z = 89 if rear else 144
        # Dark steel washer and chamfered six-flat centre nut. Recess the
        # hollow stub axle inside it so the centre never reads as a solid cap.
        self.turn([(23, z+1, .022, .36), (39, z+1, .11, .26),
                   (42, z, .24, .24), (43, z-3, .085, .27),
                   (44, z-5, .041, .32), (44, z-10, .03, .4)], 48)
        self.turn([(23, z+22, .07, .27), (31, z+22, .17, .23),
                   (35, z+18, .113, .23), (35, z+2, .057, .32),
                   (33, z, .05, .33)], 6, phase=radians(12))
        self.turn([(.1, z-3, .004, .75), (17, z-3, .005, .62),
                   (18, z+25, .021, .44), (19, z+28, .17, .32),
                   (21, z+29, .46, .22), (24, z+29, .31, .23),
                   (25, z+28, .14, .23), (25, z+20, .061, .31)], 36)

    def brake(self, rear):
        z = 39 if rear else 91
        # A carbon disc and a stepped bell behind the openings, with
        # alternating wear bands and small attachment heads.
        self.turn([(28, z+3, .021, .58), (76, z+3, .035, .56),
                   (80, z+2, .061, .5), (84, z, .019, .61),
                   (98, z, .029, .53), (105, z, .047, .55),
                   (108, z, .036, .58), (132, z, .044, .54),
                   (138, z, .027, .6), (143, z-2, .013, .67),
                   (143, z-27, .01, .72), (24, z-27, .011, .69)], 48)
        for i in range(12):
            a = (i + .5) * tau / 12
            self.turn([(1, z+4, .043, .54), (3.3, z+4, .16, .43),
                       (4.5, z, .055, .47)], 6, (92*cos(a), 92*sin(a)))
        # Close the back of the well behind the disc and taper the shroud
        # towards the suspension. Both sides are visible in the onboard views.
        self.turn([(1, -122, .007, .73), (184, -128, .008, .67), (155, -134, .016, .6),
                   (148, -140, .025, .54), (65, -142, .021, .58),
                   (48, -146, .045, .5), (39, -150, .06, .46),
                   (1, -150, .022, .54)], 48)

    def make_object(self, name, material):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.quads)
        mesh.update()
        assert not mesh.validate(), name
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=radians(48))
        uv = mesh.uv_layers.new(name='MetalFinish')
        for loop in mesh.loops:
            uv.data[loop.index].uv = self.finish[loop.vertex_index]
        mesh.materials.append(material)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        print(name, len(self.quads)*2, 'triangles')


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material = bpy.data.materials.new('IndyRim')
    for rear in (False, True):
        wheel = Wheel()
        wheel.barrel(rear)
        wheel.spokes(rear)
        wheel.centre_lock(rear)
        wheel.brake(rear)
        wheel.make_object('Rear' if rear else 'Front', material)
    bpy.ops.export_scene.gltf(filepath=str(TARGET), export_format='GLB', export_texcoords=True)


if __name__ == '__main__':
    build()
