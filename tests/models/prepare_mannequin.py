"""Prepara el maniquí de Meshy para el banco de testing del kit (KIT-05).

Entrada: rigged.glb de generate_mannequin.py (plantilla mixamo con dedos), en la carpeta actual.
Salidas, en la carpeta actual (cópialas a tests/models/):
- gxdk_test_mannequin_body.glb: malla y rig, sin textura (material gris liso).
- gxdk_test_mannequin_arms.glb: solo las caras que pesan sobre todo en brazo, antebrazo, mano o
  dedos de cada lado (modo IK_ARMS), con el mismo esqueleto.
  cd <temporal>; blender -b --factory-startup --python <repo>/tests/models/prepare_mannequin.py
"""
import os

import bmesh
import bpy

AQUI = os.getcwd()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(AQUI, "rigged.glb"))
rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
cuerpo = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.vertex_groups)
for o in [o for o in bpy.context.scene.objects if o not in (rig, cuerpo)]:
    bpy.data.objects.remove(o, do_unlink=True)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
rig.name = "Mannequin"
cuerpo.name = "MannequinBody"

# Material gris liso: la textura de Meshy es casi blanca y pesaría 2 MB.
mat = bpy.data.materials.new("MannequinGrey")
mat.use_nodes = True
bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
bsdf.inputs["Base Color"].default_value = (0.62, 0.62, 0.66, 1.0)
bsdf.inputs["Roughness"].default_value = 0.8
cuerpo.data.materials.clear()
cuerpo.data.materials.append(mat)
for img in list(bpy.data.images):
    bpy.data.images.remove(img)

# Diagnóstico de pesos de dedos.
nombres = {g.index: g.name for g in cuerpo.vertex_groups}
cuenta = {}
for v in cuerpo.data.vertices:
    if v.groups:
        g = max(v.groups, key=lambda x: x.weight)
        cuenta[nombres[g.group]] = cuenta.get(nombres[g.group], 0) + 1
for n in sorted(cuenta):
    if "Hand" in n:
        print("PESO", n, cuenta[n])


def exportar(nombre):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for o in rig.children:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(AQUI, nombre), export_format="GLB",
                              use_selection=True, export_animations=False,
                              export_image_format="NONE", export_texcoords=False,
                              export_morph=False)
    print("EXPORTADO", nombre, os.path.getsize(os.path.join(AQUI, nombre)))


exportar("gxdk_test_mannequin_body.glb")


def es_brazo(nombre):
    n = nombre.split(":")[-1]
    for lado in ("Left", "Right"):
        if n.startswith(lado):
            resto = n[len(lado):]
            if resto in ("Arm", "ForeArm") or resto.startswith("Hand"):
                return True
    return False


bm = bmesh.new()
bm.from_mesh(cuerpo.data)
capa = bm.verts.layers.deform.verify()
fuera = []
for f in bm.faces:
    brazo = 0
    for v in f.verts:
        pesos = v[capa]
        total = sum(pesos.values()) or 1.0
        if sum(w for g, w in pesos.items() if es_brazo(nombres[g])) / total >= 0.85:
            brazo += 1
    if brazo < len(f.verts):
        fuera.append(f)
bmesh.ops.delete(bm, geom=fuera, context="FACES")
bm.to_mesh(cuerpo.data)
bm.free()
cuerpo.name = "MannequinArms"
print("BRAZOS tris", sum(len(p.vertices) - 2 for p in cuerpo.data.polygons))
exportar("gxdk_test_mannequin_arms.glb")
