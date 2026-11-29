# Agarre y snap

> **Cuándo leer:** haces cogibles, puntos de agarre, poses de dedos o receptores.
> **Fuentes:** `player/interaction_functions/gxdk_pickup.gd`, `components/decorators/`,
> `components/snapping/`, `hands/poses/`. Flujo completo: [manos-e-interaccion.md](../arquitectura/manos-e-interaccion.md).

## `GXDKPickup` (hijo de la mano)

| Propiedad | Por defecto | Nota |
|---|---|---|
| `enabled` | true | |
| `collision_mask` | 1 | Capas de lo que se puede coger. |
| `detection_radius` / `detection_offset` | 0,3 m / (0, 0, −0,06) | Esfera de detección. |
| `grab_action` | `"grip"` | |
| `grab_toggle` | false | Con teclado siempre es toggle. |
| `two_hand_delay` | 0,5 s | Retardo del «snap» al soltar la segunda mano. |
| `let_go_factor` | 0,3 | Suaviza cuando suelta una mano y la otra sigue. |

API: `has_picked_up()`, `get_picked_up()`, `get_picked_up_grab_point()`, `is_primary()`,
`get_grab_offset()`, `get_xr_collision_hand()`, `get_controller_target()`, `pickup_object()`,
`drop_held_object()`. Estáticas: `get_pickup(padre)`, `picked_up_by(cuerpo, modo, excluir)`,
`picked_up_count(cuerpo)`. Señales: `picked_up(by, what)`, `dropped(by, what)`.

**Ganchos en el objeto cogido** (por `has_method`): `picked_up()`, `dropped()`,
`_xr_custom_pickup_handler(pickup, delta, controller_target, global_target) -> bool` (devuelve
`true` para controlar tú el movimiento) y `get_highlight_meshes()` (resaltado).

## Qué se puede coger

| Cuerpo | Comportamiento |
|---|---|
| `RigidBody3D` | Sigue a la mano con fuerza y par. A dos manos, según `pivot_on_primary`. |
| `RigidBody3D` congelado, o con `grab_as_static_body` | Como estático: se mueve el jugador. |
| `StaticBody3D` / `AnimatableBody3D` | Trepar o apoyarse. Admite dos manos. |
| Con `_xr_custom_pickup_handler` | Lo decide el objeto. Para pomos, puertas, cajones y palancas ya está hecho: [asas y articulaciones](asas-y-articulaciones.md). |
| `PhysicalBone3D` (desde `605459a`) | Sigue la posición y, desde el parche P7 (2026-11-29), la orientación, con impulsos. |

## `GXDKGrabPoint`

`enabled`, `left_hand`, `right_hand`, `exclusive`, `highlight_mode` (Highlight, Only if not
picked up, Disabled), `finger_poses`, `open_finger_poses`. Para el editor: `show_hand`,
`test_trigger`, `test_grip`. Punto de extensión: `get_hand_transform(hand_position) -> Transform3D`.

Para decidir el punto y la pose de dedos en el editor, con los dedos cerrados solos sobre el
objeto, usa el panel «GXDK Grab Pose» ([herramienta de agarre](herramienta-de-agarre.md)).

Para agarres que se adaptan a la forma del objeto, usa `GXDKShapeGrabPoint` de la extensión
([dedos-y-agarre.md](../extension-cuerpo/dedos-y-agarre.md)).

## `GXDKRigidBodyBehaviour` (hijo del `RigidBody3D`)

`pivot_on_primary`, `grab_as_static_body`. Se busca con `get_behaviour_node(cuerpo)`.

## Poses de dedos

- `GXDKFingerPoses` (`Resource`): por dedo, `*_enabled`, `*_spread` y tres curvas. El pulgar usa
  `thumb_spread` (en X, hacia la palma), `thumb_metacarpal_curl` (en Z, lo cruza) y dos curvas.
  En reposo, la yema del pulgar de GXDK cae unos 8 cm hacia fuera.
- `GXDKFingerPosesModifier3D` aplica una pose a un esqueleto.
- `GXDKHandPose` (`Node3D`): pose por acción (`pose_action`).

## Snap

- `GXDKSnapPoint`: marcador sin propiedades, hijo del objeto.
- `GXDKSnapZone`: `radius`, `require_group` / `exclude_group` (grupo del cuerpo), `detection_mask`,
  efecto imán, señales `captured` / `released`, y gizmo en el editor.
- Filtros por grupo del snap point (desde `99652f8`/`ea4030c`): `require_snap_point_group` /
  `exclude_snap_point_group` (`String`, vacíos por defecto). Si hay `require_snap_point_group`, un
  cuerpo sin `GXDKSnapPoint` no se acepta.
- `get_captured_node() -> PhysicsBody3D` devuelve el cuerpo capturado (desde `825288d`).
- Al capturar y al soltar, la zona llama a `captured(zona)` / `released(zona)` en el cuerpo si
  tiene esos métodos, antes de emitir sus señales (desde `825288d`).
