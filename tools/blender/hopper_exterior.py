"""Sandhopper add-on geometry. Run sandhopper.py -- --exterior.
Local +X faces out on WheelTrim. Mirror via Y half-turn on the left.
"""
from __main__ import (rod, plate, ring, component, xyz, ink, rubber, slate,
                      alloy, gold, red, pale, orange, tau, sin, cos, Vector)


def chassis(t):
    # Rear recovery beam, skid plate and pressed number recess
    plate("Skid_Alloy",(0,.46,-1.44),1.06,.065,.63,slate,.024)
    plate("Beam_Ink",(0,.582,-1.731),1.28,.165,.095,ink,.044,.006)
    plate("Plate_Alloy",(0,.584,-1.784),.405,.123,.018,pale,.014)
    plate("Plate_Inset",(0,.585,-1.796),.369,.091,.009,slate,.009)
    plate("Buckle_Steel",(0,1.17,-1.657),.161,.139,.033,alloy,.025,.004)
    plate("Buckle_Recess",(0,1.17,-1.68),.119,.096,.016,ink,.012)
    plate("Buckle_Webbing",(0,1.17,-1.694),.065,.131,.015,orange,.005)
    for s in (-1,1):
        x=s*.509
        rod("Rear_Stay",(s*.41,.51,-1.18),(x,.84,-1.695),.033,slate)
        plate("Tail_Housing",(x,.821,-1.69),.20,.206,.088,ink,.039,.005)
        plate("Tail_Lens",(x,.851,-1.745),.163,.095,.029,red,.019,.004)
        plate("Tail_Amber",(x,.768,-1.744),.149,.036,.026,gold,.009)
        rod("Rear_Brace",(x,.805,-1.67),(s*.49,.805,-1.4),.038,slate)
        # Folded side guards follow the sill and lower cage
        outline=[(-.46,.57),(.51,.57),(.51,.77),(.28,.87),(-.34,.87),(-.46,.75)]
        n=len(outline)
        component("Side_Laminate",[xyz((s*w,y,z)) for w in (.472,.561) for z,y in outline],
                  [tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],orange,.006)
        rod("Sill_Steel",(s*.566,.586,-.50),(s*.566,.586,.53),.035,ink)
        rod("Lamp_Rim",(s*.396,.87,1.672),(s*.396,.87,1.709),.112,ink,12)
        rod("Lamp_Lens",(s*.396,.87,1.709),(s*.396,.87,1.72),.091,pale,12)
        if not t:
            continue
        for z in (-.9,.9):
            a=Vector((s*.46,.87,z-.10))
            b=Vector((s*.86,.44,z))
            rod("Damper_Body",a,a.lerp(b,.52),.038,slate,12)
            rod("Damper_Piston",a.lerp(b,.51),b,.021,alloy)
            for f in (.02,.76):
                rod("Damper_Collar",a.lerp(b,f),a.lerp(b,f+.045),.069,red,12)
            for d in (-1,1):
                rod("Arm_Steel",(s*.34,.455,z+d*.245),(s*.78,.45,z),.022,slate)
        for y,z in ((.63,-.37),(.79,-.32),(.63,.395),(.765,.38)):
            rod("Rivet",(s*.558,y,z),(s*.575,y,z),.017,alloy,6)
        for i in range(4):
            z=-.22+i*.115
            rod("Side_Louvre",(s*.565,.658,z),(s*.565,.797,z+.048),.022,ink,4)
        for z in (-.55,.15):
            rod("Cage_Sleeve",(s*.505,1.7,z*.82-.025),(s*.505,1.7,z),.051,slate)
        for i in range(4):
            f=.17+.21*i
            y=.65+.29*f
            z=1.632-1.032*f
            x=s*(.245+.252*f)
            rod("Bonnet_Pin",(x,y,z),(x,y+.012,z),.018,ink,6)
        rod("Fold_Seam",(s*.21,.654,1.632),(s*.39,.944,.60),.006,slate,5)
        for i in range(3):
            plate("Tail_Rib",(s*(.465+.044*i),.851,-1.763),.009,.078,.008,"ff8460")
        if t>=2:
            ring("Lamp_Guard",(s*.396,.87,1.719),.105,.009,alloy,20,6)
            for d in (-1,1):
                rod("Guard_Bar",(s*.396+d*.035,.773,1.73),(s*.396+d*.035,.967,1.73),.006,slate)
            for i in range(5):
                rod("Head_Fin",(s*.40,.69+.052*i,-1.29),(s*.458,.69+.052*i,-1.29),.127,slate,8)
            for y in (.53,.63):
                rod("Bolt",(s*.168,y,-1.784),(s*.168,y,-1.805),.012,alloy,6)
            for d in (-1,1):
                x=s*.14
                y=1.17+d*.226
                plate("Strap_Keeper",(x,y,-1.65),.081,.038,.022,alloy,.006,angle=-d*s*.56)
    if t:
        rod("Silencer",(-.522,.48,-1.32),(-.522,.48,-1.82),.074,alloy,12)
        rod("Exhaust_Bore",(-.522,.48,-1.82),(-.522,.48,-1.829),.055,ink,12)
        ring("Spare_Rim",(0,1.17,-1.625),.214,.015,slate,24,5)
        for i in range(8):
            a=tau*i/8
            x,y=.162*cos(a),1.17+.162*sin(a)
            rod("Spare_Lug",(x,y,-1.615),(x,y,-1.639),.019,alloy,6)
    if t>=2:
        for i in range(32 if t==2 else 48):
            a=tau*i/(32 if t==2 else 48)
            plate("Spare_Tread",(.416*sin(a),1.17+.416*cos(a),-1.49),.045,.044,.226,rubber,.008,angle=-a)


def wheel(t):
    rod("Hub_Cap",(.229,0,0),(.259,0,0),.094,slate,10)
    if not t:
        return
    for i in range(6):
        a=tau*i/6
        y,z=.069*cos(a),.069*sin(a)
        rod("Hub_Nut",(.258,y,z),(.275,y,z),.014,alloy,6)
    if t>=2:
        for i in range(24 if t==2 else 36):
            a=tau*i/(24 if t==2 else 36)
            for s in (-1,1):
                rod("Tyre_Lug",(s*.096,.47*cos(a),.47*sin(a)),
                    (s*.193,.467*cos(a+.055),.467*sin(a+.055)),.026,rubber,5)
            if t==3:
                rod("Beadlock",(.225,.25*cos(a),.25*sin(a)),(.256,.25*cos(a),.25*sin(a)),.012,alloy,6)


def assemble(bpy, folder, label, total):
    """Create review scenes with the same four spin/steer chains as the game."""
    import os
    import json
    from mathutils.bvhtree import BVHTree
    from mathutils import Matrix
    objs = bpy.data.objects
    chassis_obj, trim = objs["Chassis"], objs["WheelTrim"]
    bpy.ops.import_scene.gltf(filepath=os.path.abspath("assets/cars/sandhopper.glb"))
    chassis_obj.parent = objs["Body"]
    count = len(chassis_obj.data.loop_triangles)
    for obj in objs:
        if "_LOD1" in obj.name:
            obj.hide_render = obj.hide_viewport = True
        elif obj.type == 'MESH' and obj not in (trim,chassis_obj):
            count += len(obj.data.loop_triangles)
    with open("assets/cars/sandhopper.json") as fp:
        flips = json.load(fp)["wheel_flip"]
    for i in range(4):
        wheel = objs[f"Wheel_{i}"]
        assert wheel.parent == objs[f"Spin_{i}"] and wheel.parent.parent == objs[f"Steer_{i}"]
        hub = trim.copy() if i else trim
        if i:
            bpy.context.collection.objects.link(hub)
        hub.name = f"Trim_{i}"
        hub.parent = wheel.parent
        hub.matrix_basis = wheel.matrix_basis
        count += len(hub.data.loop_triangles)
    bpy.context.view_layer.update()
    assert total == count, (total,count)
    m = chassis_obj.data
    # Sweep only the new sill guards against the actual tyre. Suspension
    # connections deliberately meet the inboard hub.
    ids = m.attributes["surface_id"].data
    from __main__ import names
    guards = BVHTree.FromPolygons([v.co for v in m.vertices],
        [p.vertices[:] for p in m.polygons if names[ids[p.index].value] in
         ("Side_Laminate","Side_Louvre","Sill_Steel","Rivet","Lamp_Rim","Lamp_Lens")])
    for i in range(4):
        hub = objs[f"Trim_{i}"]
        assert (hub.matrix_world.to_3x3() @ Vector((1,0,0))).x * (-1 if flips[i] else 1) > .99
        wheel = objs[f"Wheel_{i}"]
        data = wheel.data
        for step in (range(-5,6) if i<2 else [0]):
            pose = wheel.parent.matrix_world @ Matrix.Rotation(step*.09,4,'Z') @ wheel.matrix_basis
            tyre = BVHTree.FromPolygons([pose @ v.co for v in data.vertices],
                                        [p.vertices[:] for p in data.polygons])
            assert not guards.overlap(tyre), (i,step)
    review = os.path.join(folder,label)
    os.makedirs(review,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(review,"assembly.blend"),copy=True)


def tag_surfaces(mesh, names):
    # Blender flips V at glTF export. The paper shader reads class / 10.
    classes = {
        1: {"Side_Laminate"},
        2: {"Tail_Housing","Lamp_Rim","Beam_Ink","Buckle_Recess","Buckle_Webbing",
            "Exhaust_Bore","Side_Louvre","Fold_Seam","Cage_Sleeve"},
        4: {"Tail_Amber","Tail_Lens","Tail_Rib","Lamp_Lens"},
        5: {"Spare_Tread","Tyre_Lug"},
    }
    ids = {name:k for k,group in classes.items() for name in group}
    layer = mesh.uv_layers.new(name="PaperClass",do_init=False)
    surface = mesh.attributes["surface_id"].data
    for poly in mesh.polygons:
        kind = ids.get(names[surface[poly.index].value],3)
        for i in poly.loop_indices:
            layer.data[i].uv = (1,1-kind*.1)
    mesh.uv_layers.active_index=0
