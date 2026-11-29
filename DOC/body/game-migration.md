# Migrating the game to `body/`

> **When to read:** you move *the game* (or another project with `gxdk_cuerpo_xr`)
> to the kit's body extension, or you look for the new name of something in the game's module.
> **Sources:** `body/` (commits `f808fa3`..`ac09759`), the game's `addons/gxdk_cuerpo_xr/` as of
> 2026-11-28 (the module's last commit, `c88d9256`). Decisions: KIT-03, KIT-04.

The module was brought on 2026-11-28 with the **same behaviour** and an English API (KIT-04). The
game still has its copy in `addons/gxdk_cuerpo_xr/`: both can coexist, because the class names and
UIDs are different. There are no Spanish aliases: migrating means renaming.

## Files and classes

| Game (`addons/gxdk_cuerpo_xr/`) | Kit (`addons/godot-xr-development-kit/body/`) |
|---|---|
| `CuerpoJugadorXR` · `cuerpo_jugador_xr.gd` | `GXDKPlayerAvatar` · `gxdk_player_avatar.gd` |
| `ManoColisionXR` · `mano_colision_xr.gd` | `GXDKAvatarCollisionHand` · `gxdk_avatar_collision_hand.gd` |
| `ModificadorBrazosXR` · `modificador_brazos_xr.gd` | `GXDKArmsModifier3D` · `gxdk_arms_modifier3d.gd` |
| `ModificadorCuerpoXR` · `modificador_cuerpo_xr.gd` | `GXDKFullBodyModifier3D` · `gxdk_full_body_modifier3d.gd` |
| `ModificadorMandoXR` · `modificador_mando_xr.gd` | `GXDKControllerFingersModifier3D` · `gxdk_controller_fingers_modifier3d.gd` |
| `AntebrazoColisionXR` · `antebrazo_colision_xr.gd` | `GXDKForearmCollision` · `gxdk_forearm_collision.gd` |
| `PuntoAgarreXR` · `punto_agarre_xr.gd` | `GXDKShapeGrabPoint` · `gxdk_shape_grab_point.gd` |
| `PerfilHuesosXR` · `perfil_huesos_xr.gd` | `GXDKBoneProfile` · `gxdk_bone_profile.gd` |
| `IKDosHuesos` · `ik_dos_huesos.gd` | `GXDKTwoBoneIK` · `gxdk_two_bone_ik.gd` |
| `jugador_xr.tscn` (root `JugadorXR`) | `gxdk_avatar_character_body_3d.tscn` (root `GXDKAvatarCharacterBody3D`) |
| `poses/dedos_sueltos.tres` | `poses/gxdk_fingers_relaxed.tres` |
| `poses/dedos_en_mando.tres` | `poses/gxdk_fingers_on_controller.tres` |
| `poses/dedos_cerrados.tres` | `poses/gxdk_fingers_closed.tres` |
| `poses/dedos_agarre.tres` | `poses/gxdk_fingers_grab.tres` |

Scene nodes: `CuerpoJugadorXR` → `GXDKPlayerAvatar`, `AntebrazoIzquierdo` →
`LeftForearmCollision`, `AntebrazoDerecho` → `RightForearmCollision`. The modifiers the avatar
creates are named like their class (`GXDKArmsModifier3D`, `GXDKFullBodyModifier3D`,
`GXDKControllerFingersModifier3D`).

## `CuerpoJugadorXR` → `GXDKPlayerAvatar`

| Game | Kit |
|---|---|
| `enum Modo { MANOS_GXDK, BRAZOS_IK, CUERPO_COMPLETO }`, `modo` | `enum Mode { GXDK_HANDS, IK_ARMS, FULL_BODY }`, `mode` |
| signal `modo_cambiado(modo)` | `mode_changed(mode)` |
| signal `antebrazos_colocados` | `forearms_placed` |
| `MANO_GXDK` | `GXDK_HAND_SCENES` |
| `escena_brazos`, `escena_cuerpo`, `perfil` | `arms_scene`, `body_scene`, `bone_profile` |
| `camara_path`, `mano_izquierda_path`, `mano_derecha_path` | `camera_path`, `left_hand_path`, `right_hand_path` |
| `adelante_modelo`, `proyectar_sombra` | `model_forward`, `cast_shadows` |
| `altura_hombros`, `hombros_atras` | `shoulder_drop`, `shoulder_back` |
| `escala_brazos`, `largo_brazo_jugador`, `escalar_por_brazo` | `arms_scale`, `player_arm_length`, `scale_by_arm_length` |
| `largo_mano_jugador`, `proporcion_mano`, `alargar_max` | `player_hand_length`, `hand_ratio`, `max_arm_lengthen` |
| `seguimiento_giro` | `yaw_follow_speed` |
| `ajustar_a_altura`, `altura_ojos_jugador` | `match_eye_height`, `player_eye_height` |
| `umbral_giro_torso`, `recentrado_torso` | `torso_turn_threshold`, `torso_recenter_speed` |
| `ocultar_cabeza`, `mascara_suelo` | `hide_head`, `floor_mask` |
| inspector groups "Brazos", "Cuerpo completo" | "Arms", "Full body" |
| `get_modelo()`, `get_esqueleto()` | `get_model()`, `get_skeleton()` |
| `gesto(lado, tipo, fuerza)` with `&"impulso"` / `&"apoyo"` | `gesture(side, type, strength)` with `&"recoil"` / `&"press"` |
| `get_escala_brazos()`, `get_escala_modelo()`, `get_escala_manos()` | `get_arms_scale()`, `get_model_scale()`, `get_hands_scale()` |
| `get_marco_antebrazo(lado)`, `get_marco_mano(lado)`, `get_codo(lado)` | `get_forearm_frame(side)`, `get_hand_frame(side)`, `get_elbow(side)` |
| `get_radio_antebrazo(lado, hasta, percentil)` | `get_forearm_radius(side, up_to, percentile)` |

## `ManoColisionXR` → `GXDKAvatarCollisionHand`

| Game | Kit |
|---|---|
| signal `representacion_cambiada(externa)` | `representation_changed(external)` |
| `representacion_externa`, `mano_cubierta` | `external_representation`, `hand_covered` |
| `guia_antebrazo`, `grosor_antebrazo`, `antebrazo` | `forearm_guide`, `forearm_thickness`, `forearm` |
| `holgura_palma`, `dedos_mando` | `palm_clearance`, `controller_fingers` |
| `get_modificador_mando()`, `get_mano_del_mando()` | `get_controller_fingers_modifier()`, `is_controller_hand()` |
| `get_tracked_transform_crudo()` | `get_raw_tracked_transform()` |
| `tiene_objetivo_externo()`, `tiene_algo_cogido()` | `has_external_target()`, `is_holding()` |
| `get_marco_palma()`, `get_marco_palma_vivo()`, `get_esqueleto_mano()` | `get_palm_frame()`, `get_live_palm_frame()`, `get_hand_skeleton()` |
| `encajar_en(ancla, centro, normal, eje, holgura, prioridad)` | `attach_palm_to(anchor, center, normal, axis, clearance, priority)` |
| `soltar_encaje(ancla)` | `detach_palm(anchor)` |
| `encajar_pickup(pickup, cuerpo, holgura)` (static) | `attach_pickup_palm(pickup, body, clearance)` |
| `normal_hacia(cuerpo, punto)` (static) | `nearest_face_normal(body, point)` |
| `pose_palma_sobre(centro, normal, eje, holgura)` | `get_palm_pose_on(center, normal, axis, clearance)` |
| `get_cierre_dedos()` | `get_finger_curl()` |
| `marco_palma_escena()`, `marco_palma_esqueleto()`, `marco_palma()` (static) | `palm_frame_from_scene()`, `palm_frame_from_skeleton()`, `palm_frame()` |
| `vista_previa_externa(ocultar)` | `preview_external(hide_mesh)` |
| `fijar_formas_avatar(palma, tamano_palma, falanges)`, `quitar_formas_avatar()` | `set_avatar_shapes(palm, palm_size, phalanges)`, `clear_avatar_shapes()` |
| shapes `PalmaAvatar`, `FalangeAvatarN` | `AvatarPalm`, `AvatarPhalanxN` |

## Modifiers, forearm, grab point and profile

| Game | Kit |
|---|---|
| `ModificadorBrazosXR.manos`, `alargar`, `coste_contacto_us` | `GXDKArmsModifier3D.hands`, `lengthen`, `contact_cost_us` |
| `accion_gatillo`, `accion_agarre` | `trigger_action`, `grip_action` |
| `curva_gatillo`, `curva_agarre`, `curva_pulgar`, `curva_reposo` | `trigger_curl`, `grip_curl`, `thumb_curl`, `rest_curl` |
| `reparto_giro`, `direccion_codo`, `desliz_hombro`, `estirar_brazo` | `twist_share`, `elbow_direction`, `shoulder_slide`, `arm_stretch` |
| `formas_avatar`, `grosor_dedo`, `radio_dedo_min`, `grosor_palma_min`, `largo_punta` | `avatar_shapes`, `finger_thickness`, `min_finger_radius`, `min_palm_thickness`, `tip_length` |
| `dedos_de_gxdk`, `dedos_tocan` | `copy_gxdk_fingers`, `fingers_touch` |
| `pasos_contacto`, `lado_contacto`, `refresco_contacto` | `contact_steps`, `contact_offset`, `contact_refresh` |
| `escala_mano_cubierta`, `estirar_guiado`, `retroceso`, `avance_apoyo` | `covered_hand_scale`, `guided_stretch`, `recoil`, `press_advance` |
| `gesto()`, `configurar()`, `get_marco_antebrazo()`, `get_marco_mano()`, `get_codo()` | `gesture()`, `configure()`, `get_forearm_frame()`, `get_hand_frame()`, `get_elbow()` |
| `ModificadorCuerpoXR.camara`, `excluir`, `ojos` | `GXDKFullBodyModifier3D.camera`, `exclude`, `eye_offset` |
| `ModificadorCuerpoXR.ocultar_cabeza` (scales the bone) | No longer exists: `GXDKPlayerAvatar.hide_head` hides the head by splitting the mesh (KIT-13). |
| `reparto_inclinacion`, `giro_columna` | `tilt_share`, `spine_twist` |
| `mascara_suelo`, `umbral_paso`, `umbral_giro_pie`, `duracion_paso`, `altura_paso` | `floor_mask`, `step_threshold`, `foot_turn_threshold`, `step_duration`, `step_height` |
| `ancho_pies`, `direccion_rodilla`, group "Piernas" | `stance_width`, `knee_direction`, group "Legs" |
| `configurar()`, `altura_ojos_reposo()` | `configure()`, `rest_eye_height()` |
| `ModificadorMandoXR.mano` | `GXDKControllerFingersModifier3D.hand` |
| `pose_suelta`, `pose_mando`, `pose_cerrada`, `pose_agarre` | `relaxed_pose`, `controller_pose`, `closed_pose`, `grab_pose` |
| `accion_gatillo`, `accion_agarre`, `accion_toque_gatillo`, `accion_toque_pulgar`, `rapidez` | `trigger_action`, `grip_action`, `trigger_touch_action`, `thumb_touch_actions` (a list; `thumb_touch` goes in it), `blend_speed` (the thumb has `thumb_blend_speed`, KIT-12) |
| `AntebrazoColisionXR.lado` (`"Izquierdo"`, `"Derecho"`) | `GXDKForearmCollision.side` (`"Left"`, `"Right"`) |
| `mano_path`, `cuerpo_path` (`../CuerpoJugadorXR`) | `hand_path`, `avatar_path` (`../GXDKPlayerAvatar`) |
| `cobertura`, `margen_muneca`, `tramo_mano`, `paso_barrido` | `coverage`, `wrist_margin`, `hand_zone`, `sweep_step` |
| `distancia_salto`, `zona_muerta`, `get_desvio()` | `jump_distance`, `dead_zone`, `get_offset()` |
| `PuntoAgarreXR.Forma { CAJA, CILINDRO, ESFERA }`, `forma` | `GXDKShapeGrabPoint.GrabShape { BOX, CYLINDER, SPHERE }`, `grab_shape` |
| `tamano`, `caras`, `holgura`, `margen`, `hundir_dedos` | `size`, `faces`, `clearance`, `edge_margin`, `finger_sink` |
| `apoyo_para(palma, mira)` | `get_support(palm, facing)` |
| `PerfilHuesosXR.nombres`, `resolver()`, `detectar()`, `buscar_hueso()` | `GXDKBoneProfile.bone_names`, `resolve()`, `detect()`, `find_bone()` |
| `PAPELES_CENTRO`, `PAPELES_LADO`, `DEDOS`, `CONVENCIONES` | `CENTER_ROLES`, `SIDE_ROLES`, `FINGERS`, `CONVENTIONS` |
| `IKDosHuesos.largos()`, `resolver()`, `apuntar()` | `GXDKTwoBoneIK.lengths()`, `solve()`, `aim_bone()` |

### Bone roles (`bone_names` keys)

| Game | Kit |
|---|---|
| `caderas`, `columna`, `pecho`, `pecho_alto`, `cuello`, `cabeza` | `hips`, `spine`, `chest`, `upper_chest`, `neck`, `head` |
| `clavicula`, `brazo`, `antebrazo`, `mano` (+ `_l` / `_r`) | `shoulder`, `upper_arm`, `lower_arm`, `hand` |
| `muslo`, `pierna`, `pie`, `punta_pie` (+ `_l` / `_r`) | `upper_leg`, `lower_leg`, `foot`, `toes` |
| `pulgar`, `indice`, `corazon`, `anular`, `menique` (+ `_l1`…`_r3`) | `thumb`, `index`, `middle`, `ring`, `little` |

A `PerfilHuesosXR` saved in the game (`.tres`) has to be remade as a `GXDKBoneProfile`, with the
new keys.

## What changes besides the names

- **`hand_ratio` is 0.30** (before, `proporcion_mano` was 0.27, tuned to the game's avatar). To look
  the same, the game must set `hand_ratio = 0.27` on its `GXDKPlayerAvatar`.
- The kit's scene **does not hide `OpenXRVisibilityMask`**. The game's does since commit
  `20036f44` without a DEC explaining it; if needed, it goes in the game's scene.
- Comments no longer name the game's characters or pieces; the code is the same.

## Steps for the game to use the kit

Prerequisite: decide how the game consumes the kit (submodule or copy, backlog P0) and do it on a
branch of the game, never on its `main`.

1. Replace `addons/godot-xr-development-kit/` with the kit (it brings `body/`).
2. Replace `res://addons/gxdk_cuerpo_xr/jugador_xr.tscn` with
   `res://addons/godot-xr-development-kit/body/gxdk_avatar_character_body_3d.tscn` in every stage,
   and the `CuerpoJugadorXR`/`Antebrazo*` nodes with their new names in the overrides
   (`[editable path="Player"]`).
3. Rename classes, properties, methods, signals, gestures and roles in the game's scripts
   following the tables above (watch out for `has_method("...")` and `get(&"...")` in strings).
4. Set `hand_ratio = 0.27` for the same look. Calibration (`ConfigManager.medir_cuerpo()`) moves
   to `GXDKBodyCalibration`: steps in [calibration](calibration.md#differences-with-the-game).
5. Delete `addons/gxdk_cuerpo_xr/` when nothing uses it, and run the game's headless tests.
