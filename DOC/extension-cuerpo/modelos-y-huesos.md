# Modelos y huesos: `PerfilHuesosXR`

> **Cuándo leer:** añades un avatar nuevo o falla la detección de huesos.
> **Fuentes:** `addons/gxdk_cuerpo_xr/perfil_huesos_xr.gd` (114 líneas).

## Requisitos del modelo

- Humanoide con `Skeleton3D`, en **metros**, de pie sobre su origen y con el frente a **+Z**. Si
  el frente es otro, se detecta por los pies (`pie` → `punta_pie`); si falla, fija
  `CuerpoJugadorXR.adelante_modelo`.
- Brazos solos: basta con brazo, antebrazo y mano (con o sin dedos).
- Cuerpo completo: también piernas y pies.
- El esqueleto puede venir girado o escalado dentro del modelo: se compensa.

## Detección automática

Sin perfil (o con `nombres` vacío) se prueban las convenciones conocidas y gana la que encuentra
más huesos:

- humanoide de Godot (retarget);
- VRM (`J_Bip_*`);
- Mixamo, con cualquier prefijo (`mixamorig:`, `Armature_`…).

## Papeles

- Tronco: `caderas`, `columna`, `pecho`, `pecho_alto`, `cuello`, `cabeza`.
- Por lado, con sufijo `_l` / `_r`: `clavicula`, `brazo`, `antebrazo`, `mano`, `muslo`, `pierna`,
  `pie`, `punta_pie`.
- Dedos: cadenas de 3 huesos, `pulgar|indice|corazon|anular|menique` + `_l1.._l3` / `_r1.._r3`.

Si la detección falla, crea un `PerfilHuesosXR` con `nombres` (papel → hueso) solo para los papeles
sueltos y asígnalo a `CuerpoJugadorXR.perfil`.

API: `resolver(skel)`, `detectar(skel, sobrescritos)` (estática), `buscar_hueso(skel, nombre)`
(acepta prefijos).

## Añadir un modelo (pipeline del proyecto consumidor)

1. **Rig:** si el modelo viene de IA con su propio esqueleto, se rehace con los nombres VRM. El juego
   lo hizo con `tools/blender/rig_mari_calle.py`: mide las articulaciones con cortes de la malla, usa
   53 huesos `J_Bip_*` y corrige los pesos de la coleta y de los dedos (DEC-115).
2. **Exportar** `.glb`: malla y rig, sin texturas embebidas, albedo aparte (2048 px como mucho) y
   material externo en el `.import`.
3. **Brazos solos:** un modelo aparte, con los brazos cortados a unos 13 cm del eje.
4. **Medir:** largo de mano y brazo (`poc/cuerpo_xr/medir_mano.gd`) para elegir `escala_brazos`
   o decidir si conviene calibrar (DEC-143 / DEC-213).
5. **Probar** sin casco en los tres modos ([pruebas](pruebas-y-depuracion.md)).

Presupuesto orientativo en Quest 3: unos 20.000 triángulos para el cuerpo con unos 3.100 por mano.
Las manos son lo que más se ve, así que no las reduzcas al decimar.
