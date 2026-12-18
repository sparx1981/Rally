"""Print node tree, per-mesh tri/vert counts, materials. Usage: python3 inspect_glb.py car.glb [...]"""
import sys, bpy
def inspect(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    tris = 0
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            m = o.data
            t = sum(len(p.vertices) - 2 for p in m.polygons)
            tris += t
            print(f"  {o.name:28s} parent={o.parent.name if o.parent else '-':18s} v={len(m.vertices):6d} tri={t:6d} mats={[s.material.name if s.material else None for s in o.material_slots]} attrs={list(m.color_attributes.keys())}")
        else:
            print(f"  [{o.type}] {o.name} parent={o.parent.name if o.parent else '-'}")
    print("TOTAL tris", tris)
for p in sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else sys.argv[1:]:
    print(p); inspect(p)
