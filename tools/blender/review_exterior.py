"""Run after sandhopper.py -- --exterior, from Rally root."""
import bpy
from pathlib import Path
from mathutils import Vector

out = Path('../previews/exterior/geo').resolve()
out.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(Path('tools/subcraft/hopper/exterior_ultra/assembly.blend').resolve()))
scene=bpy.context.scene
scene.render.engine='BLENDER_WORKBENCH'
sh=scene.display.shading
sh.light='STUDIO'
sh.color_type='VERTEX'
sh.show_cavity=True
sh.cavity_type='BOTH'
sh.show_object_outline=False
scene.render.resolution_x=1600
scene.render.resolution_y=1080
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.view_settings.view_transform='Standard'
scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(.13,.16,.19)
cam=bpy.data.objects.new('Review',bpy.data.cameras.new('Review'))
scene.collection.objects.link(cam)
scene.camera=cam
for o in list(scene.objects):
    if o.type=='MESH' and o.data.color_attributes:
        o.data.color_attributes.active_color_index=0

def view(name,position,target,lens=55):
    cam.location=position
    cam.rotation_euler=(Vector(target)-Vector(position)).to_track_quat('-Z','Y').to_euler()
    cam.data.lens=lens
    scene.render.filepath=str(out/(name+'.png'))
    bpy.ops.render.render(write_still=True)

view('front',(0,-7.5,2),(0,0,1))
view('hero',(4.6,-6.1,3),(0,0,1))
view('rear',(-4.6,6,2.5),(0,0,1))
view('mount',(-1.1,4.5,1.45),(0,1.45,1),62)
view('axle',(2.35,-3.1,1.34),(.79,-.95,.56),60)
for o in list(scene.objects):
    if o.type=='MESH' and not o.hide_render:
        wire=o.modifiers.new('Topology','WIREFRAME')
        wire.thickness=.002
        wire.use_even_offset=False
sh.color_type='SINGLE'
sh.single_color=(.85,.89,.94)
view('wire',(4.6,-6.1,3),(0,0,1))
