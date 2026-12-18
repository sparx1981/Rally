"""Background geometry review from the race camera snapshot, in body coordinates."""
import ast, json, os, bpy
from math import radians
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.render.engine='BLENDER_WORKBENCH'
scene.render.resolution_x=1920
scene.render.resolution_y=1080
scene.render.resolution_percentage=100
sh=scene.display.shading
sh.light='STUDIO'
sh.color_type='OBJECT'
sh.show_cavity=True
sh.cavity_type='BOTH'
sh.show_object_outline=True
sh.show_shadows=True
scene.world=bpy.data.worlds.new('Paper')
scene.world.color=(.12,.15,.19)
scene.display.render_aa='16'
data=json.load(open('../previews/pose.json'))
out=os.path.abspath('renders/geo')
os.makedirs(out,exist_ok=True)

def vec(p):
    return Vector((p[0],-p[2],p[1]))

kit=[]
for name,v,idx in data['parts']:
    if name=='Cockpit arms': continue  # GPU skinning is checked in the game
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([vec(v[i:i+3]) for i in range(0,len(v),3)],[],
                     [(idx[i],idx[i+2],idx[i+1]) for i in range(0,len(idx),3)])
    obj=bpy.data.objects.new(name,mesh)
    scene.collection.objects.link(obj)
    obj.color=(.46,.51,.55,1)
    if name in ('PilotFascia','PilotSteering'):
        obj.color=(.84,.73,.53,1)
        kit.append(obj)
cam=bpy.data.cameras.new('Race')
eye=bpy.data.objects.new('Race',cam)
scene.collection.objects.link(eye)
scene.camera=eye
cam.sensor_fit='VERTICAL'
cam.clip_start=.05
def render(name,angle):
    cam.angle=radians(angle)
    scene.render.filepath=os.path.join(out,name+'.png')
    bpy.ops.render.render(write_still=True)

pos,up,fwd=[vec(ast.literal_eval(x)) for x in data['camera']]
eye.matrix_world=Matrix((fwd.cross(up),up,-fwd)).transposed().to_4x4()
eye.location=pos
for angle in (70,58):
    render('eye'+str(angle),angle)

def aim(loc,target):
    eye.location=vec(loc)
    eye.rotation_euler=(vec(target)-eye.location).to_track_quat('-Z','Y').to_euler()

aim((.31,1.52,-.49),(0,1.13,.48))
render('shoulder',61)
for side,label in ((1,'left'),(-1,'right')):
    aim((.29*side,1.24,.38),(.83*side,.53,1.24))
    render(label,43)
aim((.16,1.39,.036),(0,1.22,.655))
render('instruments',35)
for obj in list(scene.objects):
    if obj!=eye and obj not in kit:
        obj.hide_render=True
for obj in kit:
    mod=obj.modifiers.new("Lines","WIREFRAME")
    mod.thickness=.00065
    mod.use_even_offset=False
aim((.68,1.58,-.81),(0,1.02,.32))
render('wireframe',53)
