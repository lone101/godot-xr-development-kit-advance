# Modelos y huesos: `GXDKBoneProfile`

> **Cuándo leer:** añades un avatar nuevo o falla la detección de huesos.
> **Fuentes:** `body/gxdk_bone_profile.gd` (159 líneas).

## Requisitos del modelo

- Humanoide con `Skeleton3D`, en **metros**, de pie sobre su origen y con el frente a **+Z**. Si
  el frente es otro, se detecta por los pies (`foot` → `toes`); si falla, fija
  `GXDKPlayerAvatar.model_forward`.
- Brazos solos: basta con brazo, antebrazo y mano (con o sin dedos). **Cierra el corte del
  hombro** (tapa o muñón modelado): con el brazo bajado desde la T, un corte abierto e irregular
  parece desde fuera una placa aplastada pegada al brazo. No es el giro ni la piel
  (`test_arm_shoulder`); `tests/models/tapar_brazos.py` tapa un `.glb` ya exportado.
- Cuerpo completo: también piernas y pies.
- El esqueleto puede venir girado o escalado dentro del modelo: se compensa.

## Detección automática

Sin perfil (o con `bone_names` vacío) se prueban las convenciones conocidas y gana la que encuentra
más huesos:

- humanoide de Godot (retarget);
- VRM (`J_Bip_*`);
- Mixamo, con cualquier prefijo (`mixamorig:`, `Armature_`…).

## Papeles

- Tronco: `hips`, `spine`, `chest`, `upper_chest`, `neck`, `head`.
- Por lado, con sufijo `_l` / `_r`: `shoulder`, `upper_arm`, `lower_arm`, `hand`, `upper_leg`, `lower_leg`,
  `foot`, `toes`.
- Dedos: cadenas de 3 huesos, `thumb|index|middle|ring|little` + `_l1.._l3` / `_r1.._r3`.

Si la detección falla, crea un `GXDKBoneProfile` con `bone_names` (papel → hueso) solo para los papeles
sueltos y asígnalo a `GXDKPlayerAvatar.bone_profile`.

API: `resolve(skel)`, `detect(skel, overrides)` (estática), `find_bone(skel, bone_name)`
(acepta prefijos).

## Modelo de ejemplo del kit

`tests/models/gxdk_test_mannequin_body.glb` y `..._arms.glb`: un maniquí generado y riggeado con
Meshy (esqueleto Mixamo con dedos, en T), sin texturas. Es el que usa el
[banco de pruebas](../pruebas/banco-de-pruebas.md); origen, prompt y licencia en
[modelos y licencias](../pruebas/modelos-y-licencias.md). Sirve también de ejemplo de modelo que
`GXDKBoneProfile` detecta sin perfil.

## Añadir un modelo (pipeline del proyecto consumidor)

1. **Rig:** si el modelo viene de IA con su propio esqueleto, se rehace con los nombres VRM. El juego
   lo hizo con `tools/blender/rig_mari_calle.py`: mide las articulaciones con cortes de la malla, usa
   53 huesos `J_Bip_*` y corrige los pesos de la coleta y de los dedos (DEC-115).
2. **Exportar** `.glb`: malla y rig, sin texturas embebidas, albedo aparte (2048 px como mucho) y
   material externo en el `.import`.
3. **Brazos solos:** un modelo aparte, con los brazos cortados a unos 13 cm del eje.
4. **Medir:** largo de mano y brazo (`poc/cuerpo_xr/medir_mano.gd`) para elegir `arms_scale`
   o decidir si conviene calibrar (DEC-143 / DEC-213).
5. **Probar** sin casco en los tres modos: en el kit, cambiando `ARMS_MODEL` y `BODY_MODEL` de
   `tests/gxdk_test_bench.gd` ([pruebas](pruebas-y-depuracion.md)).

Presupuesto orientativo en Quest 3: unos 20.000 triángulos para el cuerpo con unos 3.100 por mano.
Las manos son lo que más se ve, así que no las reduzcas al decimar.
