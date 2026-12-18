"""Blender 5.2 -b -P tools/blender/sandhopper.py from project root.
Dimensions in metres, expressed in car space (+Z forward, +Y up).
"""
import bpy, bmesh, math, os
from math import sin, cos, pi, tau
from mathutils import Vector, Matrix

out = os.path.abspath("assets/props")
ink, slate, alloy, orange, gold = "242830", "485665", "b9c7ca", "ed6224", "ffc62b"
rubber, red, pale = "35353b", "e33624", "f4ebcd"


def xyz(v):
    x, y, z = v
    return Vector((x, -z, y))


names = []


def component(name, verts, faces, color, bevel=0):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel and tier:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1,
                       affect='EDGES', clamp_overlap=True)
    assert all(e.is_manifold for e in bm.edges), name
    assert all(f.calc_area() > 1e-10 for f in bm.faces), name
    assert bm.calc_volume(signed=True) > 0, name
    bm.to_mesh(mesh)
    bm.free()
    if name not in names:
        names.append(name)
    ids = mesh.attributes.new("surface_id","INT","FACE")
    for item in ids.data:
        item.value = names.index(name)
    attr = mesh.color_attributes.new(name="Color", type='BYTE_COLOR', domain='POINT')
    rgba = [int(color[i:i+2], 16)/255 for i in (0,2,4)] + [1.]
    for c in attr.data:
        c.color_srgb = rgba
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    parts[group].append(obj)


def panel(name, center, outline, depth, col, bevel=0, angle=0):
    pts = [xyz(center) + xyz((x*cos(angle)-y*sin(angle), y*cos(angle)+x*sin(angle), z))
           for z in (-depth/2,depth/2) for x,y in outline]
    n = len(outline)
    faces = [tuple(range(n)),tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    component(name, pts, faces, col, bevel)


def plate(name, center, w, h, d, col, cut=.003, bevel=0, angle=0):
    x,y = w/2,h/2
    a = min(cut,x*.75,y*.75)
    panel(name,center,[(-x+a,-y),(x-a,-y),(x,-y+a),(x,y-a),(x-a,y),
                       (-x+a,y),(-x,y-a),(-x,-y+a)],d,col,bevel,angle)


def rod(name, a, b, radius, color, n=8):
    a,b = xyz(a),xyz(b)
    axis = (b-a).normalized()
    u = axis.orthogonal().normalized()*radius
    v = axis.cross(u)
    points = [p+u*cos(i*tau/n)+v*sin(i*tau/n) for p in (a,b) for i in range(n)]
    component(name, points, [tuple(range(n)),tuple(range(n,2*n))]+
              [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],color)


def stud(x,y,z,r,col=alloy,n=6):
    rod("Hardware_Cap",(x,y,z),(x,y,z+r*.68),r,col,n)


def ring(name, center, radius, tube, col, n, sides, tilt=0, marker=False):
    pts, faces = [], []
    for i in range(n):
        t = tau*i/n
        for j in range(sides):
            u = tau*j/sides
            r = radius+tube*cos(u)
            pts.append(xyz(center)+Matrix.Rotation(tilt,3,'X') @ xyz((r*sin(t),r*cos(t),tube*sin(u))))
            a = i*sides+j
            b = i*sides+(j+1)%sides
            faces.append((a,b,(b+sides)%(n*sides),(a+sides)%(n*sides)))
    component(name,pts,faces,col)
    if marker:
        data = parts[group][-1].data.color_attributes["Color"].data
        for i in [0]:
            for j in range(sides):
                data[i*sides+j].color_srgb = (1,.78,.08,1)


def fascia():
    profile = [(-.41,.032),(-.365,.085),(-.15,.085),(-.103,.13),(.103,.13),
               (.15,.085),(.365,.085),(.41,.032),(.369,-.056),(.14,-.056),
               (.095,-.088),(-.095,-.088),(-.14,-.056),(-.369,-.056)]
    panel("Dash_Laminate",(0,1.139,.745),profile,.112,slate,.006)
    panel("Dash_Inset",(0,1.139,.684),[(x*.966,y*.91) for x,y in profile],.012,ink,.002)
    rod("Gauge_Cup",(0,1.263,.614),(0,1.315,.71),.096,ink,24)
    plate("Warning_Recess",(0,1.091,.672),.19,.031,.021,slate)
    plate("Shift_Stay",(0,1.35,.585),.144,.037,.064,rubber,.009)
    # Tilt follows the stock tachometer face and needle.
    ring("Gauge_Bezel",(0,1.25,.59),.097,.009,alloy,24+tier*8,6,-.5)
    ring("Gauge_Gasket",(0,1.25,.601),.101,.014,rubber,24,5,-.5)
    plate("Shift_Hood",(0,1.368,.553),.207,.039,.041,ink,.012,.002)
    plate("Shift_Lip",(0,1.389,.543),.186,.006,.052,orange)
    for s in (-1,1):
        rod("Cage_Stay",(s*.30,.90,.63),(s*.3,1.14,.747),.021,slate)
        rod("Cage_Collar",(s*.30,1.017,.687),(s*.30,1.05,.703),.027,alloy)
        plate("Dash_Accent",(s*.25,1.205,.674),.233,.009,.01,orange)
        plate("Dash_Return",(s*.249,1.1,.674),.207,.006,.012,alloy)
        for x in (.143,.35):
            stud(x*s,1.185,.665,.006)
        # Sleeve along existing A-pillar, leaving the wheel aperture open.
        def cage(t):
            return (s*.594*(1-.15*t),.60+1.1*t,.55-.4*t)
        rod("Cage_Pad",cage(.69),cage(.96),.049,rubber,10)
        for t in (.7,.93):
            rod("Cage_Band",cage(t),cage(t+.018),.052,orange,10)
        plate("Seat_Bolster",(s*.237,1.00,-.361),.089,.53,.17,rubber,.035,.008)
        plate("Harness_Webbing",(s*.119,1.05,-.259),.055,.56,.012,red,.008)
        plate("Harness_Adjuster",(s*.119,1.16,-.247),.07,.044,.014,alloy)
        plate("Harness_Loop",(s*.119,1.16,-.238),.051,.022,.01,red)
    plate("Seat_Fabric",(0,1.015,-.335),.436,.637,.132,slate,.06,.009)
    plate("Floor_Pan",(0,.594,.277),.59,.024,.68,slate,.05)
    for x in (-.105,0,.105):
        rod("Pedal_Link",(x,.59,.606),(x,.725,.58),.012,ink)
        plate("Pedal_Face",(x,.718,.57),.071,.133,.024,alloy,.012)
        if tier:
            for k in range(4):
                plate("Pedal_Rib",(x,.678+k*.027,.556),.055,.008,.006,ink)
    plate("Lever_Base",(-.34,.815,.30),.148,.04,.148,ink,.014,.004)
    for k in range(3):
        w=.11-k*.022
        plate("Lever_Boot",(-.34,.84+.016*k,.30),w,.018,w,rubber)
    for k,col in enumerate([gold,alloy,"55b4be"]):
        x=.18+.065*k
        stud(x,1.152,.659,.022,slate,10)
        rod("Switch_Lever",(x,1.152,.667),(x,1.166,.627),.007,alloy)
        plate("Switch_Cap",(x,1.166,.626),.024,.021,.02,col)
    stud(-.205,1.153,.648,.04,alloy,12)
    stud(-.205,1.153,.631,.032,red,12)
    for x in (-.259,-.151):
        plate("Switch_Guard",(x,1.156,.65),.009,.076,.063,orange)
    for k in range(4):
        plate("Vent_Louvre",(-.307,1.12+.02*k,.67),.057,.006,.021,slate)
    if tier >= 2:
        for s in (-1,1):
            for k in range(3):
                x=s*(.17+k*.061)
                plate("Switch_Index",(x,1.117,.67),.034,.005,.008,pale)
            for k in range(6):
                stud(s*(.18+.028*k),1.193,.667,.0035)
            for k in range(8):
                def cable(t):
                    return (s*(.257+.084*t),1.09-.085*sin(pi*t),.695-.026*sin(pi*t))
                rod("Loom",cable(k/8),cable((k+1)/8),.006,red if s>0 else ink,6)


def steering():
    ring("Grip_Rubber",(0,0,0),.2,.02,rubber,[32,40,48,64][tier],[6,8,10,12][tier],marker=True)
    for a in (-.16,pi+.16,-pi/2):
        panel("Spoke_Alloy",(0,0,0),[(.022,-.027),(.157,-.016),(.192,-.025),
              (.192,.025),(.157,.016),(.022,.027)],.014,alloy,.002,a)
        for k in range(3):
            d=.083+.033*k
            stud(d*cos(a),d*sin(a),-.011,.011-k*.001,ink,8)
    stud(0,0,-.028,.065,slate,16)
    stud(0,0,-.039,.041,orange,16)
    stud(0,0,-.045,.032,ink,16)
    for i in range(6):
        stud(.052*cos(i*tau/6),.052*sin(i*tau/6),-.034,.006)
    if tier==3:
        for i in range(1,48):
            t=i*tau/48
            plate("Grip_Stitch",(.189*cos(t),.189*sin(t),-.0165),.003,.011,.003,gold,.0007,angle=t)

def fleet_parts():
    """Local origins at the stock pivot, gauge centre, fascia or pillar."""
    global parts, group
    parts = {}
    def start(key):
        global group
        group = key
        parts[key] = []

    # Nominal 160 mm steering centreline. Godot scales to each rig's hand radius.
    for key in ("Wood","WoodSmall","Bakelite","Rally","Utility","Flat","Concept"):
        start(key)
        wood = key.startswith("Wood")
        classic = wood or key=="Bakelite"
        flat = key=="Flat"
        concept = key=="Concept"
        color = ("915126" if key=="Wood" else "763c20") if wood else ("25212a" if classic else rubber)
        radius=.16
        thick=.011 if wood else (.009 if classic else (.021 if flat else .018))
        count=[32,40,48,64][tier]
        sides=[6,6,8,10][tier]
        ring("Wood_Rim" if wood else "Grip_Rubber",(0,0,0),radius,thick,color,count,sides,marker=not classic)
        if flat:
            # Re-form the centreline only. Preserve the grip cross section on the chord.
            for vert in parts[group][-1].data.vertices:
                t=tau*(vert.index//sides)/count
                # Ease the round sides into a flattened lower arc without folding the tube.
                vert.co.z += radius*.28*max(0,-cos(t))**3
            parts[group][-1].data.update()
        if wood:
            ring("Gauge_Bezel",(0,0,0),.131,.003,alloy,count,5)
        angles={"Wood":[0,pi],"Utility":[.58,pi-.58,-.76,pi+.76],
                "Flat":[.25,pi-.25],"Concept":[.34,pi-.34,-pi/2]}.get(key,[.11,pi-.11,-pi/2])
        for a in angles:
            panel("Spoke_Alloy",(0,0,0),[(.017,-.021),(.107,-.012),(.152,-.021),
                  (.152,.021),(.107,.012),(.017,.021)],.012,alloy if classic else slate,.0018,a)
            for k in range(2 if tier<2 else 3):
                d=.064+k*.024
                stud(d*cos(a),d*sin(a),-.009,.007,ink,8)
        stud(0,0,-.021,.044,alloy if classic else ink,16)
        stud(0,0,-.027,.032,"544239" if classic else slate,16)
        stud(0,0,-.031,.021,"bf823b" if classic else ink,12)
        if tier:
            for i in range(6):
                stud(.037*cos(i*tau/6),.037*sin(i*tau/6),-.025,.004,alloy if not classic else ink)
        if flat or concept:
            for sign in [-1,1]:
                plate("Spoke_Alloy",(.107*sign,.061,.026),.024,.079,.009,alloy,.006)
                plate("Switch_Guard",(.095*sign,.026,-.011),.042,.029,.011,ink)
                stud(.096*sign,.027,-.018,.008,"61d2cc" if concept else red,10)
        if not classic:
            plate("Grip_Index",(0,.16,-thick),.018,thick*1.8,.005,"73ebe0" if concept else gold)
            if tier==3:
                for i in range(1,32):
                    t=tau*i/32
                    if flat and sin(t)<-.68: continue
                    plate("Grip_Stitch",(.15*cos(t),.15*sin(t),-.84*thick),.003,.011,.003,
                          "6aceca" if concept else "d6af83",.0008,angle=t)
    for key,col in (("Chrome","d3b577"),("Bezel",alloy)):
        start(key)
        ring("Gauge_Bezel",(0,0,0),.096,.0065,col,count,6)
        ring("Gauge_Gasket",(0,0,.005),.102,.005,ink,count,5)
        if tier>=2:
            for i in range(4):
                a=(i+.5)*pi/2
                stud(.096*cos(a),.096*sin(a),-.008,.003,ink)
    start("Screen")
    for s in [-1,1]:
        plate("Dash_Laminate",(0,.102*s,0),.53,.015,.031,slate,.004,.0008)
        plate("Dash_Laminate",(.261*s,0,0),.016,.196,.031,ink,.004,.0008)
        plate("Switch_Index",(s*.211,.101,-.016),.076,.004,.003,"6cdbd4")
        for t in [-1,1]:
            stud(.26*s,.087*t,-.019,.005)
    start("Console")
    plate("Dash_Laminate",(0,0,0),.318,.077,.023,slate,.014,.002)
    plate("Dash_Inset",(0,0,-.013),.304,.065,.008,ink,.011)
    for i,col in enumerate([alloy,"6bb7bf",gold,alloy,red]):
        x=(i-2)*.053
        stud(x,0,-.023,.016,slate,10)
        rod("Switch_Lever",(x,0,-.02),(x,.009,-.043),.005,alloy)
        plate("Switch_Cap",(x,.009,-.043),.018,.014,.012,col)
        if tier:
            plate("Switch_Index",(x,-.023,-.018),.023,.004,.003,pale)
    for x in [.085,.127]:
        plate("Switch_Guard",(x,0,-.029),.006,.05,.036,red)
    start("Sleeve")
    rod("Cage_Pad",(0,-.5,0),(0,.5,0),.026,rubber,10)
    for s in (-1,1):
        rod("Cage_Band",(0,s*.39,0),(0,s*.46,0),.0275,"ae5432",10)
    start("Belt")
    plate("Harness_Webbing",(0,0,0),.049,.615,.009,"ba3932")
    plate("Harness_Adjuster",(0,.073,-.008),.061,.035,.009,alloy)
    plate("Harness_Loop",(0,.073,-.014),.044,.016,.005,red)
    for key,color in (("Oak","93562f"),("Carbon","353c43"),("Brushed","929ea4"),("Vinyl","535451")):
        start(key)
        plate("Wood_Trim" if key=="Oak" else ("Spoke_Alloy" if key=="Brushed" else "Dash_Laminate"),
              (0,0,0),1,.111,.017,color,.017,.002)
        for s in (-1,1):
            plate("Dash_Return",(0,.05*s,-.009),.95,.005,.004,alloy if key!="Carbon" else slate)
            for x in (-.466,.466):
                stud(x,s*.032,-.013,.005,alloy)
    start("Buggy")
    plate("Dash_Laminate",(0,0,0),.79,.154,.124,slate,.038,.004)
    plate("Dash_Inset",(0,0,-.063),.753,.126,.008,ink,.026)
    for sign in (-1,1):
        rod("Cage_Stay",(.30*sign,-.19,0),(.30*sign,0,0),.021,slate)
        for i in range(3):
            x=sign*(.153+.065*i)
            stud(x,0,-.081,.024,alloy,12)
            stud(x,0,-.092,.018,[gold,"5396a3",red][i],10)
            if tier: plate("Switch_Index",(x,-.036,-.069),.031,.005,.004,pale)
        plate("Dash_Accent",(.223*sign,.046,-.069),.174,.008,.004,orange)



import sys
family = "--fleet-exterior" in sys.argv
exterior = "--exterior" in sys.argv or family
if exterior:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    sys.dont_write_bytecode = True
    import hopper_exterior
    if family: import fleet_exterior
fleet = "--fleet" in sys.argv
for tier,label in enumerate(("low","medium","high","ultra")):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    resolution = 1024
    if family:
        resolution = (512,1024,1024,2048)[tier]
        label = "exterior_fleet_"+label
        parts = {}
        fleet_exterior.build(tier)
    elif exterior:
        resolution = (512,1024,1024,2048)[tier]
        label = "exterior_"+label
        parts = {"Chassis":[], "WheelTrim":[]}
        group = "Chassis"
        hopper_exterior.chassis(tier)
        group = "WheelTrim"
        hopper_exterior.wheel(tier)
        if not parts[group]:
            del parts[group]
    elif fleet:
        label = "fleet_"+label
        fleet_parts()
    else:
        parts = {"Fascia":[], "Steering":[]}
        group="Fascia"
        fascia()
        group="Steering"
        steering()
    for key,objs in parts.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active=objs[0]
        bpy.ops.object.join()
        objs[0].name=key
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(65), island_margin=0)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin_method='FRACTION',margin=4.3/resolution if exterior else (.0043 if fleet else .0082),shape_method='AABB')
    bpy.ops.object.mode_set(mode='OBJECT')
    for o in bpy.context.selected_objects:
        m=o.data
        m.calc_loop_triangles()
        print(label,o.name,len(m.loop_triangles),flush=True)
        uv=m.uv_layers.active.data
        for t in m.loop_triangles:
            a,b,c=[uv[i].uv for i in t.loops]
            assert (b-a).cross(c-a)>0, (o.name,t.index)
    if exterior and not family:
        total = 10182 + sum(len(o.data.loop_triangles)*(4 if o.name=="WheelTrim" else 1) for o in bpy.context.selected_objects)
        print("Combined triangles",total,flush=True)
        assert total <= (12000,18000,28000,42000)[tier], total
    # Islands are packed as bounding boxes. Check every neighbouring box
    # at 1024, including clearance between the two separate meshes.
    from bpy_extras.mesh_utils import mesh_linked_uv_islands
    boxes = []
    for obj in bpy.context.selected_objects:
        m = obj.data
        for island in mesh_linked_uv_islands(m):
            coords = [m.uv_layers.active.data[j].uv.copy() for i in island for j in m.polygons[i].loop_indices]
            x,y = zip(*coords)
            boxes.append((min(x),min(y),max(x),max(y)))
    boxes.sort()
    gap = 1
    for i,(x,y,u,v) in enumerate(boxes):
        for a,b,c,d in boxes[i+1:]:
            if a-u > .02: break
            gap = min(gap,max(a-u,b-v,y-d))
    print("UV clearance px",gap*resolution,flush=True)
    assert gap*resolution >= 8
    # Keep semantic objects for the painter, but only two surfaces at runtime.
    import json
    folder = os.path.abspath("tools/subcraft/hopper")
    os.makedirs(folder,exist_ok=True)
    records = {}
    for obj in bpy.context.selected_objects:
        m = obj.data
        for tri in m.loop_triangles:
            key = names[m.attributes["surface_id"].data[tri.polygon_index].value]
            corners = []
            for j in tri.loops:
                idx = m.loops[j].vertex_index
                x,y,z = m.vertices[idx].co
                if family:
                    z += list(parts).index(obj.name)*1.25
                elif exterior and obj.name == "WheelTrim":
                    z += 3
                elif fleet:
                    z += list(parts).index(obj.name)*1.25
                elif obj.name == "Steering":
                    z += 1.14
                    y += .10
                corners.append([x,z,-y,*m.uv_layers.active.data[j].uv,*m.color_attributes["Color"].data[idx].color_srgb[:3]])
            records.setdefault(key,[]).append(corners)
    with open(os.path.join(folder,label+".json"),"w") as fp:
        json.dump(records,fp)
    with open(os.path.join(folder,label+".obj"),"w") as fp:
        n=1
        for name,tris in records.items():
            fp.write(f"o {name}\n")
            for tri in tris:
                for x,y,z,u,v,*_ in tri:
                    fp.write(f"v {x} {y} {z}\nvt {u} {v}\n")
                fp.write("f "+" ".join(f"{i}/{i}" for i in range(n,n+3))+"\n")
                n+=3
    if exterior:
        for obj in bpy.context.selected_objects:
            hopper_exterior.tag_surfaces(obj.data, names)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out,'hopper_'+label+'.glb'),
        export_materials='NONE',export_vertex_color='ACTIVE',export_all_vertex_colors=True,
        export_yup=True,export_extras=False)

    if exterior and not family:
        hopper_exterior.assemble(bpy, folder, label, total)
