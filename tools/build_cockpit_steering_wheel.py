"""Build the 250 mm open-top cockpit wheel with Blender in background mode."""

import math
from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.unit_settings.system = "METRIC"
bpy.context.preferences.filepaths.save_version = 0


def material(name, color, roughness, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return mat


suede = material("Charcoal Suede", (.023, .021, .019), .97)
plate = material("Black Anodized Aluminum", (.023, .026, .029), .56, .55)
steel = material("Satin Steel", (.155, .163, .175), .48, .71)
rubber = material("Button Rubber", (.016, .017, .019), .88)
red = material("Radio Button Red", (.36, .026, .015), .57)
blue = material("Page Button Blue", (.024, .093, .25), .57)

pivot = bpy.data.objects.new("SteeringWheelPivot", None)
bpy.context.collection.objects.link(pivot)


def mesh(name, vertices, faces, mat, parent=pivot):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.data.materials.append(mat)
    return obj


def bevel(obj, width):
    edge = obj.modifiers.new("Rounded Machined Edges", "BEVEL")
    edge.width = width
    edge.segments = 3
    obj.modifiers.new("Weighted Normals", "WEIGHTED_NORMAL")


def cylinder(name, x, z, front, back, radius, mat, edge, sides=32, parent=pivot):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=sides, radius=radius, depth=back - front,
        location=(x, (front + back) / 2, z), rotation=(math.pi / 2, 0, 0),
    )
    obj = bpy.context.object
    obj.name = name
    obj.parent = parent
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = len(face.vertices) == 4 and sides > 12
    bevel(obj, edge)


# The path runs from the left thumb grip, around the flat heel, to the right grip.
# Each knot carries its cross-section scale so the hand holds swell into the rim.
left = [
    (-.078, .064, .81), (-.102, .049, 1.0), (-.110, .020, 1.08),
    (-.109, -.023, 1.04), (-.099, -.050, .95), (-.077, -.067, .88),
    (-.044, -.073, .87),
]
path = left + [(0, -.073, .87)] + [(-x, z, scale) for x, z, scale in reversed(left)]
rim_curve = bpy.data.curves.new("Open Rim Profile", "CURVE")
rim_curve.dimensions = "3D"
rim_curve.resolution_u = 12
rim_curve.bevel_depth = .014
rim_curve.bevel_resolution = 5
rim_curve.use_fill_caps = True
spline = rim_curve.splines.new("BEZIER")
spline.bezier_points.add(len(path) - 1)
for knot, (x, z, scale) in zip(spline.bezier_points, path):
    knot.co = (x, 0, z)
    knot.radius = scale
    knot.handle_left_type = knot.handle_right_type = "AUTO"
rim = bpy.data.objects.new("Suede Rim", rim_curve)
bpy.context.collection.objects.link(rim)
rim.parent = pivot
rim.data.materials.append(suede)
for x in (-.078, .078):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=.014 * .81,
                                        location=(x, 0, .064))
    tip = bpy.context.object
    tip.name = "Rounded Grip Tip"
    tip.parent = pivot
    tip.data.materials.append(suede)
    for face in tip.data.polygons:
        face.use_smooth = True

# Thin one-piece, three-spoke plate with radiused transitions at the hub.
outline = [
    (-.109, .022), (-.072, .023), (-.046, .014), (-.034, .020), (-.025, .030),
    (.025, .030), (.034, .020), (.046, .014), (.072, .023), (.109, .022),
    (.109, -.005), (.079, -.004), (.055, -.011), (.032, -.026), (.023, -.041),
    (.020, -.073), (-.020, -.073), (-.023, -.041), (-.032, -.026), (-.055, -.011),
    (-.079, -.004), (-.109, -.005),
]
count = len(outline)
vertices = [(x, y, z) for y in (-.009, -.002) for x, z in outline]
faces = [tuple(reversed(range(count))), tuple(range(count, 2 * count))]
for i in range(count):
    j = (i + 1) % count
    faces.append((i, j, count + j, count + i))
bevel(mesh("Three-Spoke Plate", vertices, faces, plate), .0018)
cylinder("Hub Cap", 0, 0, -.011, -.009, .021, plate, .0008)
for x in (-.014, .014):
    for z in (-.014, .014):
        cylinder("Hub Fastener", x, z, -.0135, -.010, .0029, steel, .00045, 10)
for x, color, name in [(-.075, red, "Radio"), (.075, blue, "Page")]:
    cylinder(name + " Collar", x, .011, -.014, -.008, .008, rubber, .0008)
    cylinder(name + " Button", x, .011, -.017, -.013, .0052, color, .0012)

cylinder("Quick Release", 0, 0, -.001, .019, .026, steel, .0015, 24)
cylinder("Steering Column", 0, 0, .015, .224, .013, plate, .0008, parent=None)

# Apply the curve before exporting and keep the steering axis as an empty node.
bpy.ops.object.select_all(action="DESELECT")
rim.select_set(True)
bpy.context.view_layer.objects.active = rim
bpy.ops.object.convert(target="MESH")
for face in bpy.context.object.data.polygons:
    face.use_smooth = True

bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "source_art/vehicles/open_wheel/cockpit_steering_wheel.blend"))
bpy.ops.export_scene.gltf(
    filepath=str(ROOT / "content/vehicles/open_wheel/models/cockpit_steering_wheel.glb"),
    export_format="GLB",
)
