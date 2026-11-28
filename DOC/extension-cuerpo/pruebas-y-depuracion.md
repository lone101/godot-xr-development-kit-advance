# Pruebas y depuración del cuerpo

> **Cuándo leer:** algo del avatar se ve mal o quieres validar un cambio sin casco.
> **Fuentes:** `tests/` de este repo (KIT-05), que viene de `poc/cuerpo_xr/` y
> `poc/colision_manos/` del proyecto consumidor.

## En el kit

El [banco de pruebas](../pruebas/banco-de-pruebas.md) (`tests/`, desde el 2026-11-28) monta
`gxdk_avatar_character_body_3d.tscn` con un maniquí de ejemplo y prueba sin casco los tres modos,
la colisión de manos, antebrazo y dedos, los dedos con mandos y el agarre por forma, con `OK` o
`FALLO`:

```powershell
python .claude/skills/gxdk-comprobar/comprobar.py --salida "<scratchpad>/comprobar" --pruebas
```

| Prueba del juego | En el kit |
|---|---|
| `poc/cuerpo_xr/prueba_cuerpo` | `tests/test_avatar_modes` |
| `poc/cuerpo_xr/medir_mano.gd` | `tests/measure_hand.gd` |
| (nuevas en el kit) | `tests/test_full_body` (cabeza oculta, sombra, sentado) y `tests/test_arm_shoulder` (brazo junto al hombro) |
| `poc/colision_manos/prueba_colision_manos` | `tests/test_hand_wall` |
| `poc/colision_manos/prueba_antebrazo` | `tests/test_forearm_wall` |
| `poc/colision_manos/prueba_dedos_avatar` | `tests/test_finger_wall` |
| `poc/colision_manos/prueba_dedos_mando` | `tests/test_controller_fingers` |
| `poc/colision_manos/prueba_dedos_agarre` | `tests/test_finger_grab` (objetos genéricos, sin la cápsula) |

Las que dependen de stages u objetos del juego no se traen; ver
[diferencias](../pruebas/banco-de-pruebas.md#diferencias-con-las-pruebas-del-juego).

## Pruebas sin casco (proyecto consumidor)

Siempre con `--xr-mode off` y **sin** `--headless` (hacen capturas):

```powershell
& "C:\GODOT\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --path . --xr-mode off --resolution 960x720 res://poc/cuerpo_xr/prueba_cuerpo.tscn -- 1 <carpeta> traje
```

| Escena | Qué prueba | Argumentos |
|---|---|---|
| `poc/cuerpo_xr/prueba_cuerpo.tscn` | Los tres modos en cuatro poses (de pie, agachada, cabeza girada, andando), desde fuera y desde los ojos. | `<modo 0\|1\|2> <carpeta> [traje\|calle] [brazo calibrado]` |
| `poc/colision_manos/prueba_dedos_agarre.tscn` | Objetos sobre una mesa con contacto de dedos. | `<modo 1\|2> <traje\|calle> <con\|sin_contacto\|sin_gxdk> [carpeta]` |
| `poc/colision_manos/prueba_dedos_mando.tscn` | Cada estado del mando; `DOS_MANOS=1`, `DEPURA_DEDOS=1`, `MANO_DEL_MANDO=1`. | `<modo 0\|1\|2> <traje\|calle> [carpeta]` |
| `poc/colision_manos/prueba_antebrazo.tscn`, `prueba_manos_stage.tscn` | Colisión de antebrazo y manos con mandos simulados. | |
| `poc/colision_manos/prueba_agarre_hub.tscn` | Tiradores y peluches. | |
| `poc/colision_manos/auditar_agarres.gd` | Inventario de cogibles y sus puntos. | |
| `poc/cuerpo_xr/medir_mano.gd` | Largo de mano y brazo de un modelo. | |

Lo que solo se ve en VR (alineación de la palma, sensación del hombro, pasos) queda pendiente de
validar en el casco.

## Avisos

- Sin casco, el cuerpo de GXDK se hunde unos 19 cm: coloca la cámara en coordenadas del mundo y
  toma el suelo con un rayo.
- `GXDKArmsModifier3D` y `GXDKFullBodyModifier3D` no salen en el inspector; búscalos bajo el esqueleto.
- El editor cachea scripts `@tool`, `.glb` y escenas: reinícialo tras cambios hechos fuera.
- Tras cambiar el `.import` de un `.glb` (material externo), `reimport` puede no rehacerlo: borra su
  `.md5` en `.godot/imported/` y vuelve a escanear.

## Síntomas y causas

| Síntoma | Causa probable | Arreglo |
|---|---|---|
| Pecho deformado u hombro desplazado | El mando queda más lejos de lo que alcanza el brazo. | Baja `shoulder_slide` o sube `arm_stretch`. |
| Brazos que se estiran al extenderlos | Avatar más corto que el jugador sin calibrar. | Calibra (`player_arm_length`) o sube `arms_scale`. |
| Manos gigantes | Escala por brazo con manos grandes en el modelo. | `hand_ratio`/`player_hand_length`, o `scale_by_arm_length = false` (DEC-213). |
| Brazos largos y finos | Alargado en el tope `max_arm_lengthen`. | Igual que el anterior. |
| Palma girada respecto al mando | Marco de palma distinto (¿`alternative_hand_scene`?), o mano sacada del mando. | Revisa `get_palm_frame()` y `is_controller_hand()`. |
| Dedos metidos en el objeto | Sin `fingers_touch` o máscara incorrecta. | Activa `fingers_touch`; revisa `collision_mask` de la mano. |
| Palma dentro del objeto | `GXDKGrabPoint` genérico en el centro. | Quítalo o usa `GXDKShapeGrabPoint`. |
| Rodillas dobladas de pie | Escala o suelo mal. | `player_target_eye_height`, `player_eye_height`, `floor_mask`. |
| «must be normalized» en el log | Dedos con brazo alargado. | Ya resuelto con `_rotate_bone_global`; si vuelve, revisa el alargado. |
| En el casco no hay brazos | Falta `[editable path="Player"]` en la escena. | Añádelo. |
| Brazo «aplastado» junto al hombro visto desde fuera | Corte abierto e irregular del modelo de brazos (no es el giro). | Cierra el corte en el modelo (`tests/models/tapar_brazos.py`); compruébalo con `test_arm_shoulder`. |
| Cuerpo agachado con el jugador sentado | `posture = STANDING`. | `SEATED`, o `AUTO` con la altura de pie calibrada (KIT-14). |
| Se ve la cabeza o queda un trozo de cuello delante | `hide_head` apagado, o pesos de cabeza y cuello bajos en ese modelo. | Activa `hide_head`/`hide_neck` o baja `head_cut_weight` (KIT-13). |
