"""Build the roll-hoop camera interior. Run with Blender --background --python."""
from math import cos, sin, tau, radians
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
collection = bpy.context.collection


# Author dimensions in mm, in car axes (+X right, +Y up, +Z toward the driver).
def xyz(x, y, z):
    return Vector((x, -z, y)) * .001


def material(name, rgb, roughness=.8, metal=0):
    m = bpy.data.materials.new(name)
    if bpy.app.version < (5, 0, 0):
        m.use_nodes = True
    m.diffuse_color = (*rgb, 1)
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = m.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metal
    return m


suede = material("Suede", (.023, .021, .019), .97)
carbon = material("Carbon", (.013, .016, .022), .52)
alloy = material("Gunmetal", (.031, .035, .041), .59, .34)
steel = material("Fasteners", (.19, .20, .22), .45, .6)
black = material("Rubber", (.006, .007, .01))
red = material("Radio", (.84, .023, .015), .44)
blue = material("Page", (.018, .22, .83), .44)
yellow = material("Limiter", (1, .56, .014), .44)
gold = material("Gold", (.91, .55, .08), .45, .26)
nomex = material("TeamCloth", (.035, .066, .22), .91)
white = material("Ivory", (.49, .48, .44), .91)
leather = material("Leather", (.024, .027, .035), .89)
rubber = material("Patches", (.083, .098, .12), .77)
paint = material("TeamPaint", (.035, .066, .22), .29)


def empty(name, position=(0, 0, 0), tilt=0, parent=None):
    obj = bpy.data.objects.new(name, None)
    collection.objects.link(obj)
    obj.location = xyz(*position)
    obj.rotation_euler.x = radians(tilt)
    obj.parent = parent
    obj.empty_display_size = .02
    return obj


def mesh(name, verts, faces, mat, parent, smooth=False, bevel=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata([xyz(*v) for v in verts], [], faces)
    data.materials.append(mat)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    data.update()
    obj = bpy.data.objects.new(name, data)
    collection.objects.link(obj)
    obj.parent = parent
    for face in data.polygons:
        face.use_smooth = smooth
    if bevel:
        edge = obj.modifiers.new("Edge radius", "BEVEL")
        edge.width = bevel * .001
        edge.segments = 2
        obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    return obj


def plate(parent, contour, z, depth, mat, edge=0):
    n = len(contour)
    verts = [(x, y, d) for d in (z-depth, z) for x, y in contour]
    faces = [list(range(n)), list(range(n, 2*n))]
    faces.extend((i, (i+1) % n, (i+1) % n+n, i+n) for i in range(n))
    return mesh(mat.name, verts, faces, mat, parent, bevel=edge)


def disc(parent, x, y, z, r, depth, mat, n=16, edge=.6):
    return plate(parent, [(x+r*cos(tau*i/n), y+r*sin(tau*i/n)) for i in range(n)],
                 z, depth, mat, edge)


def loft(parent, rows, mat, n=12, name=None):
    verts = [point for row in rows for point in row]
    faces = [(a, b, b+n, a+n) for i in range(len(rows)-1) for j in range(n)
             for a, b in [(i*n+j, i*n+(j+1) % n)]]
    faces.extend([list(range(n)), list(range(len(verts)-n, len(verts)))])
    obj = mesh(name or mat.name, verts, faces, mat, parent, smooth=True)
    for face in obj.data.polygons[-2:]:
        face.use_smooth = False
    return obj


def piping(parent, path, radius, mat, n=10):
    # Transport the cross section along the curve without twisting at bends.
    points = [Vector(p) for p in path]
    rows = []
    normal = Vector((0, 0, 1)) if abs((points[1]-points[0]).normalized().z) < .9 else Vector((0, 1, 0))
    for i, p in enumerate(points):
        tangent = (points[min(i+1, len(points)-1)]-points[max(i-1, 0)]).normalized()
        across = tangent.cross(normal).normalized()
        normal = across.cross(tangent)
        r = radius[i] if isinstance(radius, list) else radius
        rows.append([p+r*(normal*cos(tau*j/n)+across*sin(tau*j/n)) for j in range(n)])
    return loft(parent, rows, mat, n)


# A closed suede rim with a shallow flat across the top and a rounded heel.
# The backs of the fingers must clear the stationary cowl at full lock.
mount = empty("WheelMount", (-5.54, 486.5, -415), -8)
pivot = empty("SteeringWheelPivot", parent=mount)
disc(mount, 0, 0, -16, 15, 105, carbon)
disc(mount, 0, 0, -20, 23, 18, steel)
disc(mount, 0, 0, -55, 39, 48, black, 24, 5)
left = [(-50, 103, 14), (-70, 100, 14), (-84, 92, 14), (-103, 68, 15),
        (-114, 46, 16), (-118, 26, 17), (-118, 0, 16), (-116, -29, 16),
        (-109, -55, 15), (-92, -78, 14), (-70, -94, 14), (-40, -104, 14)]
rim = [(0, 103, 14)] + left + [(0, -107, 14)] + [(-x, y, r) for x, y, r in reversed(left)]
n = 18
verts, faces = [], []
for i, (x, y, r) in enumerate(rim):
    px, py, _ = rim[i-1]
    nx, ny, _ = rim[(i+1) % len(rim)]
    normal = Vector((ny-py, px-nx)).normalized()
    for j in range(n):
        a = tau*j/n
        verts.append((x+r*normal.x*cos(a), y+r*normal.y*cos(a), r*sin(a)))
        u, v = i*n+j, i*n+(j+1) % n
        faces.append((u, v, (v+n) % (n*len(rim)), (u+n) % (n*len(rim))))
mesh("ClosedRim", verts, faces, suede, pivot, smooth=True)

# Broad black spokes with a small inset badge and recessed hardware.
half = [(0, 24), (25, 24), (39, 30), (55, 29), (63, 24), (117, 21),
        (117, -13), (83, -14), (56, -23), (36, -44), (25, -73), (23, -107), (0, -107)]
plate(pivot, half + [(-x, y) for x, y in reversed(half[1:-1])], 9, 12, alloy, 2.5)
disc(pivot, 0, -6, -2, 34, 24, carbon, 32, 2)
plate(pivot, [(-26, 7), (26, 7), (22, -9), (-22, -9)], 10, 2, black, 1)
for x in (-12, -4, 4, 12):
    plate(pivot, [(x-5, -5), (x, -5), (x+5, 3), (x, 3)], 11, 1.5, gold)
for side in (-1, 1):
    for x, y in [(46, 12), (39, -19)]:
        disc(pivot, x*side, y, 10, 5.2, 2, black)
        disc(pivot, x*side, y, 11, 3.6, 2, steel, 8)
        disc(pivot, x*side, y, 11.5, 1.6, 1, black, 6, 0)
    # Switches sit on small ears below the spokes, clear of the thumb grips.
    plate(pivot, [(x*side, y) for x, y in [(88, -7), (60, -7), (29, -41),
                                            (26, -76), (43, -73), (62, -45), (88, -31)]],
          4, 8, carbon, 2)
    for x, y, mat in [(69, -26, blue), (42, -55, yellow)]:
        disc(pivot, x*side, y, 8, 8, 5, black)
        disc(pivot, x*side, y, 11, 5.4, 5, mat, 16, 1.4)


# A curved palm, four individually curled fingers and a thumb over each spoke.
# Wrist centres match the ends of the sleeves at (+/-130, -17, 58).
hands = empty("DriverGloves", parent=pivot)
for side in [-1, 1]:
    def trace(points, r, mat, n=10):
        piping(hands, [(x*side, y, z) for x, y, z in points], r, mat, n)

    def palm(sections, mat):
        rows = []
        for x, y, z, width, height in sections:
            rows.append([((x+width*cos(tau*i/16))*side, y+height*sin(tau*i/16),
                          z+4*sin(tau*i/16)) for i in range(16)])
        loft(hands, rows, mat, 16)

    palm([(134, 5, -12, 11, 33), (133, 4, -4, 17, 41), (130, 3, 10, 22, 43),
          (124, 1, 22, 28, 41), (125, -4, 34, 29, 37), (129, -12, 49, 26, 31),
          (130, -17, 62, 24, 27)], white)
    palm([(130, -11, 43, 26, 31), (130, -12, 46, 28, 33), (130, -16, 57, 29, 32),
          (130, -18, 68, 28, 29)], leather)
    palm([(130, -13, 48, 28, 33), (130, -14, 51, 29, 33)], rubber)
    for i, y in enumerate([34, 14, -6, -25]):
        x = [117, 118, 118, 115][i]
        trace([(x+20, y, 14), (x+24, y, 0), (x+19, y, -16), (x+7, y, -24),
               (x-9, y, -23), (x-18, y, -14), (x-19, y, -9)],
              [10, 11, 10, 10, 9.5, 8, 5], leather)
        trace([(x+14, y, 23), (x+22, y, 12), (x+24, y, 0), (x+21, y, -10)],
              [11, 11.6, 11, 9], white)
    trace([(121, 3, 27), (109, 13, 25), (100, 26, 21), (98, 36, 12),
           (99, 40, 4), (102, 41, -2)], [16, 15, 13, 12, 10, 6], white)
    trace([(113, 17, 33), (105, 26, 32), (101, 34, 24), (100, 41, 12)],
          [5, 6, 6, 3], leather)
    # Padded knuckle guards, contrasting top seam and stitched gauntlet badge.
    for i in range(3):
        trace([(145, 24-i*15, 7), (150, 23-i*15, 16), (149, 20-i*15, 27),
               (143, 17-i*15, 35)], [3, 5, 5, 3], rubber)
    trace([(133, 43, 0), (132, 46, 11), (127, 42, 24), (126, 35, 36),
           (128, 22, 45)], 2.4, leather)
    trace([(117, 41, 17), (117, 41, 23), (118, 35, 34), (119, 21, 44)], 1.8, gold)
    for k in range(3):
        trace([(122+k*6, 18, 51), (126+k*6, 14.5, 61)], 2, white, 6)


# Four independent bones in the same order as the exterior two-link IK.
armature = bpy.data.armatures.new("SleeveRig")
rig = bpy.data.objects.new("SleeveRig", armature)
collection.objects.link(rig)
rig.parent = pivot
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for side in ("Left", "Right"):
    for name, start, end in [("UpperArm", 0, 260), ("Forearm", 260, 500)]:
        bone = armature.edit_bones.new(side+name)
        bone.head, bone.tail = xyz(0, start, 0), xyz(0, end, 0)
        bone.align_roll(Vector((0, -1, 0)))
bpy.ops.object.mode_set(mode="OBJECT")

# Tapered, elliptical suit panels with gathered folds and a flared glove cuff.
sections = [
    (-22, 33), (8, 52), (94, 49), (172, 44), (213, 41), (224, 45), (235, 40),
    (248, 43), (262, 38), (277, 43), (285, 39), (298, 43), (320, 44), (351, 41),
    (377, 37), (389, 40), (397, 36), (405, 39), (417, 34), (422, 33),
    (424, 39), (428, 40), (433, 39), (439, 38), (443, 37), (461, 35),
    (465, 34), (474, 32), (479, 32), (483, 32), (491, 31), (496, 30), (507, 28), (514, 22)]
n = 40
for side in ("Left", "Right"):
    rows = []
    for i, (height, radius) in enumerate(sections):
        fold = 4 if 210 < height < 300 or 370 < height < 421 else 0
        row = []
        for j in range(n):
            angle = tau*j/n
            r = radius + fold*.55*cos(angle*3+i*1.7)
            row.append((r*cos(angle), height+fold*sin(angle+i*.9),
                        r*sin(angle)*(.9 if height < 421 else .96)))
        rows.append(row)
    sleeve = loft(rig, rows, nomex, n, side+"Sleeve")
    for mat in [white, leather, gold, rubber]:
        sleeve.data.materials.append(mat)
    for face in sleeve.data.polygons[:-2]:
        i, j = divmod(face.index, n)
        h = sections[i][0]
        if h >= 422:
            face.material_index = 2 if h < 428 or h >= 474 else 1
            if 439 <= h < 465 and 6 <= j < 14:
                face.material_index = 3 if h == 443 and j in (7, 9, 11) else 2
            if h == 483:
                face.material_index = 4
        elif j in (0, 1, 2, 17, 18, 19):
            face.material_index = 1
        elif j in (3, 16):
            face.material_index = 4
    upper = sleeve.vertex_groups.new(name=side+"UpperArm")
    lower = sleeve.vertex_groups.new(name=side+"Forearm")
    for v in sleeve.data.vertices:
        t = min(1, max(0, (v.co.z-.221)/.078))
        t = t*t*(3-2*t)
        if t < 1:
            upper.add([v.index], 1-t, "REPLACE")
        if t > 0:
            lower.add([v.index], t, "REPLACE")
    sleeve.modifiers.new("Elbow bend", "ARMATURE").object = rig


# Thin painted crown over the exterior helmet. Swept pinstripes follow the dome.
crown = empty("HelmetCrown", (-6, 664, 66))
n = 64
rings = []
for k in range(19):
    a = radians(2+5*k)
    rings.append([(121*sin(a)*cos(tau*j/n), 141*cos(a), 149*sin(a)*sin(tau*j/n))
                  for j in range(n)])
cap = loft(crown, rings, paint, n)
for mat in [white, red, carbon]:
    cap.data.materials.append(mat)
for face in cap.data.polygons[:-2]:
    i, j = divmod(face.index, n)
    stripe = min(abs(j % 32-15), abs(j % 32-16))
    if stripe in (3, 5):
        face.material_index = 1
    elif stripe == 4:
        face.material_index = 2
    if i == 14:
        face.material_index = 3
    if 7 <= i <= 9 and stripe == 1 and j >= 32:
        face.material_index = 3

# Bake bevels, then consolidate by moving part to keep draw calls per material low.
for parent, name in [(pivot, "Wheel"), (mount, "Shaft"),
                     (hands, "Grips"), (crown, "Shell")]:
    bpy.ops.object.select_all(action="DESELECT")
    for part in parent.children:
        if part.type == "MESH":
            part.select_set(True)
            bpy.context.view_layer.objects.active = part
    bpy.ops.object.convert(target="MESH")
    if len(bpy.context.selected_objects) > 1:
        bpy.ops.object.join()
    bpy.context.object.name = name
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "source_art/vehicles/open_wheel/cockpit_steering_wheel.blend"))
bpy.ops.export_scene.gltf(
    filepath=str(ROOT / "content/vehicles/open_wheel/models/cockpit_steering_wheel.glb"),
    export_format="GLB", export_animations=False,
)
