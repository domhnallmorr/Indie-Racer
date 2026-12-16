"""Blender 5.1 -b --factory-startup --python tools/build_pit_crew.py"""
import math
import random
import sys
import wave
from array import array
from pathlib import Path
import bpy
from mathutils import Vector, Matrix

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "content/vehicles/open_wheel/pit_crew"
bpy.ops.wm.read_factory_settings(use_empty=True)
sin, cos, pi = math.sin, math.cos, math.pi
white, ink, rubber, steel, gold = "eeeae0", "191e29", "282932", "a7b3b8", "e49227"
team, stripe = "team", "stripe"
bones = {"Hips": (0,.94,0), "Chest": (0,1.04,0), "Head": (0,1.55,0)}
for side, s in (("L",-1), ("R",1)):
    for name,x,y in (("Arm",.222,1.435),("Sleeve",.222,1.12),("Hand",.222,.85),
                     ("Leg",.105,.94),("Shin",.105,.51),("Boot",.105,.095)):
        bones[name+side] = (s*x,y,0)

def blender(p):
    return p[0], -p[2], p[1]

def colour(code, value):
    rgb = {team:"ffffff", stripe:"ffffff"}.get(code, code)
    return tuple((int(rgb[i:i+2],16)/255)**2.2 * value for i in [0,2,4]) + (1,)

class Builder:
    def __init__(self):
        self.vertices, self.faces, self.data, self.weights = [], [], [], []

    def face(self, indices, tint, rough, factor=1):
        self.faces.append(indices)
        self.data.append((tint,rough,factor))

    def loft(self, bone, rows, tint, n=16, rough=.78, centre=(0,0,0), angle=0, cloth=0, arc=pi, panel=None):
        # Elliptical sections (height, half width, depth, optional fore/aft offset,
        # optional colour for the band above, optional weight to a neighbouring bone).
        first = len(self.vertices)
        step = n if arc==pi else n+1
        rotation = Matrix.Rotation(angle,3,'X')
        origin = Vector(bones[bone] if bone else (0,0,0)) + Vector(centre)
        for j,row in enumerate(rows):
            y,rx,rz = row[:3]
            dz = row[3] if len(row)>3 else 0
            weights = {bone:1}
            if len(row)>5:
                other, w = row[5]
                weights = {bone:1-w,other:w}
            for i in range(step):
                a = -arc + 2*arc*i/n
                wrinkle = cloth*(.026*sin(5*a+2*j) + .019*sin(8*a-j))
                v = Vector((rx*sin(a)*(1+wrinkle),y+cloth*.005*sin(3*a+j),dz-rz*cos(a)*(1+wrinkle)))
                self.vertices.append(blender(origin + rotation @ v))
                self.weights.append(weights)
            if j:
                start = first+(j-1)*step
                for i in range(n):
                    u,v = start+i,start+(i+1)%step
                    paint = rows[j-1][4] if len(rows[j-1])>4 else tint
                    if panel:
                        paint = panel(paint,i,j)
                    self.face([u,u+step,v+step,v],paint,rough,.89+.09*sin(j*2.7+i*.53) if cloth else 1)
        if arc==pi:
            end = first+(len(rows)-1)*step
            self.face(list(range(first,first+n)),tint,rough)
            self.face(list(range(end,end+n))[::-1],tint,rough)

    def oval(self,b,p,scale,c,rough=.65,n=10):
        x,y,z = scale
        self.loft(b,[(y*sin(a),x*cos(a),z*cos(a)) for a in (-1.47,-1.03,-.52,0,.52,1.03,1.47)],
                  c,n,rough,p)

    def box(self,b,p,size,c,rough=.65):
        x,y,z=size
        self.loft(b,[(-y/2,x*.707,z*.707),(y/2,x*.707,z*.707)],c,4,rough,p)
        # Rotate the four corners off the axes.
        for i in range(-8,0):
            a = pi/4+i*pi/2
            q = Vector(bones[b] if b else (0,0,0)) + Vector(p)
            self.vertices[i] = blender(q+Vector((x*.707*sin(a),(-1 if i<-4 else 1)*y/2,-z*.707*cos(a))))

    def finish(self,name,rig=None):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices,[],self.faces)
        mesh.update()
        obj = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        colors = mesh.color_attributes.new(name="Colour",type='FLOAT_COLOR',domain='CORNER')
        uv = mesh.uv_layers.new(name="Finish")
        for face,(c,r,f) in zip(mesh.polygons,self.data):
            face.use_smooth = len(face.vertices)==4 and face.area < .08
            for i in face.loop_indices:
                colors.data[i].color = colour(c,f)
                uv.data[i].uv = (1 if c==team else 2 if c==stripe else 0,1-r)
        if rig:
            obj.parent = rig
            obj.modifiers.new("Suit","ARMATURE").object = rig
            groups = {k:obj.vertex_groups.new(name=k) for k in bones}
            for i,weights in enumerate(self.weights):
                for k,v in weights.items():
                    groups[k].add([i],v,'REPLACE')
        return obj

def build_standby():
    """Unskinned waiting poses. Keep hand targets in sync with pit_service.gd."""
    def limb(a, b, profile, tint, sides=8):
        start = Vector(a)
        direction = Vector(b)-start
        turn = Vector((0,1,0)).rotation_difference(direction)
        first = len(m.vertices)
        m.loft(None,[(t*direction.length,r,r,0,c) for t,r,c in profile],tint,sides)
        for i in range(first,len(m.vertices)):
            x,y,z = m.vertices[i]
            m.vertices[i] = blender(start + turn @ Vector((x,z,-y)))

    def spare():
        # Revolve a continuous sidewall, tread and inset alloy rim about Z.
        for r,z,r2,z2,c in [(.15,-.11,.20,-.14,"171719"),(.20,-.14,.29,-.15,"0e0e10"),
                            (.29,-.15,.33,-.105,"141416"),(.33,-.105,.33,.105,"131315"),
                            (.33,.105,.29,.15,"141416"),(.29,.15,.15,.11,"0e0e10")]:
            first = len(m.vertices)
            for i in range(16):
                a = i*pi/8
                for radius,depth in [(r,z),(r2,z2)]:
                    m.vertices.append(blender((radius*cos(a),.89+radius*sin(a),-.48+depth)))
            for i in range(16):
                j,k = first+2*i,first+2*((i+1)%16)
                m.face([j,k,k+1,j+1],c,.77)
        m.loft(None,[(-.12,.166,.166,0,steel),(.12,.166,.166)],ink,16,.39,(0,.89,-.48),pi/2)
        m.loft(None,[(-.13,.038,.038),(.13,.038,.038)],rubber,8,.35,(0,.89,-.48),pi/2)
        for i in range(12):
            a = (i%6-2.5)*.19 + (pi if i>5 else 0)
            m.box(None,(.248*sin(a),.89+.248*cos(a),-.15),(.022,.023,.005),"aba892")

    for role in ("Guide","Gun","Probe","Lance"):
        m = Builder()
        m.loft(None,[(.84,.151,.105),(.91,.209,.14),(.983,.192,.133,0,ink),
                     (1.053,.191,.132),(1.095,.203,.141),(1.16,.192,.137,-.012),
                     (1.28,.222,.145,-.028,white),(1.295,.225,.15,-.03,stripe),
                     (1.37,.23,.15,-.037),(1.44,.242,.127,-.043),
                     (1.5,.115,.10,-.047,ink),(1.585,.091,.084,-.05)],team,12,cloth=.55)
        m.box(None,(0,1.016,-.138),(.088,.032,.012),steel)
        if role=="Guide":
            m.loft(None,[(1.55,.058,.075,-.084),(1.63,.092,.107,-.06,ink),
                         (1.68,.096,.116,-.06,team),(1.74,.102,.119,-.06),
                         (1.79,.037,.047,-.06)],"bc815b",10)
            m.box(None,(0,1.695,-.2),(.17,.015,.122),team)
        else:
            m.loft(None,[(1.515,.105,.119,-.073,ink),(1.543,.13,.153,-.08),
                         (1.602,.14,.164,-.084),(1.72,.143,.152,-.065,team),
                         (1.747,.133,.142,-.065),(1.797,.089,.092,-.06),
                         (1.83,.022,.021,-.054)],white,12,.29)
            m.loft(None,[(1.606,.15,.181,-.078),(1.692,.15,.171,-.07),
                         (1.717,.148,.166,-.07)],"142636",8,.13,arc=1.53)
        for s in (-1,1):
            m.box(None,(s*.10,1.332,-.173),(.103,.047,.02),ink)
            m.box(None,(s*.10,1.332,-.186),(.067,.016,.01),white)
            if role=="Guide":
                m.oval(None,(s*.102,1.643,-.06),(.032,.063,.051),ink,n=6)
            foot = (s*.165,.092,s*.08)
            knee = (s*.15,.51,-.08+s*.04)
            m.loft(None,[(-.092,.075,.149,-.065,white),(-.072,.081,.155,-.065),
                         (-.014,.078,.152,-.059),(.074,.073,.082)],ink,8,centre=foot)
            limb(foot,knee,[(0,.073,ink),(.17,.081,team),(.63,.095,team),
                            (.80,.084,ink),(1.08,.101,ink)],team)
            limb(knee,(s*.105,.94,0),[(-.05,.098,ink),(.09,.098,team),
                                      (.34,.107,team),(.82,.119,team),(1,.10,team)],team)
            wrist = {"Guide":(s*.29,.9,-.15),"Gun":(s*.205,1.11,-.354),
                     "Probe":(s*.15,1.045,-.33),"Lance":(s*.04,1.045,-.47+s*.073)}[role]
            elbow = (s*.30,1.138,-.114 if role!="Guide" else -.014)
            limb((s*.22,1.435,-.04),elbow,[(-.21,.041,team),(-.09,.092,team),
                 (.42,.097,stripe),(.58,.091,team),(.81,.079,team),(1.15,.069,team)],team)
            limb(elbow,wrist,[(-.13,.068,team),(.22,.08,team),(.71,.064,ink),
                              (.91,.055,white),(1,.052,white)],team)
            m.oval(None,(wrist[0],wrist[1]-.047,wrist[2]-.047),(.058,.071,.074),white,n=6)
        if role=="Gun":
            spare()
            m.loft(None,[(.69,.035,.035,0,ink),(.81,.043,.043),(.97,.062,.062)],
                   gold,6,centre=(.26,0,.11))
        elif role!="Guide":
            r = .074 if role=="Probe" else .038
            m.loft(None,[(0,r*.6,r*.6,0,ink),(.09,r,r),(.34,r,r)],
                   steel if role=="Probe" else "bb2821",8,.37,(0,1.02,-.64),pi/2)
        m.finish(role)
    m = Builder()
    m.box(None,(0,.095,0),(.49,.17,.74),ink)
    m.loft(None,[(.17,.204,.204),(.67,.204,.204,0,stripe),(.77,.204,.204),
                 (1.2,.204,.204,0,steel),(1.32,.08,.08)],team,8,.45)
    m.loft(None,[(.17,.095,.095),(.82,.095,.095),(.96,.042,.042)],steel,6,centre=(0,0,.26))
    m.finish("Cart")
    bpy.ops.export_scene.gltf(filepath=str(OUT/"pit_standby.glb"),export_format='GLB',
                              export_animations=False,export_vertex_color='ACTIVE',export_materials='NONE')


signalman = "--signalman-only" in sys.argv
if not signalman:
    build_standby()
if "--standby-only" in sys.argv:
    sys.exit(0)
bpy.ops.wm.read_factory_settings(use_empty=True)
arm = bpy.data.armatures.new("ServiceRig")
rig = bpy.data.objects.new("CrewRig",arm)
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
for name,pos in bones.items():
    # Independent model-space controls, driven by two-link IK in Godot.
    b = arm.edit_bones.new(name)
    b.head = blender(pos)
    b.tail = b.head + Vector((0,0,.11))
bpy.ops.object.mode_set(mode='OBJECT')

m = Builder()
m.loft("Hips",[(-.10,.14,.088),(-.056,.197,.125),(.02,.206,.142),(.099,.182,.12,0,team,("Chest",.55))],team,20,cloth=1)
m.loft("Chest",[(-.055,.186,.126,0,team,("Hips",.6)),(-.02,.198,.136,0,ink),(.034,.192,.13,0,team),
                 (.052,.202,.139),(.08,.188,.128),(.094,.198,.131),(.17,.192,.137),
                 (.246,.215,.15,-.005,white),(.255,.219,.151,-.005,stripe),(.334,.234,.15,-.008,white),
                 (.342,.235,.149,-.008,team),(.40,.243,.124),(.43,.201,.105),(.465,.11,.09)],
       team,24,cloth=.6,panel=lambda c,i,j: ink if i in (5,6,17,18) and j in range(4,8) else c)
m.box("Chest",(0,.007,-.137),(.10,.047,.016),rubber)
m.box("Chest",(0,.008,-.146),(.068,.028,.004),steel)
m.loft("Chest",[(.438,.115,.104),(.479,.107,.099,0,stripe),(.49,.106,.096),(.53,.099,.094)],ink)
# Zip, chest and back patches, radio pack and aerial.
for h,d,z in [(.14,.20,-.143),(.297,.11,-.16),(.38,.057,-.147)]:
    m.box("Chest",(0,h,z),(.009,d,.01),ink)
for s in (-1,1):
    m.box("Chest",(s*.104,.292,-.14),(.112,.047,.019),ink)
    for k in range(3):
        m.box("Chest",(s*.104+.032*(k-1),.292,-.152),(.024,.022,.005),white if k else gold)
m.box("Chest",(-.124,.045,.112),(.083,.138,.059),ink)
m.box("Chest",(-.14,.161,.117),(.009,.11,.009),rubber)
m.box("Chest",(-.119,.081,.144),(.045,.013,.008),gold)
m.box("Chest",(0,.291,.145),(.242,.054,.012),ink)
for i in range(6):
    m.box("Chest",((i-2.5)*.032,.29,.154),(.024,.026,.004),white if i>1 else gold)
if signalman:
    # Exposed jaw, cheekbones and neck beneath the cap and wraparound glasses.
    skin = "c78964"
    m.loft("Head",[(-.062,.066,.071,.01),(.052,.073,.075,.014)],skin)
    m.loft("Head",[(.006,.032,.043,-.055),(.018,.056,.069,-.036),
                   (.05,.078,.091,-.016),(.096,.089,.108,-.004),
                   (.133,.088,.109),(.186,.087,.104),(.213,.065,.08)],skin,20)
    m.oval("Head",(0,.091,-.111),(.019,.032,.019),skin)
    m.oval("Head",(0,.052,-.107),(.026,.004,.004),"804735")
    m.loft("Head",[(.103,.098,.128),(.115,.101,.132,0,"203145"),
                   (.14,.101,.131,0,"506377"),(.145,.10,.13)],ink,20,.17,arc=1.55)
    m.loft("Head",[(.15,.101,.12,0,ink),(.158,.103,.121,0,team),
                   (.194,.101,.12),(.222,.087,.105),(.242,.062,.073),(.25,.012,.014)],team,24)
    m.oval("Head",(0,.154,-.118),(.094,.009,.087),team,n=20)
    m.oval("Head",(0,.148,-.12),(.093,.006,.086),ink,n=20)
    m.oval("Head",(0,.183,-.12),(.025,.018,.004),white)
    for side in (-1,1):
        m.oval("Head",(side*.096,.107,0),(.026,.064,.053),ink)
        m.oval("Head",(side*.116,.107,0),(.022,.056,.046),rubber)
        m.oval("Head",(side*.133,.107,0),(.009,.039,.034),stripe)
    # Headset arch and curved microphone boom.
    for i in range(17):
        angle = pi*i/16
        m.oval("Head",(.115*cos(angle),.13+.133*sin(angle),.01),(.014,.016,.019),ink,n=6)
    for i in range(12):
        t = i/11
        m.oval("Head",(-.121+.097*t*t,.093-.045*t,-.139*t),(.008,.008,.012),ink,n=6)
    m.oval("Head",(-.02,.049,-.139),(.025,.014,.014),rubber)
else:
    # Full-face shell, rubber lower gasket, smoke shield, tear-off tabs and visor pivots.
    # Taper the chin, wrap the team paint round the jaw and recess the visor.
    m.loft("Head",[(-.015,.102,.127,-.025,ink),(.003,.116,.147,-.028,team),
                   (.018,.126,.159,-.028,stripe),(.025,.13,.162,-.028),
                   (.063,.14,.164,-.023),(.103,.144,.146,-.012),(.184,.144,.151),(.204,.143,.15,0,team),
                   (.224,.137,.144,0,stripe),(.232,.133,.141),(.258,.116,.122),(.279,.086,.091),(.295,.046,.048),(.298,.012,.014)],
           white,32,.29)
    for extra,low,high,tint in [(0,.075,.198,ink),(.003,.096,.18,"112333")]:
        m.loft("Head",[(low,.148+extra,.175+extra,-.012),(.118,.152+extra,.175+extra,-.009),
                       (.163,.152+extra,.172+extra,-.007), (high,.147+extra,.161+extra,-.004)],
               tint,24,.13 if extra else .46,arc=1.53,panel=lambda c,i,j: "273d4c" if extra and j==3 else c)
    for s in (-1,1):
        m.oval("Head",(s*.149,.146,-.015),(.012,.036,.035),ink,.34)
        m.oval("Head",(s*.16,.146,-.015),(.006,.019,.019),steel,.22)
        m.oval("Head",(s*.162,.146,-.015),(.006,.008,.008),rubber)
        for i in range(3):
            m.box("Head",(s*(.026+i*.014),.049,-.185+i*.004),(.007,.018,.009),ink)
        m.oval("Head",(s*.055,.253,-.108),(.019,.007,.013),ink,n=8)
        m.oval("Head",(s*.083,.138,-.157),(.006,.006,.005),steel,.22,n=6)
        # Contrasting shoulder tabs, stitching and waist adjusters.
        m.oval("Chest",(s*.162,.436,0),(.077,.016,.064),ink)
        m.oval("Chest",(s*.162,.445,0),(.068,.009,.05),stripe)
        m.box("Chest",(s*.072,.173,-.13),(.006,.125,.01),stripe)
        m.box("Chest",(s*.146,.005,-.089),(.052,.031,.023),rubber)
    m.box("Chest",(0,.4,-.14),(.022,.048,.015),steel)
    m.box("Head",(0,.213,-.152),(.105,.022,.01),white)
    for i in range(3):
        m.box("Head",((i-1)*.025,.213,-.158),(.019,.011,.003),ink)
for side,s in (("L",-1),("R",1)):
    leg,shin,boot = "Leg"+side,"Shin"+side,"Boot"+side
    arm,sleeve,hand = "Arm"+side,"Sleeve"+side,"Hand"+side
    def seam(c,i,j):
        edge = 12 if s<0 else 3
        if not signalman and i == edge-1:
            return ink
        return stripe if i==edge else c
    m.loft(leg,[(-.454,.089,.092,0,ink,(shin,.72)),(-.409,.093,.092,0,team,(shin,.36)),
                (-.36,.091,.092),(-.344,.10,.10),(-.327,.095,.102),(-.184,.114,.121),
                (-.064,.115,.128),(.02,.105,.113,0,team,("Hips",.6)),(.061,.08,.102,0,team,("Hips",.83))],team,16,cloth=1,panel=seam)
    m.loft(shin,[(-.394,.074,.08),(-.35,.081,.082),(-.323,.074,.074),(-.3,.085,.084),
                 (-.272,.077,.081),(-.144,.093,.098,.012,ink),(-.09,.091,.093,0,team),
                 (-.048,.084,.093),(.011,.09,.094,0,team,(leg,.45))],team,16,cloth=1,panel=seam)
    m.oval(shin,(0,-.015,-.078),(.092,.12,.044),ink)
    m.oval(shin,(0,-.02,-.102),(.071,.083,.026),rubber)
    m.loft(boot,[(-.094,.071,.149,-.065,rubber),(-.072,.078,.157,-.065,white),
                 (-.06,.08,.157,-.065),(-.012,.079,.151,-.063),(.025,.076,.114,-.038),
                 (.064,.074,.082,0,team),(.10,.075,.08,0,ink),(.114,.077,.082)],ink)
    for j in range(3):
        m.box(boot,(0,.004+.015*j,-.162+.018*j),(.095,.012,.016),rubber)
    m.loft(arm,[(-.346,.075,.081,0,team,(sleeve,.77)),(-.295,.08,.08,0,team,(sleeve,.32)),
                (-.258,.086,.085),(-.233,.082,.08),(-.209,.09,.086,0,white),(-.197,.092,.088,0,stripe),
                (-.152,.096,.091),(-.058,.098,.105),(.008,.099,.099),(.058,.079,.083),(.082,.043,.058)],team,16,cloth=.85)
    m.oval(arm,(s*.09,-.087,0),(.016,.052,.054),ink)
    m.oval(arm,(s*.103,-.087,0),(.006,.039,.041),white)
    m.oval(arm,(s*.108,-.087,0),(.006,.025,.026),team)
    m.loft(sleeve,[(-.276,.053,.058,0,ink),(-.248,.058,.061,0,white),(-.188,.067,.07,0,ink),
                   (-.175,.07,.07),(-.15,.074,.076),(-.133,.069,.074),(-.058,.082,.082),
                   (-.034,.077,.08),(.008,.076,.081,0,team,(arm,.51))],team,16,cloth=.65)
    m.oval(hand,(0,-.045,0),(.055,.078,.044),white)
    if not signalman:
        m.loft(hand,[(-.036,.058,.048,0,ink),(-.019,.062,.051,0,stripe),(.007,.056,.046)],ink,12)
        m.oval(hand,(0,-.066,-.036),(.044,.029,.012),rubber)
    m.oval(hand,(0,-.045,.027),(.046,.044,.02),rubber)
    m.oval(hand,(-s*.044,-.066,-.03),(.024,.048,.024),white)
    for i in range(4):
        m.oval(hand,((i-1.5)*.025,-.111+.009*abs(i-1),-.012),(.014,.054-.007*abs(i-1),.022),white,n=8)
m.finish("Mechanic",rig)

if signalman:
    bpy.ops.export_scene.gltf(filepath=str(OUT/"signalman.glb"),export_format='GLB',export_animations=False,
                              export_vertex_color='ACTIVE',export_materials='NONE',export_yup=True)
    sys.exit(0)

# Hand tools point along local -Z, with the working end at the origin.
for name,body,r,length in [("Gun",gold,.064,.30),("Probe",steel,.076,.42),("Lance","bb2821",.033,.32),("Hub",rubber,.126,.19)]:
    m = Builder()
    m.loft(None,[(0,r*.58,r*.58,0,steel),(.05,r*.58,r*.58,0,ink),(.055,r*.73,r*.73,0,steel),
                 (.094,r*.79,r*.79,0,ink),(.107,r,r,0,body),(length-.066,r,r,0,ink),
                 (length-.048,r*1.04,r*1.04,0,body),(length-.02,r,r,0,ink),(length,r*.85,r*.85)],
           body,20,.34,angle=pi/2)
    if name=="Gun":
        m.box(None,(0,-.092,.218),(.056,.16,.069),ink)
        m.box(None,(0,-.17,.218),(.067,.041,.08),gold)
        m.box(None,(0,-.074,.167),(.035,.045,.04),steel)
        for i in range(4):
            m.box(None,(0,.062,.131+i*.014),(.065,.009,.006),ink)
    elif name=="Probe":
        for s in (-1,1):
            m.box(None,(s*.102,0,.16),(.114,.032,.036),rubber)
            m.box(None,(s*.146,0,.243),(.038,.046,.188),ink)
            m.box(None,(s*.102,0,.33),(.114,.032,.036),rubber)
    elif name=="Hub":
        m.loft(None,[(.048,.156,.156),(.077,.156,.156)],steel,24,.44,angle=pi/2)
    m.finish(name)
m=Builder()
m.loft(None,[(0,.076,.076,0,ink),(.018,.076,.076,0,steel),(.39,.043,.043)],steel,14,.32)
m.finish("Jack")

# Freestanding refuelling cart with a pressure cylinder, pump and dial.
m=Builder()
m.box(None,(0,.103,0),(.49,.075,.74),ink)
for s in (-1,1):
    for k in (-1,1):
        m.oval(None,(s*.194,.075,k*.286),(.042,.073,.073),rubber)
    m.box(None,(s*.18,.73,-.21),(.03,1.21,.03),steel)
m.loft(None,[(.14,.186,.186,0,ink),(.195,.204,.204,0,team),(.36,.204,.204,0,steel),
             (.404,.207,.207,0,team),(.665,.204,.204,0,stripe),(.77,.204,.204,0,team),
             (1.01,.204,.204,0,steel),(1.05,.207,.207,0,team),(1.21,.204,.204),
             (1.26,.165,.165,0,ink),(1.28,.074,.074,0,steel),(1.35,.074,.074)],team,24,.43,centre=(0,0,-.078))
m.loft(None,[(.14,.096,.096,0,ink),(.188,.104,.104,0,steel),(.825,.104,.104,0,ink),
             (.9,.08,.08,0,gold),(.93,.04,.04),(.995,.039,.039)],steel,16,.39,centre=(0,0,.235))
m.box(None,(0,1.29,-.21),(.37,.042,.044),rubber)
m.box(None,(.193,.971,.004),(.124,.167,.167),ink)
m.oval(None,(.232,.975,.004),(.055,.058,.056),steel)
m.oval(None,(.109,.974,.232),(.032,.068,.068),ink)
m.oval(None,(.13,.974,.232),(.018,.056,.056),white)
m.box(None,(.148,.991,.232),(.005,.04,.008),ink)
m.finish("Cart")

bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"source_art/vehicles/open_wheel/pit_mechanic.blend"),compress=True)
bpy.ops.export_scene.gltf(filepath=str(OUT/"pit_mechanic.glb"),export_format='GLB',export_animations=False,
                          export_vertex_color='ACTIVE',export_materials='NONE',export_yup=True)

# Original short pneumatic whine and hammer bursts with a fast release.
rng = random.Random(418)
samples = array("h")
rate = 32000
phase = 0
for i in range(int(.38*rate)):
    t = i/rate
    power = min(1,t/.04) * min(1,max(0,(.38-t)/.11))
    phase += (470+power*620+8*sin(t*100))*2*pi/rate
    impact = math.exp(-((t-.072)%.045)*112) if t>.072 else 0
    sound = (.079*sin(phase)+.045*sin(2*phase)+.12*rng.uniform(-1,1)
             + impact*(.24*sin(phase*.21)+.41*rng.uniform(-1,1)))
    samples.append(int(sound*power*31000))
with wave.open(str(OUT/"wheel_gun.wav"),"wb") as file:
    file.setparams((1,2,rate,0,"NONE",""))
    file.writeframes(samples.tobytes())
