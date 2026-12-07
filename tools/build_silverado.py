"""Build the 2001 Silverado 2500HD short-box safety pickup with Blender in background mode."""
from math import cos, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parents[1] / "content/vehicles/safety_crew/silverado.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, rgb, rough=.42, metallic=0, alpha=1):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Alpha"].default_value = alpha
    return mat


paint = material("Fleet white", (.83, .84, .80), .29, .12)
red = material("Safety vermilion", (.60, .020, .013), .32)
dark = material("Charcoal moulding", (.023, .028, .031), .58)
rubber = material("Rubber", (.012, .015, .017), .83)
silver = material("Polished metal", (.62, .66, .69), .23, .60)
steel = material("Brushed aluminium", (.36, .41, .45), .40, .52)
glass = material("Smoked blue glass", (.087, .18, .235), .17, .23, .72)
lamp = material("Fluted clear lens", (.72, .81, .83), .19, .30)
amber = material("Amber lens", (.99, .30, .014), .25)
ruby = material("Stop lens", (.49, .013, .013), .24)
gold = material("Bowtie gold", (.78, .45, .07), .31, .42)


# Design axes are lateral, longitudinal (positive aft), and height, in metres.
def xyz(p):
    return (p[0], -p[1], p[2])


def surface(name, points, faces, mat, smooth=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([xyz(p) for p in points], [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    for face in mesh.polygons:
        face.use_smooth = smooth
    return obj


def sheet(name, rows, normal, mat, smooth=True):
    cols = len(rows[0])
    pts = [p for row in rows for p in row]
    faces = []
    for j in range(len(rows)-1):
        for i in range(cols-1):
            a = j*cols+i
            face = [a, a+1, a+cols+1, a+cols]
            p, q, r = (Vector(xyz(pts[k])) for k in face[:3])
            if (q-p).cross(r-p).dot(Vector(xyz(normal))) < 0:
                face.reverse()
            faces.append(face)
    return surface(name, pts, faces, mat, smooth)


def block(name, center, size, mat, bevel=.015):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(center))
    obj = bpy.context.object
    obj.name, obj.dimensions = name, size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mod = obj.modifiers.new("Rounded stamping", "BEVEL")
    mod.width, mod.segments = bevel, 3
    bpy.ops.object.modifier_apply(modifier=mod.name)
    normal = obj.modifiers.new("Face normals", "WEIGHTED_NORMAL")
    bpy.ops.object.modifier_apply(modifier=normal.name)
    obj.data.materials.append(mat)
    return obj


def cylinder(name, start, end, radius, mat, sides=24):
    a, b = Vector(xyz(start)), Vector(xyz(end))
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius, depth=(b-a).length,
                                        location=(a+b)/2)
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler = (b-a).to_track_quat("Z", "Y").to_euler()
    obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = len(poly.vertices) == 4


def steps(start, end, count):
    return [start + (end-start)*i/count for i in range(count+1)]


def legend(text, size, pos, right, mat):
    font = bpy.data.curves.new(text, "FONT")
    font.body, font.size = text, size
    font.align_x, font.align_y = "CENTER", "CENTER"
    font.shear = .12
    obj = bpy.data.objects.new(text, font)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    for vert in obj.data.vertices:
        u, v = vert.co.x, vert.co.y
        vert.co = xyz((pos[0]+u*right[0], pos[1]+u*right[1], pos[2]+v))
    obj.data.materials.append(mat)


FRONT, REAR = -1.82, 1.825  # GM 143.5-inch wheelbase
bed_start, bed_end = .82, 2.80
block("Frame", (0, 0, .54), (1.26, 5.40, .24), dark)

# Longitudinal skin stations follow the wheel openings up and around the tyres.
def sill(z):
    d = min(abs(z-FRONT), abs(z-REAR))
    return .445 + sqrt(max(0, .475**2-d**2))


def halfwidth(z):
    return .981 - .09*max(0, (-2.40-z)/.35)**2 - .035*max(0, (z-2.55)/.25)**2


def shoulder(z):
    return 1.285 - .105*max(0, (-1.28-z)/1.49) - .025*max(0, (z-.8)/2.0)


def skin(side, z, h):
    # Convex shoulder, tucked rocker and slightly proud wheel-arch stamping.
    tuck = .058*max(0, (.70-h)/.26) + .043*max(0, (h-1.17)/.12)**2
    axle_dist = min(abs(z-FRONT), abs(z-REAR))
    flare = .026*max(0, 1-abs(sqrt(axle_dist**2+(h-.445)**2)-.49)/.105)
    return (side*(halfwidth(z)-tuck+flare), z, h)


for side in (-1, 1):
    for start, end in [(-2.76, .793), (bed_start, bed_end)]:
        stations = sorted(set(steps(start, end, 66) + [axle+.475*cos(a)
            for axle in (FRONT, REAR) for a in steps(0, pi, 22) if start < axle+.475*cos(a) < end]))
        def heights(z):
            return [sill(z), max(.68, sill(z)+.012), .963, .979, 1.001, 1.142, 1.17, shoulder(z)]
        for j, mat in enumerate([paint, paint, dark, paint, red, paint, paint]):
            sheet("Fleet body", [[skin(side, z, h) for h in heights(z)[j:j+2]] for z in stations],
                  (side, 0, 0), mat)
        sheet("Wheelhouse return", [[skin(side, z, sill(z)), (side*.69, z, sill(z)+.012)]
              for z in stations], (0, 0, -1), dark)
    for axle in (FRONT, REAR):
        # A formed lip catches light all along the opening, including the vertical ends.
        arch = []
        for a in steps(0,pi,32):
            row = []
            for rad, offset in [(.475,.002),(.483,.022),(.512,.030),(.540,.002)]:
                z, h = axle+rad*cos(a), .445+rad*sin(a)
                row.append((skin(side,z,h)[0]+side*offset,z,h))
            arch.append(row)
        sheet("Wheel arch moulding", arch, (side,0,0), paint)
    for z in (-1.18, .03, .77):
        sheet("Door shut", [[(skin(side,z+offset,h)[0]+side*.002,z+offset,h) for offset in (-.005,.005)]
              for h in steps(sill(z)+.023, shoulder(z)-.014, 14)], (side,0,0), dark)
    block("Door pull", (side*.982,-.11,1.202), (.035,.15,.047), dark)
    block("Nerf step", (side*.942,-.22,.396), (.17,1.84,.073), dark, .032)
    legend("TRACK SAFETY", .146, (side*.987,-.54,1.071), (0,-side), paint)
    legend("01", .175, (side*.986,2.49,1.071), (0,-side), paint)

# Rounded hood with a raised centre and downturned nose.
us = steps(-1, 1, 28)
def hood(z, u):
    w = abs(u)
    crown = .041*(1-w*w) + .067*max(0, min(1, (.78-w)/.16))
    return (u*abs(skin(1,z,shoulder(z))[0]), z,
            shoulder(z)+crown*(.72+.28*(z+2.76)/1.49))
sheet("HD power dome", [[hood(z,u) for u in us] for z in steps(-2.76,-1.245,24)], (0,0,1), paint)


# Sweep window openings over a raked windshield and the rear quarter-light.
def cab(u, v, end):
    w = .946-.113*v
    z = (-1.29+.49*v if end == -1 else .782-.069*v) - end*.067*abs(u)**4
    return (w*u, z, 1.277+.641*v + .046*(1-u*u)*v)


for end in (-1, 1):
    def cabpane(ua, ub, va, vb, mat):
        sheet("Cab glazing", [[cab(u,v,end) for u in steps(ua,ub,16)] for v in (va,vb)],
              (0,end,.25),mat)
    for va,vb,limit,edge in [(0,.075,0,paint),(.075,.105,.92,dark),(.105,.895,.925,glass),
                              (.895,.925,.92,dark),(.925,1,0,paint)]:
        if limit:
            cabpane(-limit,limit,va,vb,edge)
            for s in (-1,1):
                cabpane(s*limit,s*.945,va,vb,dark)
                cabpane(s*.945,s,va,vb,paint)
        else:
            cabpane(-1,1,va,vb,edge)


def sidecab(side,t,v):
    x,zf,y = cab(side,v,-1)
    zr = cab(side,v,1)[1]
    return (x,zf+(zr-zf)*t,y)


for side in (-1,1):
    for va,vb in zip([0,.075,.105,.90,.925],[.075,.105,.90,.925,1]):
        bands = [(0,.035,paint),(.035,.055,dark),(.055,.61,glass),(.61,.65,dark),
                 (.65,.91,glass),(.91,.935,dark),(.935,1,paint)]
        for ta,tb,mat in bands:
            if va == 0 or va >= .925:
                mat = paint
            elif va != .105 and mat == glass:
                mat = dark
            sheet("Extended cab", [[sidecab(side,t,v) for t in (ta,tb)] for v in (va,vb)],
                  (side,0,.1),mat)
    cylinder("Mirror stalk",(side*.94,-1.008,1.34),(side*1.085,-.997,1.43),.034,dark)
    block("Door mirror",(side*1.083,-.997,1.454),(.232,.147,.168),dark,.045)
    block("Mirror face",(side*1.083,-.925,1.454),(.19,.012,.127),silver)
    for z in (-.20,.49):
        block("Seat back",(side*.45,z,1.32),(.43,.17,.43),dark,.08)
        block("Headrest",(side*.45,z,1.60),(.23,.135,.15),dark,.05)
block("Cowl", (0,-1.08,1.285),(1.74,.43,.10),dark,.04)
for side in (-1,1):
    sheet("Window ledge", [[skin(side,z,shoulder(z)),(side*.932,z,1.278)]
          for z in steps(-1.25,.785,20)],(0,0,1),paint)
    cylinder("Wiper arm",(side*.59,-1.236,1.348),(side*.23,-1.237,1.378),.009,dark,8)
    cylinder("Wiper blade",(side*.40,-1.232,1.383),(side*.04,-1.242,1.373),.012,dark,8)
block("Instrument panel",(0,-.998,1.289),(1.68,.35,.16),dark,.063)
sheet("Crowned roof", [[cab(u,1,end) for u in us] for end in (-1,1)],(0,0,1),paint)
block("High stop lamp",(0,.717,1.855),(.28,.031,.061),ruby)


# Stepped early GMT800 grille and stacked reflector banks on a wraparound face.
def nose(u, h, offset=0):
    return (.925*u, -2.756+.100*abs(u)**4-offset, h)


def fascia(name, ua, ub, lo, hi, offset, mat):
    sheet(name, [[nose(u,h,offset) for u in steps(ua,ub,24)] for h in (lo,hi)], (0,-1,0),mat)


fascia("Header panel",-1,1,.55,1.181,0,paint)
sheet("Rolled hood leading edge", [[hood(-2.76,u) for u in us],
      [nose(u,1.178) for u in us]], (0,-1,.4),paint)
for side in (-1,1):
    sheet("Radiused nose corner", [[skin(side,-2.76,h),nose(side,h)]
          for h in steps(.57,1.178,12)], (side,-1,0),paint)
    block("Amber side marker",(side*.898,-2.696,1.060),(.025,.105,.074),amber)
fascia("Grille bezel",-.985,.985,.808,1.156,.013,silver)
fascia("Grille cavity",-.528,.528,.829,1.133,.018,dark)
for h in (.852,.890,.929,1.023,1.064,1.104):
    fascia("Grille rib",-.511,.511,h,h+.009,.022,steel)
for side in (-1,1):
    fascia("Headlight gasket",side*.54,side*.982,.82,1.152,.020,rubber)
    for lo,hi in [(.836,.945),(1.007,1.137)]:
        fascia("Reflector bank",side*.553,side*.947,lo,hi,.025,lamp)
        for u in (.59,.62,.72,.75,.84,.87):
            fascia("Lens fluting",side*u,side*(u+.012),lo+.012,hi-.012,.027,silver)
    fascia("Corner indicator",side*.912,side*.967,.839,.94,.030,amber)
fascia("Chrome grille bar",-.984,.984,.956,.993,.034,silver)
outline = [(-.130,.992),(-.047,.992),(-.033,1.013),(.058,1.013),(.045,.992),
           (.132,.992),(.111,.955),(.030,.955),(.014,.935),(-.074,.935),(-.059,.955),(-.15,.955)]
surface("Grille emblem",[nose(u,h,.041) for u,h in outline],[list(range(len(outline)))],gold)
block("Chrome front bumper",(0,-2.760,.696),(1.93,.205,.182),silver,.070)
block("Bumper rub strip",(0,-2.782,.785),(1.90,.160,.058),dark,.025)
block("Lower valance",(0,-2.72,.540),(1.82,.158,.165),dark,.052)

# Rolled bedside rails, steel step bumper, tailgate and individual lamp stacks.
block("Bed liner",(0,1.79,.865),(1.88,1.98,.105),dark)
for z in (bed_start, bed_end-.055):
    block("Bed bulkhead",(0,z,1.039),(1.86,.09,.444),paint)
block("Rear cross sill",(0,2.72,.785),(1.79,.13,.15),paint)
block("Tailgate applique",(0,2.800,1.068),(1.62,.022,.154),red)
block("Tailgate latch",(0,2.802,1.205),(.196,.028,.060),dark)
legend("TRACK SAFETY   01",.171,(0,2.815,1.075),(1,0),paint)
block("Rear step bumper",(0,2.809,.650),(1.95,.217,.144),silver,.049)
block("Bumper tread",(0,2.823,.732),(1.91,.218,.047),dark)
block("Plate recess",(0,2.913,.646),(.34,.017,.114),dark)
for side in (-1,1):
    block("Bed rail cap",(side*.925,1.807,1.265),(.099,1.978,.042),dark)
    block("Liner side",(side*.899,1.81,1.076),(.044,1.94,.35),dark)
    block("Rear lamp surround",(side*.88,2.761,1.04),(.163,.119,.397),dark,.034)
    for h,height,mat in [(1.157,.135,ruby),(1.040,.071,lamp),(.937,.117,ruby)]:
        block("Rear lamp",(side*.88,2.777,h),(.150,.105,height),mat,.025)


# Turned tyre shoulders and steel eight-lug rims with vent holes.
for side in (-1,1):
    for axle in (FRONT, REAR):
        def wheel(x,r,a):
            return (side*(.848+x), axle+r*sin(a), .392+r*cos(a))
        angles = steps(0,2*pi,48)
        profile = [(-.116,.205),(-.129,.291),(-.114,.36),(-.084,.392),
                   (.084,.392),(.114,.36),(.129,.291),(.112,.208)]
        for (x,r),(xx,rr) in zip(profile,profile[1:]):
            verts = [wheel(d,rad,a) for a in angles for d,rad in [(x,r),(xx,rr)]]
            faces = [[i,i+1,i+3,i+2] for i in range(0,len(verts)-2,2)]
            if side == 1:
                faces = [face[::-1] for face in faces]
            surface("Tyre casing",verts,faces,rubber,True)
        def disc(name,radius,x1,x2,mat):
            cylinder(name,wheel(x1,0,0),wheel(x2,0,0),radius,mat,48)
        disc("Rim lip",.218,.079,.116,silver)
        disc("Steel wheel dish",.195,.115,.122,steel)
        disc("Hub cap",.078,.121,.151,silver)
        for a in steps(0,2*pi,8)[:-1]:
            cylinder("Rim vent",wheel(.121,.152,a),wheel(.124,.152,a),.028,dark,16)
            cylinder("Wheel nut",wheel(.122,.096,a),wheel(.136,.096,a),.014,silver,6)

# Rescue load stays below the cab roof. Hose and bottle shapes read from behind.
block("Cross-bed locker",(0,1.090,1.207),(1.79,.48,.56),steel,.034)
block("Locker lid",(0,1.085,1.500),(1.83,.51,.050),silver)
for side in (-1,1):
    block("Paddle latch",(side*.51,1.337,1.37),(.10,.016,.051),dark)
for x in (-.62,-.32):
    cylinder("Extinguisher bottle",(x,1.79,.948),(x,1.79,1.424),.113,red)
    cylinder("Bottle shoulder",(x,1.79,1.42),(x,1.79,1.46),.083,red)
    cylinder("Valve",(x,1.79,1.455),(x,1.79,1.52),.026,gold)
    block("Carry handle",(x,1.79,1.526),(.128,.037,.031),dark)
    cylinder("Retaining strap",(x,1.79,1.22),(x,1.79,1.25),.116,steel)
for x in (.26,.68):
    block("Reel stand",(x,2.07,1.070),(.050,.36,.30),steel)
    cylinder("Spool flange",(x-.018,2.07,1.32),(x+.018,2.07,1.32),.238,red)
for x in steps(.30,.64,10):
    cylinder("Coiled hose",(x-.021,2.07,1.32),(x+.010,2.07,1.32),.201,dark)
block("Line coupling",(0,2.32,.994),(.14,.28,.15),gold,.042)
for side in (-1,1):
    block("Lightbar foot",(side*.48,-.06,1.976),(.14,.19,.08),dark)
block("Lightbar base",(0,-.06,2.026),(1.29,.24,.05),dark)
for x,name in [(-.438,"BeaconLeft"),(.438,"BeaconRight")]:
    block(name,(x,-.06,2.099),(.391,.233,.130),amber,.044)
block("Lightbar bridge",(0,-.06,2.096),(.50,.226,.102),silver,.032)

# Batch the static geometry; expose only the two lenses to the flashing controller.
bpy.ops.object.select_all(action="DESELECT")
for obj in bpy.context.scene.objects:
    if obj.name not in ("BeaconLeft","BeaconRight"):
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
bpy.ops.object.join()
bpy.context.object.name = "Silverado"
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True)
