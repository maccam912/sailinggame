"""Build Slack Water's two hulls, working cabin and Falmouth headland in Blender.
Run with Blender --background --python tools/blender_fleet.py from the project root.
Blender +Y is the bow. All distances are metres.
"""
from pathlib import Path
import math
import random
import sys
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1] / "assets" / "models"
rng = random.Random(1969)
pi = math.pi
mats = {}

def linear(s):
    x = int(s, 16) / 255
    return x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4

def paint(name, code, rough=.55, metallic=0):
    m = bpy.data.materials.new(name)
    color = [linear(code[i:i+2]) for i in (0, 2, 4)] + [1]
    m.diffuse_color = color
    m.use_nodes = True
    bs = m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = color
    bs.inputs["Metallic"].default_value = metallic
    bs.inputs["Roughness"].default_value = rough
    mats[name] = m

for args in [
    ("Ivory gelcoat","D6D2B9",.27),("Antislip","C3BEA7",.78),("Teak","94603D",.44),
    ("Dark varnish","533624",.23),("Oiled edge","A77748",.41),("Cove gold","C3A365",.38,.22),
    ("Racing stripe","253F44",.33),("Hull navy","243D4D",.35),("Antifoul","573A35",.85),
    ("Spar","BDC0BD",.38,.90),("Fitting","A0A3A0",.34,.92),("Brightwork","D2D3CE",.19,.98),
    ("Rubber","283233",.77),("Port glass","36464A",.115,0),("Line","CBB996",.93),
    ("Sheet","995442",.88),("Halyard","426575",.84),("Canvas","A6A596",.9),
    ("Black enamel","273236",.44),("Cushion","586D6E",.85),("Chart","D9CCAD",.9),
    ("Chart ink","81978D",.8),("Cream","E7E1C7",.77),("Printed","464B44",.75),
    ("Lamp","E4B56D",.35),("Signal red","AB4339",.34),("Signal green","24915F",.32),
    ("Cliffs","676F67"),("Scrub","768064"),("Moors","697460"),("Granite","939185"),
    ("Limewash","D1C9AC"),("Roof","6A665D"),("Tile","916F58"),("Sealed box","A84836")
]:
    paint(*args)

def finish(obj, name, mat, smooth=False):
    obj.name=name
    obj.data.materials.append(mats[mat])
    if smooth:
        for face in obj.data.polygons:
            face.use_smooth=True
    return obj

def mesh(name,v,f,mat):
    data=bpy.data.meshes.new(name); data.from_pydata(v,[],f); data.update()
    obj=bpy.data.objects.new(name,data); bpy.context.collection.objects.link(obj)
    return finish(obj,name,mat)

def box(name,loc,size,mat,bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    obj=bpy.context.object
    for v in obj.data.vertices:
        for i in range(3): v.co[i]*=size[i]
    finish(obj,name,mat)
    if bevel:
        b=obj.modifiers.new("Soft edges","BEVEL"); b.width=bevel;b.segments=2
        b=obj.modifiers.new("Normals","WEIGHTED_NORMAL")
    return obj

def tube(name,a,b,r,mat,n=10,r2=None):
    a,b=Vector(a),Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r, radius2=r if r2 is None else r2,
                                   depth=(b-a).length,location=(a+b)*.5)
    obj=bpy.context.object;obj.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler()
    return finish(obj,name,mat,True)

def line(name,points,r,mat,n=6):
    # One smooth round section along the polyline
    points=[Vector(p) for p in points]; v=[];f=[]
    for i,p in enumerate(points):
        tangent=(points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
        a=tangent.cross(Vector((0,0,1)))
        if a.length < .03: a=tangent.cross(Vector((0,1,0)))
        a.normalize(); b=tangent.cross(a).normalized()
        for j in range(n):
            angle=2*pi*j/n
            v.append(tuple(p+r*(a*math.cos(angle)+b*math.sin(angle))))
        if i:
            for j in range(n): f.append(((i-1)*n+j,(i-1)*n+(j+1)%n,i*n+(j+1)%n,i*n+j))
    return mesh(name,v,f,mat)

def panel(name,y0,y1,w0,w1,z0,z1,h,mat):
    v=[(sign*w,y,z) for zoff in [0,h] for y,w,zbase in [(y0,w0,z0),(y1,w1,z1)] for sign in [-1,1] for z in [zbase+zoff]]
    return mesh(name,v,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(1,3,7,5),(3,2,6,7),(2,0,4,6)],mat)

def label(name,body,loc,size,mat,rotation=(0,0,0)):
    c=bpy.data.curves.new(name,"FONT");c.body=body;c.align_x="CENTER";c.align_y="CENTER";c.size=size;c.extrude=.0007
    obj=bpy.data.objects.new(name,c);bpy.context.collection.objects.link(obj)
    obj.location=loc;obj.rotation_euler=rotation;obj.data.materials.append(mats[mat])
    return obj

def clear():
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)

def export(name):
    # Batch by material to keep draw calls small on the phone. Retain UVs on the deck.
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.convert(target='MESH')
    by={}
    for o in list(bpy.context.scene.objects):
        if o.type=='MESH':
            tall_rig = {"Deck stepped mast","Mast track","Antenna","Spreaders","Cap shroud","Lower shroud","Running backstay","Halyard","Headstay","Inner forestay"}
            prefix = "StandingRig_" if o.name.split(".")[0] in tall_rig else ""
            by.setdefault(prefix + o.data.materials[0].name,[]).append(o)
    for material, objs in by.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:o.select_set(True)
        bpy.context.view_layer.objects.active=objs[0]
        if len(objs)>1:bpy.ops.object.join()
        obj=bpy.context.view_layer.objects.active
        obj.name=material
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        if material in ("Teak", "Antislip", "Canvas", "Cushion"):
            uv=obj.data.uv_layers.active or obj.data.uv_layers.new()
            tile_width, tile_height = {"Teak":(.75,2.7),"Antislip":(.11,.11),
                                      "Canvas":(.23,.23),"Cushion":(.32,.32)}[material]
            for poly in obj.data.polygons:
                for li in poly.loop_indices:
                    p=obj.data.vertices[obj.data.loops[li].vertex_index].co
                    if abs(poly.normal.z)>.5:uv.data[li].uv=(p.x/tile_width,p.y/tile_height)
                    elif abs(poly.normal.x)>.5:uv.data[li].uv=(p.z/tile_width,p.y/tile_height)
                    else:uv.data[li].uv=(p.x/tile_width,p.z/tile_height)
        # Triangulate after projection so glTF can export a consistent tangent frame.
        if obj.data.uv_layers:
            bpy.ops.object.modifier_add(type='TRIANGULATE')
            bpy.ops.object.modifier_apply(modifier=obj.modifiers[-1].name)
    bpy.ops.export_scene.gltf(filepath=str(ROOT/(name+".glb")),export_format='GLB',export_animations=False,
                             export_tangents=True,export_yup=True,export_cameras=False,export_lights=False)
    clear()

def edge_at_height(upper, lower, height):
    fraction = (height - upper[1]) / (lower[1] - upper[1])
    return (upper[0] + (lower[0] - upper[0]) * fraction, height)

def cutter(petrel=False):
    # Transverse stations define the compound sheer and rising forefoot.
    stations=[(-4.45,.81,.90,.06),(-3.7,1.23,.80,-.38),(-2.6,1.54,.73,-.62),
        (-1.1,1.65,.71,-.82),(.55,1.61,.74,-.89),(1.95,1.43,.83,-.72),
        (3.0,1.10,.95,-.41),(3.88,.68,1.12,-.10),(4.68,.12,1.28,.40),(4.83,.035,1.32,.73)]
    # Godot stretches the assembled deck and its working rig together to the
    # design length. These stations match Sailing.HULL_STATIONS before that stretch.
    if petrel:stations=[(y,w*1.025,z,k) for y,w,z,k in stations]
    # The bottom paint follows the offshore loading plane on both topsides and transom.
    waterline = .19 if petrel else .21
    boot_bottom, boot_top = waterline + .006, waterline + .052
    topsides = "Hull navy" if petrel else "Ivory gelcoat"
    boot_paint = "Cove gold" if petrel else "Racing stripe"
    rows=[]
    bilge_depth = .38 if petrel else .34
    for y,w,z,k in stations:
        k = k*bilge_depth if k<0 else k
        shoulder = (w*.977,z-.216)
        bilge = (w*.616,.07+k*.04)
        rows.append([(w,z),(w*1.005,z-.105),(w*.996,z-.146),(w*.990,z-.16),shoulder,
            edge_at_height(shoulder,bilge,boot_top),edge_at_height(shoulder,bilge,boot_bottom),bilge,(w*.528,.005+k*.04),
            (w*.383,k*.55),(w*.198,k*.89),(0,k)])
    layers=[topsides,"Racing stripe","Cove gold",topsides,topsides,boot_paint,
            "Antifoul","Antifoul","Antifoul","Antifoul","Antifoul"]
    for side in [-1,1]:
        for j,mat in enumerate(layers):
            v=[]
            for (y,*_),row in zip(stations,rows):
                for x,z in row[j:j+2]:v.append((side*x,y,z))
            mesh("Hull strake",v,[tuple(([2*i,2*i+1,2*i+3,2*i+2])[::side]) for i in range(len(stations)-1)],mat)
        line("Teak caprail",[(side*w,y,z+.045) for y,w,z,k in stations],.056,"Teak",8)
        line("Half round",[(side*w*1.002,y,z-.053) for y,w,z,k in stations],.026,"Dark varnish",8)
    for i in range(len(stations)-1):
        y0,w0,z0,_=stations[i];y1,w1,z1,_=stations[i+1]
        panel("Deck moulding",y0,y1,w0,w1,z0-.029,z1-.029,.035,"Antislip")
    y,w,z,k=stations[0]
    for band,material in [(rows[0][:6],topsides),(rows[0][5:7],boot_paint),(rows[0][6:],"Antifoul")]:
        end=[(x,y,zz) for x,zz in band]
        end+=[(-x,y,zz) for x,zz in reversed(band) if x>0]
        mesh("Transom",end,[tuple(reversed(range(len(end))))],material)
    label("Name","PÉTREL" if petrel else "M E R I D I A N",(0,y-.022,.54),.20,"Racing stripe" if not petrel else "Cream",(pi/2,0,0))
    label("Port","LORIENT" if petrel else "FALMOUTH",(0,y-.024,.34),.083,"Dark varnish" if not petrel else "Cream",(pi/2,0,0))
    panel("Long keel",-2.85,2.05,.14,.04,-1.55,-.70,1.15,"Antifoul")
    for side in [-1,1]:
        box("Cockpit coaming",(side*1.02,-2.77,1.015),(.14,2.92,.50),"Teak",.055)
        box("Cockpit bench",(side*.79,-2.78,.94),(.36,2.71,.12),"Teak",.038)
        box("Seat lip",(side*.60,-2.78,.90),(.043,2.63,.09),"Oiled edge",.015)
        for yy in [-3.68,-3.03,-2.37,-1.82]:
            box("Bench seam",(side*.79,yy,1.003),(.34,.011,.003),"Dark varnish")
        for yy in [-3.80,-2.10,-.35,1.24,2.68,3.57]:
            s=min(stations,key=lambda a:abs(a[0]-yy))
            x=s[1]-.09;z=s[2]+.03
            tube("Stanchion",(side*x,yy,z),(side*x,yy,z+.57),.017,"Brightwork")
            tube("Socket",(side*x,yy,z),(side*x,yy,z+.07),.041,"Fitting")
        for hh in [.29,.57]:
            wire=[]
            for yy in [-3.80,-2.10,-.35,1.24,2.68,3.57]:
                s=min(stations,key=lambda a:abs(a[0]-yy));wire.append((side*(s[1]-.09),yy,s[2]+.03+hh))
            wire.append((side*.10,4.67,1.75))
            line("Lifeline",wire,.009,"Spar")
        for yy in [-2.72,-1.58]:
            x=side*1.035
            for h1,h2,r,r2,mat in [(1.25,1.29,.13,.13,"Rubber"),(1.29,1.43,.115,.081,"Brightwork"),(1.43,1.48,.081,.103,"Brightwork"),(1.48,1.50,.107,.107,"Fitting")]:
                tube("Self tailer",(x,yy,h1),(x,yy,h2),r,mat,18,r2)
            for h in [1.315,1.338,1.361]:
                pts=[(x+.103*math.cos(a*pi/10),yy+.103*math.sin(a*pi/10),h) for a in range(21)]
                line("Turns on drum",pts,.012,"Line")
            line("Sheet tail",[(x,yy+.1,1.34),(x,yy+.4,1.24),(x*.80,yy+.58,1.01),(x*.61,yy+.4,1.01)],.014,"Line")
        for yy in [-4.04,3.13]:
            xx=side*(.60 if yy<0 else .78);zz=.94 if yy<0 else 1.05
            tube("Horn cleat",(xx,yy-.11,zz+.05),(xx,yy+.11,zz+.05),.023,"Brightwork")
            box("Cleat base",(xx,yy,zz),(.074,.11,.07),"Fitting",.01)
    box("Sole",(0,-2.77,.775),(1.18,2.94,.07),"Teak",.04)
    box("Aft seat",(0,-4.03,.98),(1.94,.36,.18),"Teak",.04)
    for a in range(3):
        pts=[]
        for i in range(40):
            t=i*2*pi/39;pts.append((-.72+(.145+a*.018)*math.cos(t),-3.35+(.255+a*.02)*math.sin(t),1.023+a*.006))
        line("Coiled tail",pts,.012,"Halyard")
    panel("Coachroof sides",-1.50,1.87,1.07,.68,.74,.84,.49,"Ivory gelcoat")
    panel("Eyebrow",-1.52,1.9,1.10,.71,1.21,1.31,.06,"Dark varnish")
    panel("Doghouse top",-1.53,1.9,1.095,.705,1.267,1.367,.055,"Antislip")
    for side in [-1,1]:
        for yy in [-.96,-.17,.70,1.37]:
            w=1.07-(yy+1.5)*.39/3.37;zz=1.047+(yy+1.5)*.10/3.37
            for dx,sy,sz,mat in [(0,.43,.15,"Dark varnish"),(.015,.37,.103,"Port glass")]:
                ob=box("Portlight",(side*(w+.012+dx),yy,zz),(.035,sy,sz),mat,.028);ob.rotation_euler.z=side*.113
        xx=side*.57
        for yy in [-.78,.0,.8]:
            tube("Handrail foot",(xx,yy,1.33),(xx,yy,1.45),.033,"Teak")
        line("Coachroof handrail",[(xx,-.97,1.32),(xx,-.83,1.43),(xx,.79,1.49),(xx,.95,1.38)],.037,"Teak",10)
    box("Washboards",(0,-1.539,1.015),(.81,.07,.48),"Dark varnish",.03)
    for j in range(3):box("Board",(0,-1.58,.86+j*.145),(.76,.03,.129),"Teak",.015)
    box("Sliding hatch",(0,-1.06,1.36),(.86,.91,.077),"Teak",.035)
    for side in [-1,1]:box("Hatch guide",(side*.47,-.96,1.36),(.036,1.17,.045),"Brightwork",.009)
    box("Fore hatch",(0,2.35,1.00),(.74,.75,.14),"Teak",.05)
    box("Fore hatch glazing",(0,2.35,1.078),(.63,.63,.028),"Port glass",.018)
    for j in range(5):box("Protective bar",((j-2)*.105,2.35,1.103),(.015,.67,.023),"Brightwork",.006)
    yh=.73
    masthead=10.70 if not petrel else 10.03
    tube("Deck stepped mast",(0,yh,1.31),(0,yh,masthead),.095,"Spar",14,.046)
    tube("Mast track",(0,yh-.08,1.40),(0,yh-.04,masthead-.12),.016,"Fitting")
    tube("Antenna",(0,yh,masthead),(0,yh,masthead+.53),.008,"Fitting")
    tube("Spreaders",(-.99,yh,6.1),(.99,yh,6.1),.033,"Spar")
    for side in [-1,1]:
        line("Cap shroud",[(side*1.41,.38,.77),(side*.99,yh,6.1),(0,yh,masthead-.10)],.013,"Fitting")
        for y in [-.09,1.32]:
            line("Lower shroud",[(side*1.40,y,.82),(0,yh,6.11)],.011,"Spar")
        tube("Chainplate",(side*1.4,.38,.78),(side*1.38,.39,1.16),.025,"Brightwork")
        line("Running backstay",[(side*.80,-4.13,1.02),(0,yh,masthead)],.012,"Fitting")
        line("Halyard",[(side*.056,yh-.10,1.43),(side*.036,yh-.07,masthead-.2)],.013,"Halyard" if side<0 else "Line")
    line("Headstay",[(0,4.72,1.35),(0,yh,masthead-.08)],.018,"Spar")
    if not petrel:line("Inner forestay",[(0,3.20,1.07),(0,yh,8.62)],.013,"Fitting")
    line("Bow pulpit",[(-.55,3.78,1.10),(-.52,3.89,1.69),(-.10,4.72,1.85),(.1,4.72,1.85),(.52,3.89,1.69),(.55,3.78,1.1)],.026,"Brightwork",8)
    line("Stern pushpit",[(-.91,-3.84,.88),(-.93,-4.0,1.52),(-.81,-4.37,1.53),(.81,-4.37,1.53),(.93,-4.,1.52),(.91,-3.84,.88)],.025,"Brightwork")
    for xx in [-.81,.81]:
        tube("Transom rail",(xx,-4.37,.90),(xx,-4.37,1.53),.022,"Brightwork")
    line("Wind vane mounting",[(.27,-4.33,1.12),(.27,-4.68,1.19),(.27,-4.68,2.01)],.032,"Brightwork")
    panel("Emergency locker",-3.94,-3.53,.28,.28,.80,.80,.13,"Sealed box")
    export("petrel" if petrel else "meridian")

def cabin():
    # A separately lit below-deck set. +Y looks forward toward the radio and bunks.
    box("Sole",(0,0,-.12),(3.15,4.4,.21),"Teak")
    box("Ceiling",(0,0,1.93),(3.22,4.40,.115),"Cream")
    for side in [-1,1]:
        box("Lining",(side*1.54,0,.88),(.11,4.4,1.94),"Teak")
        for z in [.24,.48,.72,.96,1.20]:
            box("Lining seam",(side*1.477,0,z),(.013,4.39,.012),"Dark varnish")
        for yy in [-1.42,-.3,.91]:
            box("Port gasket",(side*1.474,yy,1.49),(.045,.67,.27),"Dark varnish",.092)
            box("Portlight glass",(side*1.446,yy,1.49),(.024,.58,.192),"Port glass",.062)
        for yy in [-1.6,-.72,.23,1.32]:
            box("Roof beam",(side*.79,yy,1.84),(1.56,.076,.10),"Teak",.025)
    box("Bulkhead",(0,2.12,.91),(3.14,.14,2.04),"Teak")
    box("Aft bulkhead",(0,-2.14,.91),(3.14,.14,2.04),"Dark varnish")
    for x in [-1.25,-.97,-.70,-.42,-.14,.14,.42,.70,.97,1.25]:
        box("Bulkhead groove",(x,2.04,.92),(.009,.022,1.92),"Dark varnish")
    box("Table pedestal",(.36,1.24,.42),(1.77,1.02,.85),"Dark varnish",.035)
    box("Chart table",(.37,1.24,.86),(1.91,1.15,.08),"Teak",.025)
    for x in [-.565,1.30]:box("Fiddle",(x,1.24,.92),(.04,1.18,.085),"Oiled edge",.012)
    box("Chart paper",(.26,1.14,.908),(1.32,.75,.012),"Chart",.006)
    for i in range(6):
        box("Grid parallel",(.26,.85+i*.112,.916),(1.27,.002,.001),"Chart ink")
    for i in range(10):
        box("Grid meridian",(-.34+i*.129,1.14,.916),(.002,.72,.001),"Chart ink")
    for a in range(5):
        pts=[(-.39+i*.085,.87+a*.05+math.sin(i*.7+a*.63)*.047,.919) for i in range(15)]
        line("Soundings",pts,.002,"Chart ink",4)
    label("Chart title","NORTH  ATLANTIC",(.12,1.41,.92),.044,"Printed")
    tube("Pencil",(.78,1.31,.927),(.54,1.06,.927),.008,"Cove gold")
    box("Radio mounting",(.55,1.94,1.28),(1.10,.27,.57),"Dark varnish",.05)
    box("HF set",(.55,1.81,1.28),(.98,.17,.46),"Black enamel",.029)
    box("Display recess",(.48,1.714,1.35),(.50,.014,.106),"Port glass",.01)
    label("Dial","14.300  USB",(.48,1.702,1.35),.057,"Lamp",(pi/2,0,0))
    label("Silkscreen","MARINE  HF   /   8900",(.51,1.709,1.47),.028,"Cream",(pi/2,0,0))
    for xx,r in [(.19,.034),(.30,.034),(.44,.034),(.61,.035),(.86,.072)]:
        tube("Tuning dial",(xx,1.715,1.18),(xx,1.672,1.18),r,"Fitting",18)
        box("Pointer",(xx,1.668,1.18+r*.52),(.009,.005,r*.47),"Cream")
    for i in range(7):box("Vent slots",(.15+i*.039,1.704,1.11),(.02,.007,.018),"Rubber")
    for x,face in [(-.30,"Barometer"),(-.74,"Clock")]:
        for yy,r,mat in [(2.015,.186,"Cove gold"),(1.99,.163,"Cream")]:
            tube(face,(x,yy+.04,1.40),(x,yy,1.40),r,mat,36)
        for i in range(12):
            a=i*pi/6
            ob=box("Tick",(x+.129*math.sin(a),1.986,1.40+.129*math.cos(a)),(.012,.005,.025),"Printed")
            ob.rotation_euler.y=a
        line("Pointer",[(x-.016,1.977,1.37),(x+.071,1.977,1.48)],.007,"Printed")
    box("Lee bunk",(-1.00,-.26,.44),(.78,2.54,.27),"Dark varnish",.037)
    box("Mattress",(-1.02,-.26,.62),(.73,2.51,.13),"Cushion",.045)
    box("Pillow",(-1.02,.68,.72),(.61,.41,.13),"Canvas",.051)
    box("Lee cloth",(-.62,-.28,.75),(.025,1.77,.36),"Canvas",.035)
    for y in [-1.08,.50]:
        line("Lee lanyard",[(-.62,y,.92),(-.64,y+.15,1.45),(-.90,y+.18,1.79)],.008,"Line")
    box("Log cover",(.92,1.06,.931),(.27,.37,.032),"Racing stripe",.01)
    label("Log stamp","SHIP'S LOG",(.92,1.09,.952),.035,"Cove gold")
    box("Sextant box",(-.91,1.63,.98),(.46,.37,.19),"Oiled edge",.025)
    box("Box latch",(-.91,1.437,.967),(.055,.017,.054),"Cove gold",.004)
    tube("Kitchen timer",(-.38,1.56,.91),(-.38,1.56,1.02),.09,"Cream",24,.07)
    box("Timer mark",(-.38,1.51,1.023),(.014,.055,.006),"Printed")
    box("Brass lamp base",(.81,1.95,1.68),(.22,.14,.07),"Cove gold",.016)
    box("Opal light",(.81,1.93,1.73),(.24,.14,.063),"Lamp",.023)
    export("cabin")

def harbor():
    # The headland is south of the harbour and viewed from open water.
    v=[]; f=[]; rows=7; cols=53
    for j in range(rows):
        for i in range(cols):
            x=(i-cols*.5)*5.6
            coast=3.2*math.sin(x*.08)+4.2*math.sin(x*.031)
            y=coast+j*8.0
            envelop=max(0,math.sin(pi*i/(cols-1)))**.46
            z= (-3 if j==0 else envelop*(3.5+6*math.sin(j*.31)+2.3*math.sin(x*.049+j*.28)+rng.uniform(-.7,.7)))
            v.append((x,y,z))
            if i and j:
                a=(j-1)*cols+i-1;b=a+cols
                f.extend([(a,a+1,b),(b,a+1,b+1)])
    land=mesh("Headland",v,f,"Moors"); land.data.materials.append(mats["Cliffs"]);land.data.materials.append(mats["Scrub"])
    for poly in land.data.polygons:poly.material_index=1 if min(poly.vertices)<cols else (2 if rng.random()<.18 else 0)
    def ground(x,y):
        col=min(cols-2,max(0,int(x/5.6+cols*.5)))
        coast=3.2*math.sin(x*.08)+4.2*math.sin(x*.031)
        row=min(rows-2,max(0,int((y-coast)/8.0)))
        u=min(1,max(0,x/5.6+cols*.5-col)); t=min(1,max(0,(y-coast)/8.-row))
        a=row*cols+col
        return (v[a][2]*(1-u)+v[a+1][2]*u)*(1-t)+(v[a+cols][2]*(1-u)+v[a+cols+1][2]*u)*t
    for j in range(40):
        x=rng.uniform(-110,110); y=rng.uniform(8,25)
        h=ground(x,y)
        w=rng.uniform(2.1,4.2);d=rng.uniform(3.3,7.7);ht=rng.uniform(2.6,4.)
        box("Cornish cottage",(x,y,h+ht*.31),(d,w,ht),"Limewash" if j%3 else "Granite")
        z=h+.81*ht
        vv=[(x-d*.54,y-w*.56,z),(x+d*.54,y-w*.56,z),(x+d*.54,y+w*.56,z),(x-d*.54,y+w*.56,z),(x-d*.54,y,z+1.36),(x+d*.54,y,z+1.36)]
        mesh("Slate",vv,[(0,1,5,4),(4,5,2,3),(0,4,3),(1,2,5)],"Roof" if j%4 else "Tile")
        box("Chimney",(x+d*.3,y,z+1.27),(.52,.58,1.23),"Granite")
        for a in [-1,1]:box("Window",(x+a*d*.22,y-w*.502,h+.45*ht),(.58,.045,.83),"Port glass")
    # A granite church tower and clumps of low coastal trees break up the roofline.
    h=ground(-32,28)
    box("Church nave",(-26,28,h+2.2),(13.1,5.8,5.2),"Granite")
    box("Church tower",(-32,28,h+4.5),(4.7,4.7,10.),"Granite")
    for xx in [-1.9,1.9]:
        for yy in [-1.9,1.9]:
            box("Pinnacle",(-32+xx,28+yy,h+9.9),(.62,.62,1.5),"Granite")
    for j in range(52):
        x=rng.uniform(-134,131);y=rng.uniform(20,42);h=ground(x,y)
        r=rng.uniform(1.55,3.2)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=r,location=(x,y,h+r*.39))
        finish(bpy.context.object,"Coastal scrub","Scrub")
    # Harbour light, stone wall and landing steps.
    for z0,z1,r0,r1,mat in [(0,3,2.35,2.05,"Granite"),(3,12.2,1.62,1.20,"Limewash"),(12.2,12.6,1.52,1.52,"Granite"),(12.6,13.9,.93,.93,"Port glass"),(13.9,14.2,1.37,.99,"Roof"),(14.2,15.1,.99,.05,"Roof")]:
        tube("Harbour light",(0,-5,z0),(0,-5,z1),r0,mat,20,r1)
    box("Breakwater",(0,-2,1.09),(40,6.2,2.92),"Granite",.22)
    box("Capstones",(0,-2,2.57),(40.3,6.38,.24),"Limewash",.14)
    for x in [-16,-9,7,16]:tube("Bollard",(x,-4.3,2.68),(x,-4.3,3.12),.18,"Black enamel",12)
    export("falmouth")

clear()
if "--harbor-only" not in sys.argv:
    cutter()
    cutter(True)
    if "--boats-only" not in sys.argv:
        cabin()
if "--boats-only" not in sys.argv:
    harbor()
