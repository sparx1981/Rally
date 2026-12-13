"""py -3.12 tools/subcraft/hopper_finish.py (numpy, pillow, scipy)."""
from pathlib import Path
import json, struct, zipfile, uuid, io
import numpy as np
from scipy import ndimage as nd
from PIL import Image
from bake_fleet_finish import channel

ROOT=Path(__file__).resolve().parent/'hopper'
ASSETS=ROOT.parents[2]/'assets'/'textures'
GROUPS={
    'Woven straps and upholstery': ['Seat_Fabric','Harness_Webbing','Harness_Loop','Grip_Stitch'],
    'Grained grip and padding': ['Grip_Rubber','Cage_Pad','Seat_Bolster','Lever_Boot','Gauge_Gasket','Pedal_Rib','Loom'],
    'Brushed hardware': ['Hardware_Cap','Gauge_Bezel','Cage_Collar','Harness_Adjuster','Spoke_Alloy','Pedal_Link','Pedal_Face','Switch_Lever','Dash_Return'],
    'Painted tubing and guards': ['Cage_Stay','Switch_Guard','Cage_Band','Shift_Lip','Dash_Accent'],
    'Pressed laminate and switches': []
}


def raster(parts,n):
    ids=np.full((n,n),-1,np.int16)
    contact=np.zeros((n,n),np.float32)
    colors=np.zeros((n,n,3),np.float32)
    for k,tris in enumerate(parts.values()):
        for tri in np.array(tris):
            uv=tri[:,3:5]*[n,-n]+[-.5,n-.5]
            left,top=np.maximum(0,np.ceil(uv.min(0)).astype(int))
            right,bottom=np.minimum(n,np.floor(uv.max(0)).astype(int)+1)
            if right<=left or bottom<=top:continue
            y,x=np.mgrid[top:bottom,left:right]
            a,b,c=uv
            u,v=np.linalg.solve(np.stack([b-a,c-a],axis=1),np.stack([x-a[0],y-a[1]]).reshape(2,-1))
            inside=((u>=0)&(v>=0)&(u+v<=1)).reshape(x.shape)
            ids[y[inside],x[inside]]=k
            colors[y[inside],x[inside]]=(np.stack([1-u-v,u,v],axis=1)@tri[:,5:])[inside.ravel()]
            if list(parts)[k]=='Grip_Rubber':
                # Polish only around the driver's 9 and 3 o'clock hand targets.
                lateral=(np.stack([1-u-v,u,v],axis=1)@tri[:,0])[inside.ravel()]
                contact[y[inside],x[inside]]=np.clip((abs(lateral)-.145)/.04,0,1)
    return ids,colors,contact


def tiles(values,mask):
    # SubCraft SCTILE v1 paint channels store linear components plus coverage.
    n=len(mask)
    if values.ndim==2:values=values[:,:,None]
    blocks=np.argwhere(mask.reshape(n//64,64,n//64,64).any(axis=(1,3)))
    buf=io.BytesIO()
    buf.write(struct.pack('<6sHIIB4fI',b'SCTILE',1,n,n,values.shape[2]+1,0,0,0,0,len(blocks)))
    for i,j in blocks:
        sl=np.s_[i*64:i*64+64,j*64:j*64+64]
        buf.write(struct.pack('<I',int(i*n//64+j)))
        buf.write(np.dstack([values[sl],mask[sl]]).astype('<f2').tobytes())
    return buf.getvalue()


def save(path,data,size=None):
    im=Image.fromarray(np.rint(np.clip(data,0,1)*255).astype('uint8'))
    if size:im=im.resize((size,size),Image.Resampling.LANCZOS)
    im.save(path)


def finish(label):
    work=ROOT/label
    parts=json.loads((ROOT/(label+'.json')).read_text())
    exterior=label.startswith('exterior_')
    groups_by_name=GROUPS.copy()
    if exterior:
        groups_by_name={
            "Woven buckle strap":["Buckle_Webbing"],
            "Tread rubber":["Tyre_Lug","Spare_Tread"],
            "Brushed metal and fasteners":("Skid_Alloy Plate_Alloy Buckle_Steel Rear_Stay Rear_Brace Sill_Steel Damper_Body Damper_Piston Damper_Collar Arm_Steel Rivet Bonnet_Pin Lamp_Guard Guard_Bar Head_Fin Bolt Strap_Keeper Silencer Spare_Rim Spare_Lug Hub_Cap Hub_Nut Beadlock").split(),
            "Painted side guard":["Side_Laminate"],
            "Matte trim":[],
            "Lamp lenses":["Lamp_Lens","Tail_Lens","Tail_Rib","Tail_Amber"],
        }
    if label.startswith('fleet_'):
        groups_by_name['Oiled walnut']=['Wood_Rim','Wood_Trim']
    with zipfile.ZipFile(work/'bake.subcraft') as z:
        doc=json.loads(z.read('document.json'))
        ts=doc['texture_sets'][0]

        maps={m['kind']:m['raster'] for m in ts['mesh_maps']}
        def read(key,i=0):return channel(z,maps[key],i).astype('f')/255
        ao,curve,height=read('ambient_occlusion'),read('curvature'),read('position',1)
        normal=np.stack([read('normal',i) for i in range(3)],2)
        n=ts['resolution']=len(ao)
        ids,col,contact=raster(parts,n)
        valid=ids>=0
        groups=[[] for _ in groups_by_name]
        for i,name in enumerate(parts):
            groups[next((j for j,g in enumerate(groups_by_name.values()) if name in g),4)].append(i)
        fabric,grip,metal,paint,dash=[np.isin(ids,g) for g in groups[:5]]
        rng=np.random.default_rng(807)
        noise=rng.standard_normal(ids.shape,dtype=np.float32)
        y,x=np.ogrid[:n,:n]
        weave=(np.sin(x*1.55)*np.cos(y*1.53)).astype('f')
        grain=nd.gaussian_filter(noise,.62)
        brush=nd.gaussian_filter(noise,(.38,3))
        texture=np.select([fabric,grip,metal,paint],[weave*.16+noise*.04,grain*.18,brush*.18,grain*.054],grain*.095+weave*.035)
        wood=np.isin(ids,groups[5]) if len(groups)>5 and not exterior else np.zeros_like(valid)
        if wood.any():
            veins=np.sin(y*.9+1.9*np.sin(x*.07+y*.13)+brush*.65)
            texture[wood]=(.124*veins+.085*brush)[wood]
        # Only exposed corners and reachable controls polish. Dust settles low.
        touch=np.isin(ids,[i for i,k in enumerate(parts) if k in ('Switch_Cap','Switch_Guard','Pedal_Face')])
        edge=np.clip((curve-.55)*3,0,1)*valid
        wear=edge*(touch*.17+contact*.082+metal*.10+paint*.11+dash*.06)
        floor=np.isin(ids,[i for i,k in enumerate(parts) if k.startswith(('Floor','Pedal'))])
        dust=np.clip((.92-ao)*.16,0,.16)*valid+floor*np.clip(.33-height,0,.3)*np.clip(grain+.2,0,1)
        rough=np.select([fabric,grip,metal,paint],[.88,.72,.33,.49],.63).astype('f')
        if exterior:
            def selected(*keys):
                return np.isin(ids,[i for i,k in enumerate(parts) if k in keys])
            lens=np.isin(ids,groups[5])
            low=selected("Skid_Alloy","Beam_Ink","Sill_Steel","Arm_Steel","Silencer","Tyre_Lug","Hub_Cap","Beadlock")
            # The wheel is raised for baking. Use object masks for its local exposure.
            splash=nd.gaussian_filter(noise,4)*4+grain*.33
            mud=np.clip(.38+splash,0,1)*(low*.78+paint*.38+grip*.18+metal*.09)
            mud=np.clip(mud,0,1).astype('f')
            scratch=np.clip(nd.gaussian_filter(noise,(.25,6))-.32,0,.5)*(metal|paint)
            edge*=np.clip(2.5-nd.distance_transform_edt(valid),0,1)
            wear=np.clip(edge*(metal*.24+paint*.19+dash*.05)+scratch*.43,0,.36)
            dust=np.clip((1-ao)*.33+mud*.065,0,.26)*valid*(~lens)
            rough[lens]=.22
            texture[lens]*=.16
            texture[grip]+=grain[grip]*.11
            for key,data in [('mud',mud),('scratch',scratch)]:
                save(work/(key+'.png'),data)
        rough[wood]=.39
        rough=np.clip(rough+texture*.48-contact*.12-wear*.62+dust,.21,.96)
        col=np.clip(col*(1+texture[:,:,None])*(.78+.22*ao[:,:,None]),0,1)
        col+=wear[:,:,None]*(1-col)*.5
        col+=dust[:,:,None]*(np.array([.76,.60,.43])-col)
        dy,dx=np.gradient(texture)
        normal[:,:,0]-=dx*.76
        normal[:,:,1]+=dy*.76
        norm=normal*2-1
        normal=.5+.5*norm/np.maximum(np.linalg.norm(norm,axis=2,keepdims=True),1e-5)
        for name,data in [('wear',wear),('dust',dust),('base',col),('roughness',rough*valid),('normal',normal),('parts',(ids+1)/len(parts))]:
            save(work/(name+'.png'),data)
        # Extend edge texels through the gutter before filtering the mobile maps.
        nearest=tuple(nd.distance_transform_edt(~valid,return_distances=False,return_indices=True))
        size=512 if label.endswith('low') else 1024
        if exterior and label.endswith('ultra'):size=2048
        save(ASSETS/f'hopper_{label}_color.png',np.dstack([col,rough])[nearest],size)
        if label.endswith(('high','ultra')):
            save(ASSETS/f'hopper_{label}_detail.png',np.dstack([normal[:,:,:2],mud if exterior else metal,ao])[nearest],size)
        template=ts['layers'][0]
        ts['layers']=[]
        linear=np.where(col<=.04045,col/12.92,((col+.055)/1.055)**2.4)
        with zipfile.ZipFile(ROOT/(label+'.subcraft'),'w',zipfile.ZIP_DEFLATED,compresslevel=2) as out:
            for key in z.namelist():
                if key!='document.json':out.writestr(key,z.read(key))
            for j,(title,members) in enumerate(zip(groups_by_name,groups)):
                if exterior and not members:continue
                mask=np.isin(ids,members)
                channels=[]
                for key,values in [('base_color',linear),('roughness',rough),('metallic',metal),('normal',normal)]:
                    path=f'rasters/finish{j}_{key}.tiles'
                    out.writestr(path,tiles(values,mask))
                    channels.append(dict(channel=key,raster=path))
                ts['layers'].append(dict(template,id=str(uuid.uuid4()),name=title,
                    parts=dict(enabled=True,kind='object',parts=members),content=dict(type='paint',channels=channels)))
            out.writestr('document.json',json.dumps(doc))
        print(label,n,'coverage',valid.mean(),'wear',wear.max(),'dust',dust.max(),flush=True)


if __name__=='__main__':
    for tier in ['ultra','high','medium','low']:
        import sys
        finish(('exterior_fleet_' if '--fleet-exterior' in sys.argv else 'exterior_' if '--exterior' in sys.argv else 'fleet_' if '--fleet' in sys.argv else '')+tier)
