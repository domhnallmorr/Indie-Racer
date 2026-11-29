"""Build the metre-scale 2001 Aurora study with Blender's background Python."""
import math
from pathlib import Path
import bpy
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
OUT = Path(__file__).resolve().parents[1] / "content/vehicles/pace_car/aurora.glb"
# Design coordinates: lateral, longitudinal (positive aft), height.
def xyz(p):
    return (p[0], -p[1], p[2])

def material(name, color, rough=.45, metal=0, alpha=1):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Alpha"].default_value = alpha
    return m

paint = material("Porcelain white", (.80,.78,.74), .27, .15)
scarlet = material("Speedway vermilion", (.55,.017,.012), .28, .19)
ink = material("Midnight graphite", (.018,.024,.033), .36)
seal = material("Graphite seals", (.019,.022,.024), .54)
glass = material("Solar glass", (.075,.12,.14), .15,.32,.77)
trim = material("Shadow lines", (.066,.071,.072))
rubber = material("Tyre rubber", (.023,.025,.026), .78)
alloy = material("Machined alloy", (.56,.58,.59), .27,.68)
rotor = material("Brake steel", (.14,.15,.15), .49,.55)
red = material("Ruby tail lens", (.36,.012,.018), .21,.22)
lens = material("Headlamp silver", (.64,.72,.75), .18,.46)
amber = material("Amber optics", (.78,.28,.018), .25,.18)
cloth = material("Charcoal upholstery", (.088,.092,.095), .85)
groups = {}

def grid(mat, rows, normal, group="Shell"):
    """Accumulate connected quads; orient faces toward the visible surface."""
    vs, fs = groups.setdefault((group, mat), ([], []))
    offset = len(vs)
    width = len(rows[0])
    vs.extend(xyz(p) for row in rows for p in row)
    for j in range(len(rows)-1):
        for i in range(width-1):
            a = offset + j*width+i
            face = [a,a+1,a+width+1,a+width]
            p,q,r = (Vector(vs[k]) for k in face[:3])
            if (q-p).cross(r-p).dot(Vector(xyz(normal))) < 0:
                face.reverse()
            fs.append(face)

def seq(a,b,n):
    return [a+(b-a)*i/n for i in range(n+1)]

def lerp(a,b,t):
    return a+(b-a)*t

def profile(stations, s):
    # Cubic Hermite interpolation through measured or hand-fitted stations.
    for i,(b,h) in enumerate(stations[1:]):
        a,g = stations[i]
        if s <= b:
            left = stations[max(0,i-1)]
            right = stations[min(len(stations)-1,i+2)]
            t = (s-a)/(b-a)
            m = (h-left[1])/(b-left[0])*(b-a)
            n = (right[1]-g)/(right[0]-a)*(b-a)
            return lerp(g,h,t*t*(3-2*t))+t*(1-t)*(m*(1-t)-n*t)
    return stations[-1][1]

def oval(name, at, radii, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, location=xyz(at))
    ob = bpy.context.object
    ob.name, ob.scale = name,radii
    ob.data.materials.append(mat)
    for f in ob.data.polygons:
        f.use_smooth = True

def line(name, points, radius, mat):
    c = bpy.data.curves.new(name, "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution = "3D", radius, 2
    sp = c.splines.new("POLY")
    sp.points.add(len(points)-1)
    for pt,p in zip(sp.points,points):
        pt.co = (*xyz(p),1)
    ob = bpy.data.objects.new(name,c)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(mat)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.convert(target="MESH")
    ob.select_set(False)

L = 2.5311
AXLE = 1.42494
TYRE = .34515
ends = [-L,-2.25,-1.45,-.65,.5,1.5,2.2,L]
widths = list(zip(ends,[.85,.891,.926,.921,.92,.925,.905,.86]))
heights = list(zip(ends,[.728,.79,.885,.946,.967,.984,.963,.89]))
def width(s): return profile(widths,s)
def deck(s): return profile(heights,s)
def sweep(s,u):
    corner_setback = .46 if s < 0 else .34
    return s-math.copysign(corner_setback*(abs(s)/L)**6*abs(u)**3,s)
def end_round(t):
    # Recess the upper nose and the lower valance around the bumper crest.
    return .072*(max(0,(t-.57)/.43)**2) + .062*(max(0,(.42-t)/.42)**2)

def side_width(t):
    return profile([(0,.92),(.12,.958),(.45,.992),(.72,1),(.91,.989),(1,.96)],t)

def panel_s(s,u,t):
    # Pinch the lower front corners inward below the bumper highlight.
    recess = end_round(t)
    if s < 0:
        recess += .116 * (1-t)**2 * (.4 + .6*abs(u)**2)
    return sweep(s,u)-math.copysign(recess*(abs(s)/L)**7,s)

def top(s,u):
    return (width(s)*u*.96, panel_s(s,u,1), deck(s)-.043*abs(u)**2)

ss = sorted(set(seq(-L,L,160) + [a+.39*math.cos(t) for a in (-AXLE,AXLE) for t in seq(0,math.pi,48)]))
grid(paint,[[top(s,u) for u in seq(-1,1,32)] for s in ss], (0,0,1))
def bottom(s):
    dz = min(abs(s-AXLE),abs(s+AXLE))
    if dz <= .39:
        return TYRE+math.sqrt(max(0,.39**2-dz**2))
    return lerp(.225,TYRE,max(0,1-(dz-.39)/.043))
def sidepoint(sign,s,t):
    x = side_width(t)
    return (sign*width(s)*x,panel_s(s,1,t),lerp(bottom(s),deck(s)-.043,t))

def stripe_limits(s):
    # The sweep crosses the doors and climbs over the rear wheel.
    rise = max(0,min(1,(s+.72)/2.43))
    rise = rise*rise*(3-2*rise)
    width_factor = max(0,min(1,(s+1.18)/.45,(2.49-s)/.63))
    width_factor *= width_factor*(3-2*width_factor)
    low = .29+.48*rise
    return low, low+(.13-.01*rise)*width_factor

def side_parameter(s, height):
    return max(0,min(1,(height-bottom(s))/(deck(s)-.043-bottom(s))))

def side_at_height(sign,s,height,offset=0):
    x,y,z = sidepoint(sign,s,side_parameter(s,height))
    return x+sign*offset,y,z

def lettering(name, text, size, mat, project):
    # Map the glyph outlines onto the stamped panels in body coordinates.
    font = bpy.data.curves.new(name, "FONT")
    font.body = text
    font.align_x, font.align_y = "CENTER", "CENTER"
    font.size, font.shear, font.space_character = size, .12, 1.04
    obj = bpy.data.objects.new(name, font)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    for vert in obj.data.vertices:
        vert.co = xyz(project(vert.co.x, vert.co.y))
    obj.data.materials.append(mat)
    obj.select_set(False)

for sign in (-1,1):
    # Share boundaries with both paint colours so the stripe cannot z-fight.
    boundaries = []
    for station in ss:
        low,high = stripe_limits(station)
        boundaries.append([0, side_parameter(station,low-.16*(high-low)),
                           side_parameter(station,low-.075*(high-low)), side_parameter(station,low),
                           side_parameter(station,high), 1])
    for i,mat in enumerate([paint,ink,paint,scarlet,paint]):
        rows = [[sidepoint(sign,s,t) for t in seq(edges[i],edges[i+1],8)]
                for s,edges in zip(ss,boundaries)]
        grid(mat,rows,(sign,0,0))
    lettering("Door legend","PACE CAR",.211,ink,
              lambda x,y:side_at_height(sign,-.405-sign*x,.656+y,.006))
    grid(seal,[[(sign*.64,panel_s(s,1,0),bottom(s)+.006),sidepoint(sign,s,0)] for s in ss],(0,0,-1))
    # Door shut lines follow the stamped surface and turn over the rear arch.
    for lower,upper in [(-1.015,-.99),(.15,.225),(.974,1.30)]:
        pts = [sidepoint(sign,lerp(lower,upper,t**1.7),t) for t in seq(.10,1,40)]
        line("Door shut",pts,.0045,trim)
    for s in (.055,1.105):
        x,y,z=sidepoint(sign,s,.83)
        oval("Handle pocket",(x,y,z),(.014,.103,.027),trim)
        oval("Pull handle",(x+sign*.011,y,z+.007),(.019,.083,.016),paint)
    line("Rocker return",[sidepoint(sign,s,.12) for s in seq(-.99,.99,50)],.008,paint)
    line("Bonnet shut",[top(lerp(-L,-1.22,t),sign*lerp(.52,.90,t)) for t in seq(0,1,48)],.004,trim)
    line("Deck shut",[top(s,sign*.77) for s in seq(1.65,L,30)],.004,trim)

# Rounded bumper faces. Lamp and intake patches share this exact curved surface.
def fascia(end,u,t,offset=0):
    s = end*L
    w = width(s)
    h = deck(s)-.043*abs(u)**2
    return (w*u*side_width(t), panel_s(s,u,t)+end*offset, lerp(.225,h,t))
for end in (-1,1):
    grid(paint,[[fascia(end,u,t) for u in seq(-1,1,64)] for t in seq(0,1,20)],(0,end,0))
    def patch(mat,u0,u1,lo,hi,offset):
        grid(mat,[[fascia(end,u,lerp(lo(u),hi(u),v),offset) for u in seq(u0,u1,32)] for v in seq(0,1,5)],(0,end,0))
    for sign in (-1,1):
        if end == -1:
            low = lambda u:.62+.18*abs(u)**1.6
            high = lambda u:.76+.22*abs(u)
            patch(seal,sign*.28,sign*.99,low,high,.004)
            patch(lens,sign*.30,sign*.966,lambda u:low(u)+.012,lambda u:high(u)-.012,.007)
            patch(amber,sign*.9,sign*.962,lambda u:low(u)+.016,lambda u:high(u)-.015,.009)
            for i in (.43,.58,.73):
                p = fascia(end,sign*i,(low(i)+high(i))/2,.013)
                oval("Projector optic",p,(.043,.012,.026),alloy)
            patch(seal,sign*.027,sign*.65,lambda u:.223+.045*u*u,lambda u:.39-.09*u*u,.005)
            for v in (.272,.322):
                patch(trim,sign*.04,sign*.62,lambda u:v,lambda u:v+.009,.007)
            patch(lens,sign*.73,sign*.90,lambda u:.26,lambda u:.34,.005)
        else:
            patch(red,sign*.23,sign*.998,lambda u:.57+.085*abs(u),lambda u:.84+.105*abs(u),.006)
            patch(lens,sign*.24,sign*.36,lambda u:.60,lambda u:.66,.009)
    if end == -1:
        # Full-width lower break line accentuates the rolled bumper corners.
        patch(trim,-.93,.93,lambda u:.167+.024*u*u,lambda u:.181+.024*u*u,.004)
    if end == 1:
        patch(scarlet,-1,1,lambda u:.15+.023*u*u,lambda u:.395+.028*u*u,.005)
        lettering("Rear legend","PACE CAR",.126,paint,
                  lambda x,y:fascia(1,x/(width(L)*.975),.28+y/(deck(L)-.225),.014))
        patch(trim,-.22,.22,lambda u:.435,lambda u:.72,.004)
        patch(alloy,-.18,.18,lambda u:.46,lambda u:.675,.006)

# Upper edge of side glazing, at stations from cowl to deck.
cabin=[(-1.29,.898,.77),(-1.03,1.045,.747),(-.73,1.225,.705),(-.49,1.335,.668),(-.28,1.376,.652),(.05,1.396,.648),(.45,1.394,.65),(.68,1.369,.666),(.90,1.315,.687),(1.14,1.213,.714),(1.42,1.07,.752),(1.66,.949,.778)]
roof_h=[(s,h) for s,h,w in cabin]
roof_w=[(s,w) for s,h,w in cabin]
def upper(s,u):
    curve = math.sin(math.pi*(s+1.29)/2.95)
    return (u*profile(roof_w,s),s-.105*(1-u*u)*math.cos(math.pi*(s+1.29)/2.95),profile(roof_h,s)+(.028+.015*curve)*(1-u*u))
def sideglass(sign,s,t):
    u=upper(s,sign)
    return (lerp(sign*.849,u[0],t)+sign*.012*math.sin(math.pi*t),s,lerp(deck(s)-.033,u[2],t))
for a,b,mat in [(-1.29,-1.24,seal),(-1.24,-.51,glass),(-.51,-.492,seal),(-.492,.76,paint),(.76,.78,seal),(.78,1.57,glass),(1.57,1.59,seal),(1.59,1.66,paint)]:
    for left,right,m in [(-1,-.946,paint),(-.946,-.927,seal if mat==glass else mat),(-.927,.927,mat),(.927,.946,seal if mat==glass else mat),(.946,1,paint)]:
        grid(m,[[upper(s,u) for u in seq(left,right,12)] for s in seq(a,b,16)],(0,0,1))
for sign in (-1,1):
    for a,b,m in [(-1.29,-1.075,paint),(-1.075,.16,glass),(.16,.233,seal),(.233,1.105,glass),(1.105,1.13,seal),(1.13,1.35,glass),(1.35,1.66,paint)]:
        for lo,hi,mat in [(0,.037,seal),(.037,.95,m),(.95,1,paint)]:
            grid(mat,[[sideglass(sign,s,t) for t in seq(lo,hi,5)] for s in seq(a,b,20)],(sign,0,0))
    line("Mirror stalk",[(sign*.83,-.865,.96),(sign*.94,-.86,.999)],.026,seal)
    oval("Aero mirror",(sign*.94,-.845,1.012),(.115,.108,.056),paint)
    oval("Mirror glass",(sign*.94,-.762,1.014),(.084,.018,.038),rotor)
    for s in (.09,.89):
        oval("Seat back",(sign*.40,s-.015,.954),(.219,.106,.194),cloth)
        oval("Seat headrest",(sign*.40,s,1.122),(.139,.087,.106),cloth)

# Turned tyre sidewalls, wheel lips, discs and six individual tapered alloy spokes.
for sign in (-1,1):
    for axle in (-AXLE,AXLE):
        def wp(x,r,a):
            return (sign*(.79121+x),axle+r*math.sin(a),TYRE+r*math.cos(a))
        def lathe(mat,section):
            for (x,r),(nx,nr) in zip(section,section[1:]):
                grid(mat,[[wp(d,rad,a) for d,rad in [(x,r),(nx,nr)]] for a in seq(0,2*math.pi,72)],(sign*(nr-r),0,0) if abs(nr-r)>.001 else (0,0,0))
        lathe(rubber,[(-.115,.216),(-.117,.305),(-.103,.334),(-.083,TYRE),(.083,TYRE),(.103,.334),(.117,.305),(.112,.246),(.103,.216)])
        lathe(alloy,[(.095,.191),(.112,.20),(.109,.218),(.10,.222)])
        lathe(rotor,[(.057,.04),(.057,.17)])
        lathe(alloy,[(.117,.001),(.117,.060),(.109,.077)])
        for a in seq(0,2*math.pi,6)[:-1]:
            grid(alloy,[[wp(x,r,a+offset+w*t) for t in seq(-1,1,6)] for r,x,w,offset in [(.053,.115,.45,0),(.105,.108,.22,.045),(.164,.095,.155,.105),(.204,.105,.19,.13)]],(sign,0,0))
        for a in seq(0,2*math.pi,5)[:-1]:
            oval("Lug",wp(.121,.043,a),(.006,.009,.009),rotor)

# Compact beacon, with independently addressable amber lenses.
def rounded(name, at, size, radius, mat):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(at))
    ob = bpy.context.object
    ob.name, ob.dimensions = name, size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    edge = ob.modifiers.new("Radiused edges", "BEVEL")
    edge.width, edge.segments = radius, 5
    bpy.ops.object.modifier_apply(modifier=edge.name)
    normals = ob.modifiers.new("Face normals","WEIGHTED_NORMAL")
    bpy.ops.object.modifier_apply(modifier=normals.name)
    ob.data.materials.append(mat)

rounded("Beacon foot",(0,.12,1.449),(.66,.14,.054),.019,seal)
rounded("Beacon plinth",(0,.12,1.485),(1.03,.252,.043),.021,trim)
for sign,name in [(-1,"BeaconLeft"),(1,"BeaconRight")]:
    rounded(name,(sign*.251,.12,1.533),(.496,.24,.075),.036,amber)

for (name,mat),(verts,faces) in groups.items():
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    ob = bpy.data.objects.new(name+" "+mat.name,mesh)
    bpy.context.collection.objects.link(ob)
    mesh.materials.append(mat)
    for face in mesh.polygons:
        face.use_smooth = True

bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True)
