"""Rebuild the shared 2001 roll-hoop camera fairing with Blender 5.1."""
from math import cos, radians, sin, tau
from pathlib import Path

import bpy


TARGET = Path(__file__).resolve().parents[1] / 'content/vehicles/open_wheel/models/tcam_shroud.glb'
BLACK = (.009, .011, .015)
GRAPHITE = (.042, .049, .058)
STEEL = (.36, .38, .41)


class Shroud:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.colours = []

    def loft(self, rings, finishes):
        """Clockwise sections in car space, in mm. One finish per strip and end cap."""
        previous = None
        for points, finish in zip(rings, finishes, strict=True):
            start = len(self.vertices)
            self.vertices.extend((x * .001, -z * .001, y * .001) for x, y, z in points)
            ring = list(range(start, len(self.vertices)))
            if previous is None:
                self.faces.append(ring)
            else:
                for i in range(len(ring)):
                    self.faces.append((previous[i-1], ring[i-1], ring[i], previous[i]))
            self.colours.extend([finish] * (len(self.faces) - len(self.colours)))
            previous = ring
        self.faces.append(ring[::-1])
        self.colours.append(finish)

    def fairing(self):
        # Half section, from the flat camera window to the thin trailing edge.
        side = [(.56, 0), (.79, .012), (.94, .044), (1, .099), (1, .33),
                (.96, .57), (.78, .80), (.43, .965), (.29, .994), (0, 1)]
        profile = side + [(-x, z) for x, z in reversed(side[:-1])]
        # Height, leading and trailing edges, half-width, lateral offset.
        # The foot follows the airbox ridge. The forward lip overhangs the
        # camera slightly, then rolls over into a swept crown.
        stations = [
            (893, 329, 428, 15, -5), (920, 322, 433, 21, -5),
            (939, 320, 436, 24, -5), (943, 321, 436, 24, -5),
            (953, 324, 437, 22, -5), (955, 325, 437, 21, -5),
            (956, 325, 437, 21, -5), (958, 325, 438, 22, -5),
            (987, 330, 442, 22, -4), (1020, 338, 449, 23, -2),
            (1038, 337, 453, 25, 0), (1078, 327, 460, 25, 0),
            (1085, 328, 460, 24, 0), (1091, 335, 459, 21, 0),
            (1095, 349, 456, 16, 0), (1097, 368, 450, 8, 0),
        ]
        rings = [[(offset + width*x, y, front + (back-front)*z) for x, z in profile]
                 for y, front, back, width, offset in stations]
        finishes = [None] * len(stations)
        finishes[6] = GRAPHITE  # Joint above the moulded foot.
        self.loft(rings, finishes)

    def optics(self):
        # Bezel and recessed glass slope down towards the cockpit. The game
        # viewpoint stays higher than the physical lens for visibility.
        lens = [(18, 334, BLACK), (18, 329, GRAPHITE), (16, 325, BLACK),
                (14, 324, GRAPHITE), (13, 327, BLACK), (11, 327, (.14, .16, .18)),
                (10, 330, BLACK), (8, 328, (.024, .085, .15)),
                (5, 327, (.012, .04, .08)), (2, 326.8, (.004, .011, .022))]
        angles = [tau*i/20 for i in range(20)]
        self.loft([[(r*cos(a), 1058+r*sin(a), z-.25*r*sin(a)) for a in angles]
                   for r, z, _ in lens], [colour for _, _, colour in lens])
        # A pair of flush socket screws on each side of the foot.
        angles = [tau*i/10 for i in range(10)]
        for side in (-1, 1):
            for z in (347, 387):
                screw = [(3.9, 20), (3.9, 22.6), (3, 23), (1.5, 23), (1.5, 22.6)]
                self.loft([[(-4.5 + side*x, 973 + r*sin(a), z + side*r*cos(a))
                            for a in angles] for r, x in screw],
                          [BLACK, BLACK, GRAPHITE, STEEL, BLACK])

    def make_object(self):
        mesh = bpy.data.meshes.new('RollHoopFairing')
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        assert not mesh.validate()
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=radians(45))
        mesh.materials.append(bpy.data.materials.new('Livery_RacingRed'))
        mesh.materials.append(bpy.data.materials.new('DallaraFasteners'))
        uv = mesh.uv_layers.new(name='LiveryUV')
        colours = mesh.color_attributes.new('Color', 'FLOAT_COLOR', 'CORNER')
        for face, colour in zip(mesh.polygons, self.colours, strict=True):
            face.material_index = int(colour is not None)
            for i in face.loop_indices:
                x, y, z = self.vertices[mesh.loops[i].vertex_index]
                # The two original RollHoopFairing cap islands allow separate
                # colours on the foot and the housing, e.g. Penske's white/red.
                u, v = (.3395, .3428) if z < .956 else (.0788, .249)
                uv.data[i].uv = (u + .025*(x-y-.39), v + .026*(z-1))
                colours.data[i].color = (*(colour or (1, 1, 1)), 1)
        obj = bpy.data.objects.new(mesh.name, mesh)
        bpy.context.collection.objects.link(obj)


class glTF2ExportUserExtension:
    def gather_mesh_hook(self, mesh, *_):
        # Only the hardware uses vertex colours. Match the AI bodywork batches.
        for surface in mesh.primitives:
            if surface.material.name == 'Livery_RacingRed':
                surface.attributes.pop('COLOR_0', None)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    shroud = Shroud()
    shroud.fairing()
    shroud.optics()
    shroud.make_object()
    addons = bpy.context.preferences.addons
    extension = addons.new()
    extension.module = __name__
    try:
        bpy.ops.export_scene.gltf(filepath=str(TARGET), export_format='GLB', export_vertex_color='ACTIVE')
    finally:
        addons.remove(extension)


if __name__ == '__main__':
    build()
