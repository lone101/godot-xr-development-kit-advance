# Asas, pomos y tiradores

> **Cuándo leer:** quieres una puerta, un cajón, una palanca o un pomo que el jugador coja y mueva
> con la mano, o un asidero que no le haga trepar.
> **Fuentes:** `components/handles/gxdk_handle.gd`, `components/handles/gxdk_handle_joint.gd`,
> `tests/test_handles.gd`; decisión [KIT-10](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n).
> Viene de `TiradorAgarrable`, `PuertaTirador` y `CajonTirador` del juego y de
> `ManoColisionXR.encajar_en()` (hoy `GXDKAvatarCollisionHand.attach_palm_to()`), con DEC-87,
> DEC-199 y DEC-204 (2026-11-28).

## Qué hace

Dos clases que van juntas:

- **`GXDKHandleJoint`** (`Node3D`): la articulación. Va en el eje de la pieza y la pieza cuelga de
  ella (malla, colisión y asas). Mientras una mano sujeta un asa, sigue al mando dentro de sus
  límites. Tres movimientos:

  | `motion` | Sigue a | Para | `value` en |
  |---|---|---|---|
  | `HINGE` | La posición de la mano alrededor de `axis` | Puertas, tapas, palancas | grados |
  | `SLIDER` | La posición de la mano a lo largo de `axis` | Cajones, correderas | metros |
  | `TWIST` | El giro de la muñeca alrededor de `axis` | Pomos, grifos, válvulas, diales | grados |

- **`GXDKHandle`** (`StaticBody3D`): el asa que coge `GXDKPickup`. Va dentro de la pieza, con su
  `CollisionShape3D` sobre el asa. Coloca la mano en el asa y le pasa el mando a la articulación
  (el `GXDKHandleJoint` más cercano entre sus ancestros, o `joint`). Sin articulación es un asidero
  fijo que solo emite señales.

```text
Puerta (GXDKHandleJoint, en la bisagra: motion HINGE, axis UP, 0..90)
├── Hoja (AnimatableBody3D, capa 1)       ← colisión de la pieza
│   └── CollisionShape3D, MeshInstance3D
└── Tirador (GXDKHandle, capa 19)         ← lo que se coge
    ├── CollisionShape3D (esfera de 4 cm)
    └── MeshInstance3D
```

En el editor, `value` mueve el nodo: sirve para ver la pieza abierta. El `transform` guardado
incluye `value`. Si se crea la articulación por código, se cambia `value` después de añadirla al
árbol (fuera del árbol solo se guarda el número).

## No lanza al jugador ni le hace trepar

GXDK coge los `StaticBody3D`, los `AnimatableBody3D` y los `RigidBody3D` congelados **como
agarraderas estáticas**: mueve al jugador en vez del objeto (ver
[agarre](agarre-y-snap.md#qué-se-puede-coger) y KIT-09). Un asa hecha con un `StaticBody3D` normal
hace trepar: en `test_handles`, tirar 20 cm de uno mueve al jugador 0,2-0,4 m.

`GXDKHandle` resuelve el agarre él mismo: su `_xr_custom_pickup_handler()` devuelve siempre `true`,
así que GXDK no aplica su lógica de cuerpo estático, ni con la pieza bloqueada (`locked`) ni en un
límite. La pieza se mueve de forma cinemática (cambiando su `transform`), sin fuerzas ni joints de
física: no puede empujar ni lanzar a nadie. Con `ignore_player_while_held`, sus cuerpos de
colisión tampoco chocan con el cuerpo del jugador mientras se arrastra; GXDK quita esa excepción
cuando dejan de tocarse, no antes.

**Para trepar**, usa un `StaticBody3D` normal. `GXDKHandle` no tiene opción de trepar: con un
`GXDKLocomotionHandler`, `GXDKPickup._process_locomotion()` se salta la lógica estática de todo
cuerpo que tenga `_xr_custom_pickup_handler`, devuelva lo que devuelva, así que no se podría
ofrecer sin tocar el núcleo.

## Dónde se pone la mano

Por orden:

1. Si el asa tiene un **`GXDKGrabPoint`** hijo, manda él, con sus `finger_poses`, como en
   cualquier objeto de GXDK.
2. Si no, y `palm_normal` no es cero, la palma se pone **sobre el asa**: mirando hacia ella, a
   `palm_clearance` de su centro a lo largo de `palm_normal` y, en una barra, con los nudillos a lo
   largo de `bar_axis` (en un pomo se queda el giro que traía la mano).
   - Con la mano del avatar (`GXDKAvatarCollisionHand`, de `body/`) usa su `attach_palm_to()`, que
     conoce la palma del modelo. `GXDKHandle` lo busca con `has_method()`: no depende de `body/`.
   - Con la mano de GXDK (`GXDKCollisionHand`), el cálculo de GXDK al coger por la superficie
     (`get_pickup_pose_on_handle()`), pero en el centro del asa y con su normal: el punto de palma
     del pickup (`detection_offset`) queda en el sitio.
3. Con `palm_normal` a cero, la mano se queda donde la pone GXDK (sobre la forma de colisión).

La pose se pone como *target override* de GXDK sobre el propio asa: la mano sigue a la pieza
mientras se mueve y GXDK la quita al soltar. En `test_handles` la palma queda a menos de 1 mm de
su sitio, con las dos manos y durante todo el recorrido.

## API

### `GXDKHandleJoint` (`components/handles/gxdk_handle_joint.gd`)

| Propiedad | Por defecto | Qué hace |
|---|---|---|
| `motion` | `HINGE` | `HINGE`, `SLIDER` o `TWIST` (tabla de arriba). |
| `axis` | `Vector3.UP` | Eje en el espacio local del nodo. En `HINGE` y `TWIST`, el ángulo crece girando a izquierdas alrededor del eje (regla de la mano derecha); en `SLIDER`, la distancia crece hacia donde apunta. |
| `min_value`, `max_value` | 0, 90 | Límites de `value` (grados o metros). Para un cajón, p. ej. 0 y 0,35. |
| `value` | 0 | Posición actual, entre los límites. |
| `locked` | `false` | La pieza no se mueve (puerta con llave). Las asas se siguen cogiendo, sin trepar. Si se desbloquea con la mano en el asa, la pieza parte de donde está la mano entonces, sin saltar. |
| `return_value` | 0 | Adónde vuelve al soltarla. |
| `return_speed` | 0 | Grados o metros por segundo a los que vuelve a `return_value` (0 = se queda donde se suelta). Palancas con muelle, puertas que se cierran solas. |
| `ignore_player_while_held` | `true` | Mientras se sujeta, sus cuerpos no chocan con el cuerpo del jugador. |

Señales: `value_changed(value)`, `limit_reached(is_max)` (al llegar a un límite),
`grabbed(handle, pickup)` (la primera mano), `released(handle, pickup)` (la última).

Métodos: `is_held()`, `get_ratio()` (0 en `min_value`, 1 en `max_value`),
`move_to(target, duration = 0.3)` (abre o cierra con una animación; no hace nada mientras se
sujeta). `begin_drag()`, `drag()` y `end_drag()` los llama `GXDKHandle`.

Con dos manos en la misma pieza, mueve la primera; si la suelta, pasa a moverla la otra. Contra un
límite, la referencia de la mano se renueva: al volver, la pieza la sigue en el acto, sin tener que
deshacer lo que la mano se pasó. En `HINGE`, si la mano está a menos de 2 cm del eje
(`MIN_HINGE_RADIUS`), la pieza no se mueve.

### `GXDKHandle` (`components/handles/gxdk_handle.gd`)

| Propiedad | Por defecto | Qué hace |
|---|---|---|
| `collision_layer` / `collision_mask` | capa 19 (`DEFAULT_LAYER` = `GXDKPhysicsLayers.HANDLE`) / 0 | Fuera de las capas 1-8 con las que choca el cuerpo del jugador ([capas](../arquitectura/fisica-y-utilidades.md#capas-de-física)). **Añade la 19 a `GXDKPickup.collision_mask`** (`GXDKPhysicsLayers.PICKUP_MASK` = 262146, capas 2 y 19). |
| `joint` | vacío | Articulación que mueve. Vacío = el `GXDKHandleJoint` ancestro más cercano. |
| `palm_normal` | `Vector3.ZERO` | Hacia dónde sale el asa de su superficie, en el espacio del asa (la palma mira al revés). |
| `bar_axis` | `Vector3.ZERO` | Eje de la barra en el espacio del asa (los nudillos corren por él); cero en un pomo. |
| `palm_clearance` | 0,03 | Del centro del asa al centro de la palma (m). |
| `release_distance` | 0,35 | Si el mando se aleja más que esto (m) de la mano en el asa, se suelta (0 = nunca). Evita que el brazo se quede «enganchado» cuando la pieza llega al límite o está bloqueada. |

Señales: `grabbed(pickup)`, `released(pickup)`. Métodos: `get_joint()`, `is_held()`,
`get_pickup_pose_on_handle(pickup)` y la estática `get_player_body(pickup)` (el cuerpo del jugador
de esa mano). Ganchos de GXDK: `picked_up()`, `_xr_custom_pickup_handler()`, `dropped()`.

## Recetas

| Pieza | Articulación | Asa |
|---|---|---|
| Puerta que se empuja | En la bisagra. `HINGE`, `axis = UP`, 0..90 (o −90..0 si abre hacia el otro lado). | En el pomo, `palm_normal` hacia fuera de la hoja, `bar_axis = UP` si es una barra vertical. Una por cara si se abre desde los dos lados. |
| Cajón | En el frente del cajón cerrado. `SLIDER`, `axis` hacia fuera, 0..0,35. | En el tirador, `bar_axis` a lo largo de la barra. |
| Palanca con muelle | En el eje. `HINGE`, `axis` perpendicular al recorrido, −45..45, `return_speed = 120`. | En la punta. |
| Pomo, grifo o válvula | En el centro. `TWIST`, `axis` hacia fuera de la pared, 0..180 (o varias vueltas: no hay límite de 360°). | En el centro del pomo, `palm_normal = axis`. |
| Puerta con llave | `locked = true` hasta que se abra. | Igual. |
| Asidero que no hace trepar | Ninguna. | Solo `GXDKHandle`. |

Para abrir con un botón o con el puntero, llama a `move_to(max_value)` o `move_to(min_value)`.

## Probado sin casco

`tests/test_handles` (2026-11-28) con `GXDKDesktopSimulator`, con el jugador de GXDK y con el del
avatar en `IK_ARMS` ([banco de pruebas](../pruebas/banco-de-pruebas.md)): coger, mover hasta el
límite y soltar una puerta, un cajón, una palanca con muelle y un pomo hechos con primitivas.
Todo en `OK`: la puerta se para en 90° aunque la mano siga a 105°, el cajón en 0,35 m y se suelta
solo al alejar la mano 40 cm más, la palanca vuelve a 0° en menos de un segundo, el pomo sigue los
150° de la muñeca, la palma queda a menos de 1 mm de su sitio y el jugador se mueve 1-1,3 cm en
toda la prueba (0 con el cajón bloqueado).

**Pendiente de validar en el casco:** la sensación al arrastrar (la pieza sigue al mando sin
inercia ni resistencia), si 0,35 m de `release_distance` es cómodo, cómo se ve la mano de GXDK en
una barra (los nudillos a lo largo de `bar_axis` se han razonado con los ejes de la pose `grip`,
no se han visto con mandos reales) y el giro de muñeca con los pomos.

## Diferencias con el juego

| Juego | Kit |
|---|---|
| `TiradorAgarrable` (`StaticBody3D`, capa 19, esfera creada en `_init`) | `GXDKHandle`: la forma la pone la escena; capa 19 por defecto. |
| `normal_hoja`, `eje_tirador`, `holgura` | `palm_normal`, `bar_axis`, `palm_clearance`. |
| Señales `cogido`, `movido`, `soltado`: quien lo crea mueve la hoja | `grabbed`, `released`; lo mueve `GXDKHandleJoint`. |
| Solo con `ManoColisionXR.encajar_en()` | `attach_palm_to()` con el avatar; con la mano de GXDK, su propio encaje. |
| `PuertaTirador`: busca en el `.glb` el pivote `*_Bisagra*`, la hoja y los tiradores por nombre y crea las asas, el `Area3D` del gatillo y la colisión de la hoja | `GXDKHandleJoint` + `GXDKHandle` colocados en la escena. Buscar nodos por nombre es del juego. |
| `CajonTirador`: alterna abierto o cerrado con una animación al apretar con la mano en el pomo | `SLIDER` que sigue a la mano; `move_to()` para animarlo. |
| La manilla gira al cogerla (`giro_manilla_grados`) | No está: backlog. |
| El gatillo con la mano en el asa alterna (`PulsacionMano`) | No está: un juego puede llamar a `move_to()`. Backlog. |
| Sin límite de distancia | `release_distance`. |
| Sin excepciones con el jugador | `ignore_player_while_held`. |

Para que el juego pase a las clases del kit: sustituir `TiradorAgarrable` por `GXDKHandle` y el
giro de `PuertaTirador._on_agarre_movido()` por un `GXDKHandleJoint` en el pivote (con `min_value`
y `max_value` desde `_rot_cerrada` y `_rot_abierta`). `PuertaTirador` puede seguir creando los
nodos desde el `.glb`, pero ya con las clases del kit.
