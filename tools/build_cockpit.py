"""Rebuild the wheel-free metric interior with Blender --background --python tools/build_cockpit.py.
Blender +Y maps to Godot -Z. IR-05 dash fit is authored here, not scaled at runtime.
All procedural texture maps are packed into the Blend and embedded in the GLB.
"""
from pathlib import Path
import math
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import interpolate_bezier
ROOT = Path(__file__).resolve().parents[1]
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
bpy.context.scene.unit_settings.system = 'METRIC'
bpy.context.scene.unit_settings.scale_length = 1
bpy.context.preferences.filepaths.save_version = 0


def material(name, color, roughness=.7, metallic=0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    shader = m.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = (*color, 1)
    shader.inputs['Roughness'].default_value = roughness
    shader.inputs['Metallic'].default_value = metallic
    return m


def image(name, rgb, data=False):
    h, w, _ = rgb.shape
    img = bpy.data.images.new(name, width=w, height=h, alpha=False)
    if data:
        img.colorspace_settings.name = 'Non-Color'
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, :3] = rgb
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def textured_surface(mat, prefix, albedo, roughness, height, size):
    tree = mat.node_tree
    shader = tree.nodes.get('Principled BSDF')
    textures = [('Roughness', np.repeat(roughness[:, :, None], 3, axis=2), True)]
    if albedo is not None:
        textures.append(('Albedo', albedo, False))
    for channel, values, data in textures:
        tex = tree.nodes.new('ShaderNodeTexImage')
        tex.image = image(f'{prefix}_{channel}', values, data)
        tree.links.new(tex.outputs['Color'], shader.inputs['Base Color' if channel == 'Albedo' else channel])
    if height is not None:
        # Sample across tile boundaries and express the relief slope in physical units.
        dx = (np.roll(height, 1, axis=1) - np.roll(height, -1, axis=1)) * (height.shape[1] / (2 * size[0]))
        dy = (np.roll(height, 1, axis=0) - np.roll(height, -1, axis=0)) * (height.shape[0] / (2 * size[1]))
        normals = np.stack((dx, dy, np.ones_like(height)), axis=-1)
        normals /= np.linalg.norm(normals, axis=-1, keepdims=True)
        tex = tree.nodes.new('ShaderNodeTexImage')
        tex.image = image(f'{prefix}_Normal', normals * .5 + .5, True)
        normal = tree.nodes.new('ShaderNodeNormalMap')
        tree.links.new(tex.outputs['Color'], normal.inputs['Color'])
        tree.links.new(normal.outputs['Normal'], shader.inputs['Normal'])


def texture_grid(resolution):
    # Pixel centres align at every repeat, including when filtered at a distance.
    rows, columns = np.mgrid[0:resolution, 0:resolution]
    return (columns + .5) / resolution, (rows + .5) / resolution


def tile_noise(columns, rows, x, y, random):
    seeds = random.random((rows, columns))
    u, v = x * columns, y * rows
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    fx, fy = u % 1, v % 1
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    low = seeds[j, i] * (1 - fx) + seeds[j, (i + 1) % columns] * fx
    high = seeds[(j + 1) % rows, i] * (1 - fx) + seeds[(j + 1) % rows, (i + 1) % columns] * fx
    return low * (1 - fy) + high * fy


def tint(value, rgb):
    return value[:, :, None] * np.asarray(rgb)


CARBON_TILE = .048
FOAM_TILE = .044
RUBBER_TILE = .022
METAL_TILE = .024
PANEL_TILE = .027
LOOM_TILE = (.026, .024)
random = np.random.default_rng(952)

carbon = material('CockpitCarbon', (.039, .041, .043), .47)
# The 2/2 twill repeats every four picks. Thirty-two tows give 1.5 mm yarns.
u, v = texture_grid(1024)
x = 32 * u + .07 * np.sin(math.tau * (2 * u + 3 * v))
y = 32 * v + .06 * np.sin(math.tau * (3 * u - v))
column, row = np.floor(x), np.floor(y)
weft = (column + row) % 4 < 2
across = np.where(weft, y % 1, x % 1)
along = np.where(weft, u, v)
strand = np.where(weft, row, column)
span = np.where(weft, (x + row) % 4, (y + column - 2) % 4)
crown = np.sin(np.pi * across) ** .8
overlap = np.maximum(0, np.sin(np.pi * span / 2)) ** 1.15
relief = (.23 + .77 * overlap) * crown
filaments = np.cos(math.tau * (5 * across + .12 * np.sin(math.tau * (3 * along + strand / 32))))
tone = tile_noise(19, 17, u, v, random)
value = .070 + relief * (.029 + .009 * weft + .007 * filaments) + .012 * tone
textured_surface(carbon, 'CarbonTwill', tint(value, (.96, .98, 1)),
                 .53 - .080 * relief + .025 * tone, (.00010 * relief + .000006 * filaments * relief),
                 (CARBON_TILE, CARBON_TILE))

paint = material('CockpitRed', (.52,.018,.022), .19)
paint_shader = paint.node_tree.nodes.get('Principled BSDF')
paint_shader.inputs['Coat Weight'].default_value = .18
paint_shader.inputs['Coat Roughness'].default_value = .19
rubber = material('CockpitRubber', (.010,.011,.012), .84)
rubber_shader = rubber.node_tree.nodes.get('Principled BSDF')
rubber_shader.inputs['Specular IOR Level'].default_value = .30
metal = material('SatinAluminium', (.23,.24,.25), .47, .77)
dark_metal = material('BlackAnodised', (.017,.018,.019), .59, .31)
ink = material('PanelLettering',(.20,.21,.205),.85)
mix_ink = material('MixLettering',(.92,.93,.87),.8)
amber = material('MixPointer',(1,.46,.012),.55)
red = material('KillSwitchRed',(.35,.015,.010),.42)
glass = material('WindDeflector',(.32,.39,.42),.19)
glass.node_tree.nodes.get('Principled BSDF').inputs['Alpha'].default_value = .065
edge = material('PolishedEdge',(.72,.74,.72),.24,.32)
edge.node_tree.nodes.get('Principled BSDF').inputs['Alpha'].default_value = .32

u, v = texture_grid(256)
brushing = .67 * tile_noise(84, 5, u, v, random) + .33 * tile_noise(37, 3, u, v, random)
textured_surface(metal, 'SatinMetal', tint(.435 + .112 * brushing, (.99, 1, 1.015)),
                 .40 + .18 * brushing, (brushing - .5) * .000032, (METAL_TILE, METAL_TILE))
grain = .64 * tile_noise(69, 58, u, v, random) + .36 * tile_noise(23, 18, u, v, random)
textured_surface(dark_metal, 'BlackPanel', tint(.097 + .060 * grain, (.98, 1, 1.015)),
                 .49 + .19 * grain, None, (PANEL_TILE, PANEL_TILE))

foam = material('CockpitFoam', (.020,.019,.018), .86)
foam.node_tree.nodes.get('Principled BSDF').inputs['Specular IOR Level'].default_value = .27
u, v = texture_grid(512)
# Jitter the cells and wrap the sample lattice to avoid a visible repeating grid.
cells = 33
seeds = random.uniform(.13, .87, (cells, cells, 2))
x, y = u * cells, v * cells
i, j = np.floor(x).astype(int), np.floor(y).astype(int)
distance = np.full_like(x, 4.)
for oy in (-1, 0, 1):
    for ox in (-1, 0, 1):
        seed = seeds[(j + oy) % cells, (i + ox) % cells]
        distance = np.minimum(distance, (x - (i + ox + seed[:, :, 0])) ** 2 + (y - (j + oy + seed[:, :, 1])) ** 2)
pebbles = np.exp(-5.4 * distance)
texture_grain = tile_noise(83, 87, u, v, random)
shade = tile_noise(15, 17, u, v, random)
value = .066 + .035 * pebbles + .011 * texture_grain + .019 * shade
textured_surface(foam, 'PadFoam', tint(value, (1, .993, .967)),
                 .86 + .075 * (1 - pebbles), (.00019 * pebbles + .000048 * texture_grain), (FOAM_TILE, FOAM_TILE))

loom = material('BraidedLoom', (.016,.017,.018), .76)
u, v = texture_grid(256)
first = u * 18 + v * 16
second = u * 18 - v * 16
over = (np.floor(first) + np.floor(second)) % 2 < 1
cord = np.where(over, first % 1, second % 1)
length = np.where(over, second, first)
bundle = np.sin(np.pi * cord) ** .67 * (.75 + .25 * np.sin(np.pi * (length % 1)))
filaments = np.cos(math.tau * (4 * cord + .12 * np.sin(math.tau * length)))
value = .068 + bundle * (.065 + .014 * filaments + .013 * over)
textured_surface(loom, 'CableBraid', tint(value, (.985, .993, 1)),
                 .78 - .14 * bundle, (.00015 * bundle + .000014 * filaments * bundle), LOOM_TILE)
loom_light = loom.copy()
loom_light.name = 'GreyBraidedLoom'
for node in loom_light.node_tree.nodes:
    if node.type == 'TEX_IMAGE' and node.image.name == 'CableBraid_Albedo':
        # A bright stainless overbraid, with dark valleys between bundles.
        node.image = image('CableBraidLight_Albedo', tint(.085+.44*bundle**2, (1, .97, .91)))

# Molded rubber uses finer grain than the foam, with no added albedo texture.
grip_random = np.random.default_rng(744)
grain = .76 * tile_noise(24, 27, u, v, grip_random) + .24 * tile_noise(51, 53, u, v, grip_random)
textured_surface(rubber, 'GripRubber', None, .79 + .10 * grain,
                 .000072 * (grain - .5), (RUBBER_TILE, RUBBER_TILE))


def surface_uvs(obj, mat, path):
    uv = obj.data.uv_layers.active
    if uv is None:
        uv = obj.data.uv_layers.new(name='SurfaceUV')
    else:
        # Blender joins UV layers by name when batching meshes of the same material.
        uv.name = 'SurfaceUV'
    if mat in (loom, loom_light) and path:
        unwrap_loom(obj.data, uv, path)
        return
    if mat == rubber and obj.name == 'GearLeverKnob':
        # Preserve the sphere unwrap and repeat it an integer number of times at the seam.
        diameters = obj.dimensions
        across = max(1, round(math.pi * (diameters.x + diameters.y) / (2 * RUBBER_TILE)))
        along = math.pi * diameters.z / (2 * RUBBER_TILE)
        for loop in uv.data:
            u, v = loop.uv
            loop.uv = (u * across, v * along)
        return
    if mat == foam:
        # The inboard face rolls up over the pad. Project onto that slope so the grain
        # is continuous from the padded face over its rounded upper shoulder.
        side = 1 if obj.data.vertices[0].co.x > 0 else -1
        for loop_index, loop in enumerate(obj.data.loops):
            point = obj.data.vertices[loop.vertex_index].co
            uv.data[loop_index].uv = (point.y / FOAM_TILE, (.866 * point.z + .5 * side * point.x) / FOAM_TILE)
        return
    metre = {carbon: CARBON_TILE, rubber: RUBBER_TILE, metal: METAL_TILE,
             dark_metal: PANEL_TILE, loom: LOOM_TILE[0], loom_light: LOOM_TILE[0]}[mat]
    # The carbon plies are cut on the bias. Keep the primary tub face aligned across sections.
    angle = math.radians(33) if mat == carbon else 0.
    cosine, sine = math.cos(angle), math.sin(angle)
    axes = ((1, 2), (0, 2), (0, 1))
    for poly in obj.data.polygons:
        axis = max(range(3), key=lambda a: abs(poly.normal[a]))
        a, b = axes[axis]
        for loop_index in poly.loop_indices:
            point = obj.data.vertices[obj.data.loops[loop_index].vertex_index].co
            u, v = point[a] / metre, point[b] / metre
            uv.data[loop_index].uv = (u * cosine - v * sine, u * sine + v * cosine)


def unwrap_loom(mesh_data, uv, path):
    # Arc length fixes the pitch through bends. Orient the angular seam against the wall.
    reference = Vector((-1 if path[0].x > 0 else 1, 0, 0))
    segments = []
    length = 0.
    for a, b in zip(path, path[1:]):
        direction = b - a
        span = direction.length
        if span < 1e-6:
            continue
        tangent = direction / span
        binormal = tangent.cross(reference).normalized()
        radial = binormal.cross(tangent)
        segments.append((a, tangent, radial, binormal, span, length))
        length += span

    coordinates = []
    radii_squared = []
    for vertex in mesh_data.vertices:
        closest = float('inf')
        for a, tangent, radial, binormal, span, offset in segments:
            relative = vertex.co - a
            along = min(max(relative.dot(tangent), 0.), span)
            away = relative - tangent * along
            if away.length_squared < closest:
                closest = away.length_squared
                angle = math.atan2(away.dot(binormal), away.dot(radial)) / math.tau
                distance = offset + along
        coordinates.append((angle, distance / LOOM_TILE[1]))
        radii_squared.append(closest)
    perimeter = math.tau * math.sqrt(sum(radii_squared) / len(radii_squared))
    repeats = max(1, round(perimeter / LOOM_TILE[0]))
    for poly in mesh_data.polygons:
        face = [coordinates[mesh_data.loops[index].vertex_index] for index in poly.loop_indices]
        across = [u for u, _ in face]
        crosses_seam = max(across) - min(across) > .5
        for index, (u, v) in zip(poly.loop_indices, face):
            uv.data[index].uv = ((u + (1 if crosses_seam and u < 0 else 0)) * repeats, v)


def finish(obj, mat, bevel=0, uv_path=None):
    obj.data.materials.append(mat)
    if bevel:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new('Manufactured edge','BEVEL')
        mod.width, mod.segments = bevel, 3
        bpy.ops.object.modifier_apply(modifier=mod.name)
        mod = obj.modifiers.new('Weighted normals','WEIGHTED_NORMAL')
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if mat in (carbon, foam, loom, loom_light, metal, dark_metal, rubber):
        surface_uvs(obj, mat, uv_path)
    return obj


def mesh(name, vertices, faces, mat, bevel=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices,[],faces)
    data.update()
    obj = bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    return finish(obj,mat,bevel)


def box(name, location, dimensions, mat, bevel=.002):
    bpy.ops.mesh.primitive_cube_add(size=1,location=location)
    obj = bpy.context.object
    obj.name, obj.dimensions = name, dimensions
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(obj,mat,bevel)


def rod(name, start, end, radius, mat, vertices=16, bevel=.0007):
    a,b = Vector(start),Vector(end)
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=radius,depth=(b-a).length,location=(a+b)/2)
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler = (b-a).to_track_quat('Z','Y').to_euler()
    finish(obj,mat,bevel)
    for poly in obj.data.polygons:
        poly.use_smooth = vertices > 8 and len(poly.vertices) == 4
    return obj


def sweep(name, points, radius, mat, closed=False):
    curve = bpy.data.curves.new(name,'CURVE')
    curve.dimensions, curve.bevel_depth, curve.bevel_resolution = '3D',radius,3
    if mat == edge:
        curve.resolution_u = 2
        curve.bevel_resolution = 1
    spline = curve.splines.new('BEZIER')
    spline.bezier_points.add(len(points)-1)
    for bp,co in zip(spline.bezier_points,points):
        bp.co = co
        bp.handle_left_type = bp.handle_right_type = 'AUTO'
    spline.use_cyclic_u = closed
    obj = bpy.data.objects.new(name,curve)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    uv_path = None
    if mat in (loom, loom_light):
        bpy.context.view_layer.update()
        knots = list(spline.bezier_points)
        if closed:
            knots.append(knots[0])
        uv_path = []
        for a, b in zip(knots, knots[1:]):
            samples = interpolate_bezier(a.co, a.handle_right, b.handle_left, b.co, 25)
            uv_path.extend(samples[:-1])
        uv_path.append(knots[-1].co.copy())
    bpy.ops.object.convert(target='MESH')
    return finish(obj,mat,uv_path=uv_path)


def ring(name, outer, inner, front, back, mat, bevel=.001):
    vertices = [(x,y,z) for y in (front,back) for outline in (outer,inner) for x,z in outline]
    n,faces = len(outer),[]
    for i in range(n):
        j = (i+1)%n
        faces += [(i,j,n+j,n+i),(2*n+i,3*n+i,3*n+j,2*n+j),(i,2*n+i,2*n+j,j),(n+i,n+j,3*n+j,3*n+i)]
    return mesh(name,vertices,faces,mat,bevel)


def screw(x,y,z):
    rod('ScrewSeat',(x,y+.0005,z),(x,y-.0005,z),.0039,rubber,16,.0002)
    rod('PanelFastener',(x,y,z),(x,y-.0015,z),.0030,metal,16,.0005)
    rod('HexSocket',(x,y-.0014,z),(x,y-.0016,z),.0014,dark_metal,6,0)


def label(text,location,size=.008,mat=ink):
    curve = bpy.data.curves.new('Label '+text,'FONT')
    curve.body,curve.size,curve.align_x = text,size,'CENTER'
    obj = bpy.data.objects.new('Label_'+text,curve)
    bpy.context.collection.objects.link(obj)
    obj.location, obj.rotation_euler.x = location, math.pi/2
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target='MESH')
    return finish(obj,mat)


def rounded_loop(width, height, radius):
    points = []
    for i, (sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
        for j in range(5):
            angle = (i+j/4)*math.pi/2
            points.append((sx*(width/2-radius)+radius*math.cos(angle),
                           sy*(height/2-radius)+radius*math.sin(angle)))
    return points


def wall_profile(y):
    for (aft_y,aft_x,aft_top),(front_y,front_x,front_top) in zip(stations,stations[1:]):
        if aft_y <= y <= front_y:
            t = (y-aft_y)/(front_y-aft_y)
            return aft_x+(front_x-aft_x)*t, aft_top+(front_top-aft_top)*t
    raise ValueError(f'Sidewall station out of range: {y}')


def tub_section(side, lip_x, top):
    # The exterior opening is offset 5.5 mm left. Follow its two edges at
    # the top, then flare the lining out below the lip to clear the controls.
    inner = lip_x-.006 if side > 0 else lip_x+.005
    return [(lip_x,top),(inner,top-.012),(inner,top-.071),
            (lip_x+.011,top-.087),(lip_x,.335)]


def wall_inner_x(side, y, z):
    section = tub_section(side,*wall_profile(y))
    for (x0,z0),(x1,z1) in zip(section,section[1:]):
        if z >= z1:
            return x0+(x1-x0)*max(0.,(z0-z)/(z0-z1))
    raise ValueError(f'Cable or pad below tub at {y}, {z}')


def side_pad(side):
    # Follow the top of the tub while the foam rolls inward toward the driver.
    midpoint = -.218
    rings = []
    for inset, width, height, radius in [(-.005,.382,.104,.018),(.006,.382,.104,.018),
                                         (.020,.378,.100,.017),(.032,.367,.092,.017),
                                         (.041,.351,.076,.017),(.046,.329,.056,.017)]:
        points = []
        for horizontal,vertical in rounded_loop(width,height,radius):
            y = midpoint+horizontal
            # Ease the nose outward and raise its lower edge to leave the clip channel exposed.
            nose = max(0.0,min(1.0,(y+.160)/.095))
            rise = vertical*(1-.94*nose) if vertical < 0 else vertical
            z = wall_profile(y)[1]-.054+rise+.005*nose
            points.append((side*(wall_inner_x(side,y,z)-inset*(1-.30*nose)),y,z))
        rings.append(points)
    count = len(rings[0])
    faces = [(level*count+i,level*count+(i+1)%count,(level+1)*count+(i+1)%count,(level+1)*count+i)
             for level in range(len(rings)-1) for i in range(count)]
    front = (len(rings)-1)*count
    vertices = [point for profile in rings for point in profile]
    z = wall_profile(midpoint)[1]-.054
    vertices.append((side*(wall_inner_x(side,midpoint,z)-.046),midpoint,z))
    faces.append(tuple(reversed(range(count))))
    faces += [(front+i,front+(i+1)%count,len(vertices)-1) for i in range(count)]
    pad = mesh('BondedSidePad',vertices,faces,foam)
    for polygon in pad.data.polygons:
        polygon.use_smooth = polygon.loop_total != count
    sweep('PadEdgeBinding',rings[2],.0010,rubber,True)


def loom_clip(point, tangent, side, radius):
    up = Vector((0,-tangent.z,tangent.y)).normalized()
    inboard = -side*tangent.cross(up).normalized()
    # The liner projects beyond both edges of the formed alloy strap.
    for name,radii,half_width,mat in [('LoomClipLiner',(radius-.0001,radius+.0008),.005,rubber),
                                      ('FormedLoomClip',(radius+.0007,radius+.0013),.0035,dark_metal)]:
        segments = 14
        count = segments+1
        vertices = []
        for offset in (-half_width,half_width):
            for radius in radii:
                for i in range(count):
                    angle = math.radians(-116+232*i/segments)
                    vertices.append(point+tangent*offset+radius*(inboard*math.cos(angle)+up*math.sin(angle)))
        faces = [(i,i+1,2*count+i+1,2*count+i) for i in range(segments)]
        faces += [(count+i,3*count+i,3*count+i+1,count+i+1) for i in range(segments)]
        faces += [(i,count+i,count+i+1,i+1) for i in range(segments)]
        faces += [(2*count+i,2*count+i+1,3*count+i+1,3*count+i) for i in range(segments)]
        faces += [(0,2*count,3*count,count),(segments,count+segments,3*count+segments,2*count+segments)]
        mesh(name,vertices,faces,mat,.00025)

    foot = point-inboard*(radius+.003)+up*.0036
    tilt = math.atan2(tangent.z,tangent.y)
    shim = box('LoomClipGasket',foot-inboard*.001,(.0032,.014,.024),rubber,.0013)
    shim.rotation_euler.x = tilt
    plate = box('LoomClipMountingFoot',foot+inboard*.0028,(.0038,.012,.021),dark_metal,.0014)
    plate.rotation_euler.x = tilt
    bolt = foot+inboard*.0048+up*.0068
    rod('LoomClipWasher',bolt,bolt+inboard*.0011,.0038,metal,18)
    rod('LoomClipScrew',bolt+inboard*.001,bolt+inboard*.0024,.0026,metal,12)
    socket = box('LoomClipScrewSlot',bolt+inboard*.0025,(.0006,.0032,.00065),dark_metal,.00015)
    socket.rotation_euler.x = tilt+math.radians(24)


def side_loom(side):
    # The silver braid passes behind the switches. The black hose on the
    # right plugs into an angled bulkhead union above the shift pedestal.
    left = side < 0
    radius = .00265 if left else .0036
    route = [(-.350,.544),(-.230,.551),(-.135,.569),(-.090,.600)]
    if left:
        route += [(-.063,.599),(.004,.606),(.042,.605),(.078,.603),(.109,.599)]
    else:
        route += [(-.047,.602),(-.018,.619),(.012,.626),(.075,.622),(.146,.628)]
    points = [Vector((side*(wall_inner_x(side,y,z)-radius-.003),y,z)) for y,z in route]
    sweep('SleevedCableRun',points,radius,loom_light if left else loom)
    index = 5 if left else 6
    tangent = (points[index+1]-points[index-1]).normalized()
    loom_clip(points[index],tangent,side,radius)
    if left:
        # Turn in behind the plate and terminate on its rear face.
        point = points[-1]
        socket = switch_pose @ Vector((-.010,.006,.020))
        neck = socket+Vector((0,.012,0))
        sweep('BraidTail',[point,point+Vector((.004,.008,0)),neck,socket],.0035,rubber)
        rod('BraidCollar',points[6],points[6]+Vector((0,.004,0)),.0031,metal,24,.00025)
        rod('CableGland',neck,socket,.005,dark_metal,6)
    else:
        # A separate crimp and retaining nut meet the elbow on the bracket.
        point = points[index]
        for offset, length, r, mat, sides in [
                (.003,.005,.0064,dark_metal,16),(.008,.006,.0074,metal,6),
                (.014,.009,.0054,rubber,16),(.023,.006,.0044,metal,16)]:
            rod('HoseUnion',point+tangent*offset,point+tangent*(offset+length),r,mat,sides,.00035)
    anchors = [(points[1],points[0])]
    if not left:
        anchors.append((points[-2],points[-1]))
    for aim, point in anchors:
        axis = (point-aim).normalized()
        rod('HeatShrinkTermination',point-axis*.013,point+axis*.006,.0046,rubber)
        rod('BulkheadFerrule',point-axis*.006,point+axis*.004,.0056,metal,16)
        rod('BulkheadHex',point+axis*.003,point+axis*.012,.0066,dark_metal,6)
        x,y,z = point+axis*.012
        box('LoomAnchor',(x+side*.006,y,z),(.011,.018,.021),dark_metal,.0026)


def switch_leads():
    # Paired insulated wires fan out of a second sheath below the braid.
    sweep('SwitchHarness',[(-.188,-.16,.495),(-.184,-.065,.552),(-.181,-.024,.590),
                           (-.182,-.006,.595),(-.184,.009,.591)],.0033,loom)
    rod('HarnessBoot',(-.184,.003,.593),(-.184,.014,.590),.0041,rubber)
    for i, mat in enumerate((red,rubber)):
        dz = i*.0033
        end = switch_pose @ Vector((-.018,.006,-.013+dz))
        sweep('SwitchBranch',[(-.184,.011,.589+dz),(-.198,.029,.585+dz),
                              (-.211,.064,.576+dz),end],.00135,mat)
    port = switch_pose @ Vector((-.018,.006,-.016))
    sweep('ReturnLead',[(-.193,-.082,.515),(-.190,-.007,.560),
                        (-.199,.029,.575),(-.211,.066,.569),port],.0021,rubber)
    rod('HarnessGrommet',port+Vector((0,.007,.003)),port+Vector((0,-.001,.003)),.0067,rubber,24)


def deflector():
    # One curved sheet with a rolled edge. Its lower edge sits inside the cowl.
    vertices, top, faces = [], [], []
    for i in range(49):
        t = i/24-1
        x, y = .208*t, .408-.175*t*t
        lip = (x,y+.016,.721-.036*t**4)
        vertices.extend([(x,y,.672),lip])
        top.append(lip)
        if i:
            a = 2*i
            faces.append((a-2,a,a+1,a-1))
    sheet = mesh('WindDeflector',vertices,faces,glass)
    for poly in sheet.data.polygons:
        poly.use_smooth = True
    sweep('DeflectorEdge',top,.00082,edge)


def upper_links(side):
    # Upper wishbone and steering link in the driver's view. Coordinates are
    # relative to the interior origin (130 mm below and 217 mm ahead of Visual).
    hub = Vector((side*.682,1.126,.551))
    rod('Upright',hub+Vector((0,0,-.099)),hub,.018,dark_metal)
    steering_joint = hub+Vector((0,-.041,-.027))
    for y,z,end in ((.89,.553,hub),(1.36,.533,hub),(1.045,.526,steering_joint)):
        root = Vector((side*.126,y,z))
        along = (root-end).normalized()
        rod('UpperLink',root,end,.009 if end == hub else .0065,carbon)
        rod('RodEnd',end,end+along*.043,.0115,dark_metal)
        rod('JamNut',end+along*.043,end+along*.054,.011,metal,6)
    rod('SteeringArm',hub+Vector((0,0,-.027)),steering_joint,.012,dark_metal)
    rod('UpperPin',hub+Vector((0,0,-.017)),hub+Vector((0,0,.014)),.010,metal,8)


# Shoulder-wide tub tapering towards a curved forward bulkhead.
stations = [(-.46,.260,.645),(-.27,.234,.673),(-.06,.207,.685),(.12,.208,.688),(.28,.214,.681),(.39,.140,.678)]
for side in (-1,1):
    vertices = []
    for y,x,z in stations:
        section = tub_section(side,x,z)+[(x+.080,z-.008)]
        vertices += [(side*u,y,v) for u,v in section]
    n = len(section)
    faces = [(n*i+j,n*i+(j+1)%n,n*(i+1)+(j+1)%n,n*(i+1)+j)
             for i in range(len(stations)-1) for j in range(n)]
    faces += [tuple(reversed(range(n))),tuple(range(len(vertices)-n,len(vertices)))]
    mesh('CarbonTub',vertices,faces,carbon,.003)
rim = [(-x,y,z+.006) for y,x,z in stations]+[(0,.425,.680)]+[(x,y,z+.006) for y,x,z in reversed(stations)]
sweep('PaintedCockpitLip',rim,.009,paint)
sweep('TubEdgeSeal',[(x,y,z-.014) for x,y,z in rim],.004,rubber)
mesh('ForwardCowl',[(-.214,.25,.680),(.214,.25,.680),(.14,.39,.678),(0,.425,.680),(-.14,.39,.678),
     (-.214,.25,.654),(.214,.25,.654),(.14,.39,.652),(0,.425,.654),(-.14,.39,.652)],
     [(0,1,2,3,4),(9,8,7,6,5),(0,5,6,1),(1,6,7,2),(2,7,8,3),(3,8,9,4),(4,9,5,0)],carbon,.002)
box('FootwellShadow',(0,.27,.32),(.40,.40,.025),rubber)
mesh('LowerDashLining',[(-.227,.173,.462),(.227,.173,.462),(.218,-.06,.31),(-.218,-.06,.31),
     (-.227,.195,.462),(.227,.195,.462),(.218,-.038,.31),(-.218,-.038,.31)],
     [(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],carbon,.002)
for side in (-1,1):
    mesh('DashShoulder',[(side*.204,.17,.478),(side*.283,-.055,.50),(side*.272,-.04,.65),(side*.221,.18,.697),
         (side*.204,.215,.478),(side*.283,-.005,.50),(side*.272,.01,.65),(side*.221,.225,.697)],
         [(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],carbon,.002)
# Live screen fits the open aperture; no hidden face behind the LCD.
def instrument_outline(width, height, radius):
    return [(x,z+.58) for x,z in rounded_loop(width,height,radius)]


ring('InstrumentHousing',instrument_outline(.450,.240,.018),instrument_outline(.393,.191,.009),.185,.239,carbon,.003)
ring('InstrumentSatinBezel',instrument_outline(.432,.222,.011),instrument_outline(.365,.179,.006),.176,.190,dark_metal,.0014)
ring('InstrumentScreenSeal',instrument_outline(.366,.180,.006),instrument_outline(.358,.172,.004),.176,.181,rubber,.0006)
box('InstrumentSunHood',(0,.202,.701),(.344,.085,.013),carbon,.0045)
box('InstrumentBrow',(0,.176,.692),(.401,.024,.010),dark_metal,.003)
for side in (-1,1):
    box('CarbonReturn',(side*.212,.179,.638),(.031,.028,.096),carbon,.002)
    for z in (.479,.679):
        screw(side*.192,.176,z)

# The switch plate bolts onto an angled return of the instrument fascia.
before_switches = set(bpy.context.scene.objects)
switch_outline = [(-.018,-.064),(.015,-.064),(.018,-.060),(.018,.042),(.017,.050),
                  (.014,.055),(.008,.058),(0,.059),(-.009,.058),(-.016,.054),
                  (-.021,.048),(-.023,.041),(-.023,-.060)]
switch_count = len(switch_outline)
switch_edges = [(i,(i+1)%switch_count,(i+1)%switch_count+switch_count,i+switch_count)
                for i in range(switch_count)]
mesh('SwitchBankFace',[(x,y,z) for y in (-.009,.006) for x,z in switch_outline],
     [tuple(reversed(range(switch_count))),tuple(range(switch_count,2*switch_count))]+switch_edges,dark_metal,.0016)
# Turned toggle hardware. Negative local Y projects towards the driver.
rod('IgnitionWasher',(0,-.009,.042),(0,-.010,.042),.010,rubber,32,.0003)
rod('IgnitionLockNut',(0,-.010,.042),(0,-.013,.042),.0087,metal,6,.0005)
rod('IgnitionBezel',(0,-.013,.042),(0,-.015,.042),.0070,metal,28,.00055)
rod('IgnitionBoot',(0,-.015,.042),(0,-.017,.042),.0056,rubber,24)
rod('ToggleSocket',(0,-.017,.042),(0,-.018,.042),.0037,dark_metal,20)
tip = Vector((-.007,-.031,.052))
rod('IgnitionToggle',(0,-.017,.042),tip,.00225,metal,20)
bpy.ops.mesh.primitive_uv_sphere_add(segments=16,ring_count=8,radius=.0032,location=tip)
cap = bpy.context.object
cap.name = 'ToggleCap'
finish(cap,metal)
for poly in cap.data.polygons:
    poly.use_smooth = True
label('IGN',(0,-.0095,.024),.0075)
label('FUEL MIX',(-.0025,-.0095,.014),.0075,mix_ink)

# Bring the fixed scale close to the pointer to minimise parallax from the seat.
mx, mz = -.0025, -.004
rod('MixHousing',(mx,-.009,mz),(mx,-.015,mz),.0185,rubber,48)
rod('MixBezel',(mx,-.015,mz),(mx,-.017,mz),.0182,metal,48,.0004)
rod('MixScale',(mx,-.017,mz),(mx,-.0178,mz),.0175,dark_metal,48,.0002)
for mark, degrees in [('N',-60),('L',0),('XL',60)]:
    angle = math.radians(degrees)
    x, z = math.sin(angle), math.cos(angle)
    label(mark,(mx+.0136*x,-.0181,mz+.0136*z-.0021),.0064,mix_ink)
label('RESET',(0,-.0095,-.0325),.007)
rod('ResetGasket',(0,-.009,-.043),(0,-.011,-.043),.0102,rubber,28)
rod('ResetCollar',(0,-.011,-.043),(0,-.014,-.043),.0095,dark_metal,28)
rod('ResetButton',(0,-.014,-.043),(0,-.025,-.043),.0082,red,32,.001)
for z in (-.054,.042):
    screw(.014,-.009,z)
switch_pose = Matrix.Translation(Vector((-.187,.083,.580))) @ Matrix.Rotation(.19,4,'Z') @ Matrix.Rotation(-.14,4,'X')
bpy.context.view_layer.update()
for obj in set(bpy.context.scene.objects)-before_switches:
    obj.matrix_world = switch_pose @ obj.matrix_world

# Local -Y becomes the driver's +Z axis in Godot. Start at Normal.
mount = bpy.data.objects.new('FuelMixMount',None)
bpy.context.collection.objects.link(mount)
mount.matrix_world = switch_pose @ Matrix.Translation((mx,-.0178,mz))
mix_pivot = bpy.data.objects.new('FuelMixPivot',None)
bpy.context.collection.objects.link(mix_pivot)
mix_pivot.parent = mount
mix_pivot.rotation_euler.y = math.radians(-60)
grip_steps = 72
grip_vertices = []
profile = [(-.0001,.0086,0),(-.0007,.0094,.0007),(-.0032,.0094,.0007),
           (-.0037,.0086,0),(-.0037,.0077,0),(-.0034,.0074,0)]
for depth, radius, groove in profile:
    for i in range(grip_steps):
        angle = math.tau*i/grip_steps
        r = radius-groove*(i%2)
        grip_vertices.append((r*math.cos(angle),depth,r*math.sin(angle)))
grip_faces = [(k+i,k+(i+1)%grip_steps,k+grip_steps+(i+1)%grip_steps,k+grip_steps+i)
              for k in range(0,(len(profile)-1)*grip_steps,grip_steps) for i in range(grip_steps)]
grip_faces += [tuple(reversed(range(grip_steps))),tuple(range(len(grip_vertices)-grip_steps,len(grip_vertices)))]
mesh('FuelMixGrip',grip_vertices,grip_faces,rubber).parent = mix_pivot
box('FuelMixIndex',(0,-.0038,.004),(.0027,.0009,.0095),amber,.00025).parent = mix_pivot
switch_return = [switch_pose @ Vector((.017,-.004,.032)), switch_pose @ Vector((.018,-.004,-.052)),
                 Vector((-.211,.178,.493)), Vector((-.211,.178,.608))]
mesh('SwitchBankFasciaReturn',switch_return+[p+Vector((0,.022,0)) for p in switch_return],
     [(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],dark_metal,.002)

# Right shift pedestal carries a slotted, countersunk gate and seals the opening below it.
before_shifter = set(bpy.context.scene.objects)
box('ShiftPedestal',(.003,0,-.027),(.046,.124,.047),carbon,.005)
outer = rounded_loop(.046,.130,.009)
slot = rounded_loop(.020,.090,.0095)
gate = ring('ShiftSlotInner',outer,slot,.001,-.004,dark_metal,.0007)
gate.rotation_euler.x = math.pi/2
gate = ring('ShiftGatePlate',rounded_loop(.044,.128,.009),slot,.004,0,metal,.001)
gate.rotation_euler.x = math.pi/2
box('ShiftGaiter',(0,0,-.007),(.025,.099,.005),rubber,.0018)
for y in (-.031,-.017,.017,.031):
    box('ShiftGaiterFold',(0,y,-.004),(.019,.003,.004),rubber,.0013)
for x in (-.016,.016):
    for y in (-.053,.053):
        rod('GateFastener',(x,y,.004),(x,y,.006),.0029,dark_metal,12)
        box('GateFastenerSlot',(x,y,.0062),(.0032,.0007,.00045),metal,0)
shift_pose = Matrix.Translation(Vector((.188,.029,.565))) @ Matrix.Rotation(-.14,4,'X')
bpy.context.view_layer.update()
for obj in set(bpy.context.scene.objects)-before_shifter:
    obj.matrix_world = shift_pose @ obj.matrix_world
pivot = bpy.data.objects.new('GearLeverPivot',None)
bpy.context.collection.objects.link(pivot)
pivot.location = shift_pose @ Vector((0,0,-.004))
shaft = rod('GearLeverShaft',pivot.location,(.179,.042,.639),.0045,metal,20)
bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=16,radius=.0155,location=(.179,.042,.644))
knob = bpy.context.object
knob.name = 'GearLeverKnob'
finish(knob,rubber)
for poly in knob.data.polygons: poly.use_smooth = True
bpy.context.view_layer.update()
for obj in (shaft,knob):
    world = obj.matrix_world.copy()
    obj.parent = pivot
    obj.matrix_world = world
for side in (-1,1):
    side_pad(side)
    side_loom(side)
    upper_links(side)
switch_leads()


def bake_contacts():
    # Short cosine-weighted rays give the static parts their local contact
    # shadows without a screen-space pass. Exclude both moving controls.
    bpy.context.view_layer.update()
    objects = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.parent is None]
    vertices, faces = [], []
    for obj in objects:
        start = len(vertices)
        vertices.extend(obj.matrix_world @ v.co for v in obj.data.vertices)
        faces.extend([start+i for i in p.vertices] for p in obj.data.polygons)
    tree = BVHTree.FromPolygons(vertices,faces)
    rays = []
    for i in range(40):
        radius = math.sqrt((i+.5)/40)
        angle = math.pi*(3-math.sqrt(5))*i
        rays.append(Vector((math.cos(angle)*radius,math.sin(angle)*radius,math.sqrt(1-radius**2))))
    for obj in objects:
        colors = obj.data.color_attributes.new(name='Contact',type='FLOAT_COLOR',domain='POINT')
        obj.data.color_attributes.active_color_index = 0
        normal_matrix = obj.matrix_world.to_3x3().inverted().transposed()
        for v in obj.data.vertices:
            normal = (normal_matrix @ v.normal).normalized()
            origin = obj.matrix_world @ v.co + normal*.00035
            rotate = normal.to_track_quat('Z','Y')
            occlusion = 0.
            for ray in rays:
                distance = tree.ray_cast(origin,rotate @ ray,.10)[3]
                if distance is not None:
                    occlusion += 1-distance/.10
            visibility = max(.20,1-occlusion/len(rays))
            if obj.name == 'LowerDashLining':
                visibility *= .12
            elif obj.name == 'ResetButton' and normal.y < -.8:
                visibility *= .58
            colors.data[v.index].color = (visibility,visibility,visibility,1)


bake_contacts()
deflector()
# Batch static meshes by material, keeping moving controls and paint isolated.
for mat in (carbon,paint,rubber,metal,dark_metal,ink,mix_ink,red,foam,loom,loom_light):
    group = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.parent is None and o.data.materials[0] == mat]
    if not group: continue
    bpy.ops.object.select_all(action='DESELECT')
    for obj in group: obj.select_set(True)
    bpy.context.view_layer.objects.active = group[0]
    if len(group) > 1:
        bpy.ops.object.join()
    group[0].name = mat.name+'Assembly'
bpy.ops.object.select_all(action='SELECT')
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'source_art/vehicles/open_wheel/cockpit.blend'))
bpy.ops.export_scene.gltf(filepath=str(ROOT/'content/vehicles/open_wheel/models/cockpit.glb'),
                          export_format='GLB',use_selection=True,export_vertex_color='ACTIVE')
print('COCKPIT BUILT: wheel-free tub, instrument housing, padded sidewalls, switch bank and gated lever.')
