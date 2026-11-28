# `GXDKPlayerAvatar`: modos, montaje y escala

> **Cuándo leer:** pones el avatar en una escena, cambias de modo o ajustas su tamaño.
> **Fuentes:** `body/gxdk_player_avatar.gd` (698 líneas).

## Modos

| `mode` | Valor | Qué se ve |
|---|---|---|
| `GXDK_HANDS` | 0 | Las manos de GXDK, como siempre (por defecto). |
| `IK_ARMS` | 1 | `arms_scene` en un **torso virtual** bajo la cámara: hombros a `shoulder_drop` (0,27 m) bajo los ojos y `shoulder_back` (0,07 m) por detrás; el torso sigue la guiñada de la cabeza con `yaw_follow_speed`. |
| `FULL_BODY` | 2 | `body_scene` de pie en el suelo del jugador, escalado a su altura de ojos. El torso sigue a la cabeza cuando el giro pasa de `torso_turn_threshold` (40°) y se recentra despacio (`torso_recenter_speed`). |

- Si falta el modelo del modo pedido, avisa y vuelve a `GXDK_HANDS`.
- Cambiar `mode` en juego reconstruye el avatar (diferido) y emite `mode_changed(mode)`.
- Fuera de `GXDK_HANDS`, las manos de GXDK se ocultan (`external_representation`) pero conservan
  colisión, agarre y puntero.
- En el editor (`@tool`) se ve el modelo en reposo, y las manos de GXDK se ocultan con
  `preview_external()` sin cambiar propiedades guardadas. El modelo no tiene owner: no se
  guarda en la escena.

## Montaje en una stage

1. Instancia `gxdk_avatar_character_body_3d.tscn` (una por stage, llamada `Player`).
2. En `Player/XROrigin3D/GXDKPlayerAvatar` pon `mode` y `arms_scene` y/o `body_scene`.
3. **Obligatorio en `.tscn` con overrides dentro de la instancia:** `[editable path="Player"]` al
   final del fichero. Sin esa línea, el editor y `load()` funcionan, pero **la exportación
   re-empaqueta la escena y descarta los overrides** (en el casco no hay brazos).
4. El código que busca manos debe aceptar `GXDKCollisionHand`; `is GXDKCollisionHand` ya cubre
   `GXDKAvatarCollisionHand`.

## Propiedades

| Grupo | Propiedad | Por defecto | Qué hace |
|---|---|---|---|
| General | `bone_profile` | null | `GXDKBoneProfile` opcional; sin él, autodetección. |
| | `camera_path`, `left_hand_path`, `right_hand_path` | `../XRCamera3D`, `../LeftCollisionHand`, `../RightCollisionHand` | |
| | `model_forward` | (0, 0, 0) | Frente del modelo; 0 = deducirlo de los pies (o +Z). |
| | `cast_shadows` | false | Sombra del avatar; se puede cambiar en juego. En `FULL_BODY` la cabeza oculta proyecta sombra sin verse (`SHADOWS_ONLY`, KIT-13). Lo que el modelo trae sin sombra sigue sin ella. |
| Brazos | `shoulder_drop`, `shoulder_back` | 0,27 / 0,07 m | Torso virtual. |
| | `arms_scale` | 1,0 | Escala sin calibrar. |
| | `player_arm_length` | 0 | Hombro→muñeca real (m). Con > 0 y `scale_by_arm_length`, sustituye a `arms_scale`. |
| | `scale_by_arm_length` | true | Apagado: la calibración no escala (modelos estilizados, DEC-213). |
| | `player_hand_length` | 0 | Muñeca→punta del corazón (m); 0 = `hand_ratio` × brazo. |
| | `hand_ratio` | 0,30 | Mano/brazo de un adulto; menos deja la mano más fina (el juego usa 0,27). 0 = escalar el modelo entero. |
| | `max_arm_lengthen` | 1,6 | Tope del alargado de brazo y antebrazo. |
| | `yaw_follow_speed` | 6,0 | 1/s. |
| Cuerpo completo | `match_eye_height` | true | Ojos del avatar a los del jugador (escala 0,8–1,3). |
| | `player_eye_height` | 0 | 0 = la de `GXDKPhysicalMovementHandler`, o la máxima medida. |
| | `torso_turn_threshold`, `torso_recenter_speed` | 40°, 0,6 | |
| | `hide_head` | true | Separa la cabeza en una malla aparte que no se dibuja ([KIT-13](cuerpo-completo.md#cabeza-oculta-kit-13)). |
| | `hide_neck` | true | Oculta también el cuello (corte al ras de los hombros). |
| | `head_cut_weight` | 0,5 | Peso medio en cabeza y cuello a partir del cual un triángulo se oculta. |
| | `floor_mask` | 1 | Rayo al suelo real (el cuerpo de GXDK flota o se hunde unos cm). |
| | `posture` | `STANDING` | `STANDING`, `SEATED` o `AUTO` ([sentado](cuerpo-completo.md#sentado-kit-14)). |
| | `seated_eye_ratio`, `seated_min_ratio` | 0,85 / 0,55 | `AUTO`: franja de altura de ojos (fracción de la de pie) que cuenta como sentado. |
| | `seated_detect_time` | 1,5 s | `AUTO`: tiempo en esa franja antes de sentarse. |
| | `seat_recenter_distance` | 0,45 m | Sentado, el asiento solo se mueve si la cabeza se aleja más. |

## Escala de los brazos (DEC-143 y DEC-213)

Con un brazo calibrado largo, escalar el modelo entero daba **manos gigantes**. Por eso, en
`IK_ARMS`, la escala pedida se reparte:

- **escala del modelo** (`get_hands_scale()`): hace que la mano mida `player_hand_length` o
  `hand_ratio` × brazo;
- **alargado** (`GXDKArmsModifier3D.lengthen`, hasta `max_arm_lengthen`): brazo y antebrazo se alargan
  a lo largo, sin engordar, hasta el largo pedido.

Ejemplo del juego: su avatar con un brazo calibrado de 60 cm daba escala 1,41 y alargado ×1,21. Un modelo de manos
grandes y brazos cortos se queda en el tope ×1,6 y se ve deforme: en ese caso, apaga
`scale_by_arm_length`, pon `arms_scale` a mano y `max_arm_lengthen = 1` (DEC-213).

El brazo calibrado lo mide `GXDKBodyCalibration` y lo pasa aquí con `apply_targets` o
`GXDKBodyMeasurements.apply_to()` ([calibración](calibracion.md)).

`get_arms_scale()` da la escala total; `get_model_scale()`, la del modelo en cualquier modo.

## API pública

| Método o señal | Devuelve |
|---|---|
| `get_model()`, `get_skeleton()` | Modelo y esqueleto activos (null en `GXDK_HANDS`). |
| `get_head_meshes()` | Geometrías de la cabeza oculta en `FULL_BODY` (vacío sin `hide_head`). |
| `gesture(side, &"recoil" \| &"press", strength)` | Retroceso con la palma abierta, o palma apoyada. |
| `get_forearm_frame(side)` | Marco del antebrazo en el mundo: origen en la muñeca, −Z del codo a la muñeca, +Y hacia el dorso. |
| `get_hand_frame(side)` | Marco de la palma del avatar con los gestos (origen en el centro, Y hacia los dedos, X hacia el índice). |
| `get_elbow(side)` | Codo del último IK, o null. |
| `get_forearm_radius(side, up_to, percentile)` | Grosor del antebrazo medido en la malla en reposo. |
| señal `forearms_placed` | Tras el IK de cada frame: el momento de leer los marcos. |
| señal `mode_changed(mode)` | |
| `is_seated()`, señal `seated_changed(seated)` | Si el cuerpo completo va sentado, y cuándo cambia. |

`side`: 0 izquierda, 1 derecha. Para montar piezas usa estos marcos, **nunca un
`BoneAttachment3D`** (el modelo se crea en juego y no tiene owner).
