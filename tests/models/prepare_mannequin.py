"""Prepares the Meshy mannequin for the kit's test bench (KIT-05).

Input: rigged.glb from generate_mannequin.py (mixamo template with fingers), in the current folder.
Outputs, in the current folder (copy them to tests/models/):
- gxdk_test_mannequin_body.glb: mesh and rig, without texture (plain grey material).
- gxdk_test_mannequin_arms.glb: only the faces that weigh mostly on the arm, forearm, hand or
  fingers of each side (IK_ARMS mode), with the same skeleton.
  cd <temporary>; blender -b --factory-startup --python <repo>/tests/models/prepare_mannequin.py
"""
import os

import bmesh
import bpy

HERE = os.getcwd()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "rigged.glb"))
rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
body = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.vertex_groups)
for o in [o for o in bpy.context.scene.objects if o not in (rig, body)]:
    bpy.data.objects.remove(o, do_unlink=True)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
rig.name = "Mannequin"
body.name = "MannequinBody"

# Plain grey material: the Meshy texture is almost white and would weigh 2 MB.
mat = bpy.data.materials.new("MannequinGrey")
mat.use_nodes = True
bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
bsdf.inputs["Base Color"].default_value = (0.62, 0.62, 0.66, 1.0)
bsdf.inputs["Roughness"].default_value = 0.8
body.data.materials.clear()
body.data.materials.append(mat)
for img in list(bpy.data.images):
    bpy.data.images.remove(img)

# Diagnostics of the finger weights.
names = {g.index: g.name for g in body.vertex_groups}
count = {}
for v in body.data.vertices:
    if v.groups:
        g = max(v.groups, key=lambda x: x.weight)
        count[names[g.group]] = count.get(names[g.group], 0) + 1
for n in sorted(count):
    if "Hand" in n:
        print("WEIGHT", n, count[n])


def export(name):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for o in rig.children:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, name), export_format="GLB",
                              use_selection=True, export_animations=False,
                              export_image_format="NONE", export_texcoords=False,
                              export_morph=False)
    print("EXPORTED", name, os.path.getsize(os.path.join(HERE, name)))


export("gxdk_test_mannequin_body.glb")


def is_arm(name):
    n = name.split(":")[-1]
    for side in ("Left", "Right"):
        if n.startswith(side):
            rest = n[len(side):]
            if rest in ("Arm", "ForeArm") or rest.startswith("Hand"):
                return True
    return False


bm = bmesh.new()
bm.from_mesh(body.data)
layer = bm.verts.layers.deform.verify()
remove = []
for f in bm.faces:
    arm = 0
    for v in f.verts:
        weights = v[layer]
        total = sum(weights.values()) or 1.0
        if sum(w for g, w in weights.items() if is_arm(names[g])) / total >= 0.85:
            arm += 1
    if arm < len(f.verts):
        remove.append(f)
bmesh.ops.delete(bm, geom=remove, context="FACES")
bm.to_mesh(body.data)
bm.free()
body.name = "MannequinArms"
print("ARMS tris", sum(len(p.vertices) - 2 for p in body.data.polygons))
export("gxdk_test_mannequin_arms.glb")
