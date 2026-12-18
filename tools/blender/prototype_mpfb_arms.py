"""Build Rally's skinned cockpit arms from the CC0 mesh, rig and weights in MPFB2.

Source assets: https://github.com/makehumancommunity/mpfb2 at 3dd4b20.
Asset license: https://github.com/makehumancommunity/mpfb2/blob/master/LICENSE.md.
Pass the path to src/mpfb/data and an output directory after Blender's --.
"""

import json
from pathlib import Path
import sys
import math

import bpy
import numpy as np
from mathutils import Vector

data, output = map(Path, sys.argv[sys.argv.index("--") + 1:])
output.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

vertices, body, groups = [], [], {}
group = ""
for line in (data / "3dobjs/base.obj").read_text().splitlines():
    fields = line.split()
    if not fields:
        continue
    if fields[0] == "v":
        x, y, z = map(float, fields[1:4])
        vertices.append(Vector((x, -z, y)) * 0.1)
    elif fields[0] == "g":
        group = fields[1]
    elif fields[0] == "f":
        face = tuple(int(value.split("/")[0]) - 1 for value in fields[1:])
        groups.setdefault(group, set()).update(face)
        if group == "body":
            body.append(face)

standard = data / "rigs/standard"
rig = json.loads((standard / "rig.game_engine.json").read_text())
weights = json.loads((standard / "weights.game_engine.json").read_text())["weights"]
prefixes = ("upperarm_", "lowerarm_", "hand_", "thumb_", "index_", "middle_", "ring_", "pinky_")
names = [name for name in rig if name.startswith(prefixes)]
influence = {}
for name in names:
    for vertex, weight in weights[name]:
        influence.setdefault(vertex, {})[name] = weight
arm_vertices = {index for index, row in influence.items() if sum(row.values()) >= 0.65}
faces = [face for face in body if all(index in arm_vertices for index in face)]
used = sorted({index for face in faces for index in face})
remap = {index: local for local, index in enumerate(used)}
assert len(faces) > 500 and len(names) == 36

mesh = bpy.data.meshes.new("Arms and articulated hands")
mesh.from_pydata([vertices[index] for index in used], [], [tuple(remap[i] for i in face) for face in faces])
mesh.update()
arms = bpy.data.objects.new("Cockpit arms", mesh)
bpy.context.collection.objects.link(arms)
material = bpy.data.materials.new("Glove and sleeve fitting material")
material.diffuse_color = (0.085, 0.11, 0.13, 1.0)
mesh.materials.append(material)
sleeve = bpy.data.materials.new("Suit sleeves")
sleeve.diffuse_color = (0.08, 0.22, 0.23, 1.0)
mesh.materials.append(sleeve)
for material, leather in [(material, True), (sleeve, False)]:
    # Runtime approximation of the reviewed SubCraft pores/twill material.
    size = 512
    y, x = np.mgrid[:size, :size] / size
    if leather:
        u, v = x * 64, y * 64
        phase = np.sin(np.floor(u) * 37.1 + np.floor(v) * 19.2)
        pattern = 1 - np.exp(-29 * ((u % 1 - .5 - phase * .18)**2 + (v % 1 - .5 + phase * .14)**2))
        dark, light, rough = (.028, .031, .036), (.043, .049, .058), .76
    else:
        u, v = x * 82 * math.tau, y * 82 * math.tau
        pattern = .50 + .32 * np.sin(u + .44 * np.sin(v)) * np.cos(v) + .18 * np.sin(u - v)
        dark, light, rough = (.025, .092, .11), (.045, .145, .168), .83
    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[:, :, :3] = np.asarray(dark) + pattern[:, :, None] * (np.asarray(light) - dark)
    image = bpy.data.images.new(material.name + " colour", width=size, height=size)
    image.pixels.foreach_set(rgba.ravel())
    image.pack()
    material.use_nodes = True
    tree = material.node_tree
    bsdf = tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = rough
    node = tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    dy, dx = np.gradient(pattern)
    strength = .13 if leather else .31
    xyz = np.stack((-dx * strength, -dy * strength, np.ones_like(dx)), axis=2)
    rgba[:, :, :3] = xyz / np.linalg.norm(xyz, axis=2, keepdims=True) * .5 + .5
    normal = bpy.data.images.new(material.name + " normal", width=size, height=size)
    normal.colorspace_settings.name = "Non-Color"
    normal.pixels.foreach_set(rgba.ravel())
    normal.pack()
    normal_image = tree.nodes.new("ShaderNodeTexImage")
    normal_image.image = normal
    normal_node = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(normal_image.outputs["Color"], normal_node.inputs["Color"])
    tree.links.new(normal_node.outputs["Normal"], bsdf.inputs["Normal"])
for polygon, face in zip(mesh.polygons, faces):
    polygon.use_smooth = True
    polygon.material_index = int(sum(
        weight for index in face for name, weight in influence[index].items()
        if name.startswith(("upperarm_", "lowerarm_"))
    ) > len(face) * 0.56)

bpy.context.view_layer.objects.active = arms
arms.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(island_margin=0.015)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.wm.obj_export(filepath=str(output / "cockpit-arms.obj"), export_selected_objects=True)
arms.select_set(False)

armature = bpy.data.armatures.new("MakeHuman arm skeleton")
skeleton = bpy.data.objects.new("Cockpit arm rig", armature)
bpy.context.collection.objects.link(skeleton)
bpy.context.view_layer.objects.active = skeleton
skeleton.select_set(True)
skeleton.show_in_front = True
bpy.ops.object.mode_set(mode="EDIT")

def joint(spec):
    points = groups.get(spec.get("cube_name"))
    if points and spec["strategy"] == "CUBE":
        return sum((vertices[i] for i in points), Vector()) / len(points)
    return Vector(spec["default_position"])

for name in names:
    bone = armature.edit_bones.new(name)
    bone.head = joint(rig[name]["head"])
    bone.tail = joint(rig[name]["tail"])
    bone.roll = rig[name]["roll"]
for name in names:
    parent = armature.edit_bones.get(rig[name]["parent"])
    if parent:
        armature.edit_bones[name].parent = parent
bpy.ops.object.mode_set(mode="OBJECT")

vertex_groups = {name: arms.vertex_groups.new(name=name) for name in names}
for index in used:
    row = influence[index]
    total = sum(row.values())
    for name, weight in row.items():
        vertex_groups[name].add([remap[index]], weight / total, "REPLACE")
arms.parent = skeleton
modifier = arms.modifiers.new("Skin", "ARMATURE")
modifier.object = skeleton
modifier.use_deform_preserve_volume = True
print(f"MPFB prototype: {len(used)} vertices, {len(faces)} faces, {len(names)} bones")
bpy.ops.wm.save_as_mainfile(filepath=str(output / "cockpit-arms-prototype.blend"))
bpy.ops.export_scene.gltf(filepath=str(output / "cockpit-arms-prototype.glb"), export_format="GLB")
