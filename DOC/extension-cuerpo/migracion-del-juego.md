# Migración del juego a `body/`

> **Cuándo leer:** pasas *the game* (u otro proyecto con `gxdk_cuerpo_xr`) a la
> extensión de cuerpo del kit, o buscas el nombre nuevo de algo del módulo del juego.
> **Fuentes:** `body/` (commits `f808fa3`..`ac09759`), `addons/gxdk_cuerpo_xr/` del juego a
> 2026-11-28 (último commit del módulo, `c88d9256`). Decisiones: KIT-03, KIT-04.

El módulo se trajo el 2026-11-28 con el **mismo comportamiento** y la API en inglés (KIT-04). El
juego sigue con su copia en `addons/gxdk_cuerpo_xr/`: las dos pueden convivir, porque los nombres
de clase y los UID son distintos. No hay alias en español: al migrar hay que renombrar.

## Ficheros y clases

| Juego (`addons/gxdk_cuerpo_xr/`) | Kit (`addons/godot-xr-development-kit/body/`) |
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
| `jugador_xr.tscn` (raíz `JugadorXR`) | `gxdk_avatar_character_body_3d.tscn` (raíz `GXDKAvatarCharacterBody3D`) |
| `poses/dedos_sueltos.tres` | `poses/gxdk_fingers_relaxed.tres` |
| `poses/dedos_en_mando.tres` | `poses/gxdk_fingers_on_controller.tres` |
| `poses/dedos_cerrados.tres` | `poses/gxdk_fingers_closed.tres` |
| `poses/dedos_agarre.tres` | `poses/gxdk_fingers_grab.tres` |

Nodos de la escena: `CuerpoJugadorXR` → `GXDKPlayerAvatar`, `AntebrazoIzquierdo` →
`LeftForearmCollision`, `AntebrazoDerecho` → `RightForearmCollision`. Los modificadores que crea el
avatar se llaman como su clase (`GXDKArmsModifier3D`, `GXDKFullBodyModifier3D`,
`GXDKControllerFingersModifier3D`).

## `CuerpoJugadorXR` → `GXDKPlayerAvatar`

| Juego | Kit |
|---|---|
| `enum Modo { MANOS_GXDK, BRAZOS_IK, CUERPO_COMPLETO }`, `modo` | `enum Mode { GXDK_HANDS, IK_ARMS, FULL_BODY }`, `mode` |
| señal `modo_cambiado(modo)` | `mode_changed(mode)` |
| señal `antebrazos_colocados` | `forearms_placed` |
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
| grupos del inspector «Brazos», «Cuerpo completo» | «Arms», «Full body» |
| `get_modelo()`, `get_esqueleto()` | `get_model()`, `get_skeleton()` |
| `gesto(lado, tipo, fuerza)` con `&"impulso"` / `&"apoyo"` | `gesture(side, type, strength)` con `&"recoil"` / `&"press"` |
| `get_escala_brazos()`, `get_escala_modelo()`, `get_escala_manos()` | `get_arms_scale()`, `get_model_scale()`, `get_hands_scale()` |
| `get_marco_antebrazo(lado)`, `get_marco_mano(lado)`, `get_codo(lado)` | `get_forearm_frame(side)`, `get_hand_frame(side)`, `get_elbow(side)` |
| `get_radio_antebrazo(lado, hasta, percentil)` | `get_forearm_radius(side, up_to, percentile)` |

## `ManoColisionXR` → `GXDKAvatarCollisionHand`

| Juego | Kit |
|---|---|
| señal `representacion_cambiada(externa)` | `representation_changed(external)` |
| `representacion_externa`, `mano_cubierta` | `external_representation`, `hand_covered` |
| `guia_antebrazo`, `grosor_antebrazo`, `antebrazo` | `forearm_guide`, `forearm_thickness`, `forearm` |
| `holgura_palma`, `dedos_mando` | `palm_clearance`, `controller_fingers` |
| `get_modificador_mando()`, `get_mano_del_mando()` | `get_controller_fingers_modifier()`, `is_controller_hand()` |
| `get_tracked_transform_crudo()` | `get_raw_tracked_transform()` |
| `tiene_objetivo_externo()`, `tiene_algo_cogido()` | `has_external_target()`, `is_holding()` |
| `get_marco_palma()`, `get_marco_palma_vivo()`, `get_esqueleto_mano()` | `get_palm_frame()`, `get_live_palm_frame()`, `get_hand_skeleton()` |
| `encajar_en(ancla, centro, normal, eje, holgura, prioridad)` | `attach_palm_to(anchor, center, normal, axis, clearance, priority)` |
| `soltar_encaje(ancla)` | `detach_palm(anchor)` |
| `encajar_pickup(pickup, cuerpo, holgura)` (estática) | `attach_pickup_palm(pickup, body, clearance)` |
| `normal_hacia(cuerpo, punto)` (estática) | `nearest_face_normal(body, point)` |
| `pose_palma_sobre(centro, normal, eje, holgura)` | `get_palm_pose_on(center, normal, axis, clearance)` |
| `get_cierre_dedos()` | `get_finger_curl()` |
| `marco_palma_escena()`, `marco_palma_esqueleto()`, `marco_palma()` (estáticas) | `palm_frame_from_scene()`, `palm_frame_from_skeleton()`, `palm_frame()` |
| `vista_previa_externa(ocultar)` | `preview_external(hide_mesh)` |
| `fijar_formas_avatar(palma, tamano_palma, falanges)`, `quitar_formas_avatar()` | `set_avatar_shapes(palm, palm_size, phalanges)`, `clear_avatar_shapes()` |
| formas `PalmaAvatar`, `FalangeAvatarN` | `AvatarPalm`, `AvatarPhalanxN` |

## Modificadores, antebrazo, punto de agarre y perfil

| Juego | Kit |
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
| `ModificadorCuerpoXR.ocultar_cabeza` (escala el hueso) | Ya no existe: la cabeza la oculta `GXDKPlayerAvatar.hide_head` separando la malla (KIT-13). |
| `reparto_inclinacion`, `giro_columna` | `tilt_share`, `spine_twist` |
| `mascara_suelo`, `umbral_paso`, `umbral_giro_pie`, `duracion_paso`, `altura_paso` | `floor_mask`, `step_threshold`, `foot_turn_threshold`, `step_duration`, `step_height` |
| `ancho_pies`, `direccion_rodilla`, grupo «Piernas» | `stance_width`, `knee_direction`, grupo «Legs» |
| `configurar()`, `altura_ojos_reposo()` | `configure()`, `rest_eye_height()` |
| `ModificadorMandoXR.mano` | `GXDKControllerFingersModifier3D.hand` |
| `pose_suelta`, `pose_mando`, `pose_cerrada`, `pose_agarre` | `relaxed_pose`, `controller_pose`, `closed_pose`, `grab_pose` |
| `accion_gatillo`, `accion_agarre`, `accion_toque_gatillo`, `accion_toque_pulgar`, `rapidez` | `trigger_action`, `grip_action`, `trigger_touch_action`, `thumb_touch_actions` (lista; `thumb_touch` va en ella), `blend_speed` (el pulgar tiene `thumb_blend_speed`, KIT-12) |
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

### Papeles de los huesos (claves de `bone_names`)

| Juego | Kit |
|---|---|
| `caderas`, `columna`, `pecho`, `pecho_alto`, `cuello`, `cabeza` | `hips`, `spine`, `chest`, `upper_chest`, `neck`, `head` |
| `clavicula`, `brazo`, `antebrazo`, `mano` (+ `_l` / `_r`) | `shoulder`, `upper_arm`, `lower_arm`, `hand` |
| `muslo`, `pierna`, `pie`, `punta_pie` (+ `_l` / `_r`) | `upper_leg`, `lower_leg`, `foot`, `toes` |
| `pulgar`, `indice`, `corazon`, `anular`, `menique` (+ `_l1`…`_r3`) | `thumb`, `index`, `middle`, `ring`, `little` |

Un `PerfilHuesosXR` guardado en el juego (`.tres`) hay que rehacerlo como `GXDKBoneProfile`, con las
claves nuevas.

## Lo que cambia además de los nombres

- **`hand_ratio` vale 0,30** (antes `proporcion_mano` 0,27, ajustado al avatar del juego). Para verse
  igual, el juego debe poner `hand_ratio = 0.27` en su `GXDKPlayerAvatar`.
- La escena del kit **no oculta `OpenXRVisibilityMask`**. La del juego lo hace desde el commit
  `20036f44` sin una DEC que lo explique; si hace falta, se pone en la escena del juego.
- Los comentarios ya no nombran personajes ni piezas del juego; el código es el mismo.

## Pasos para que el juego use el kit

Requisito previo: decidir cómo consume el kit (submódulo o copia, backlog P0) y hacerlo en una rama
del juego, nunca en su `main`.

1. Sustituir `addons/godot-xr-development-kit/` por el kit (trae `body/`).
2. Cambiar `res://addons/gxdk_cuerpo_xr/jugador_xr.tscn` por
   `res://addons/godot-xr-development-kit/body/gxdk_avatar_character_body_3d.tscn` en todas las
   stages, y los nodos `CuerpoJugadorXR`/`Antebrazo*` por sus nombres nuevos en los overrides
   (`[editable path="Player"]`).
3. Renombrar en los scripts del juego clases, propiedades, métodos, señales, gestos y papeles según
   las tablas de arriba (ojo con `has_method("...")` y `get(&"...")` en cadenas).
4. Poner `hand_ratio = 0.27` si se quiere el mismo aspecto.
   La calibración (`ConfigManager.medir_cuerpo()`) pasa a `GXDKBodyCalibration`: pasos en
   [calibración](calibracion.md#diferencias-con-el-juego).
5. Borrar `addons/gxdk_cuerpo_xr/` cuando nada lo use, y pasar las pruebas sin casco del juego.
