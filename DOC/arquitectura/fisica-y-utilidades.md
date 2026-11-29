# Física y utilidades `GXDK`

> **Cuándo leer:** tocas la física de manos u objetos, o ves colisiones o giros raros.
> **Fuentes:** `gxdk.gd` (`class_name GXDK`, todo `static`), `misc/gxdk_linear_pid_controller.gd`.

## Búsqueda de ancestros

`get_xr_controller(n)`, `get_xr_node(n)`, `get_xr_origin(n)`, `get_character_body(n)` y
`get_collision_object(n)` suben por `get_parent()` hasta encontrar el tipo o devuelven `null`.
Úsalas en lugar de rutas fijas.

## Mover cuerpos hacia un objetivo

- `apply_force_to_target(delta, cuerpo, posición, proporción, vel_lineal_padre, vel_angular_padre,
  pos_padre)`: aceleración = (distancia − v·t) / (½·t²). Admite `PhysicsBody3D` (desde
  `605459a`): a un `RigidBody3D` le aplica una fuerza central y a un `PhysicalBone3D`, un impulso
  (fuerza × delta). Con otros tipos hace `push_error` y no hace nada.
- `apply_torque_to_target(...)`: usa el **tensor de inercia completo** desde `41bef8c`; corrige
  giros raros al coger objetos alargados y la rotación de la mano. Desde el parche
  [P7](../modificaciones/parches-al-nucleo.md#p7--gxdkpickup-giro-de-un-physicalbone3d) (2026-11-29)
  admite también `PhysicalBone3D`, al que aplica un impulso de giro (par × delta) porque no tiene
  `apply_torque()`; con otros tipos hace `push_error` y no hace nada.
- `apply_linear_force` / `apply_torque`: `@deprecated` (PID antiguo). No las uses.
- `check_body_collision(cuerpo, transform)`: ¿chocaría si estuviera ahí? (destinos de teletransporte).
- `angle_in_plane()`, `rotation_to_axis_angle()`: ayudas geométricas.

## Excepciones de colisión

- `add_collision_exception(a, b)` / `remove_collision_exception(a, b)` llevan un **contador**. La
  excepción no se quita al llegar a 0: un temporizador compartido (10 Hz,
  `set_collision_check_update_rate()`) espera a que los cuerpos dejen de solaparse. Así dos manos
  que sueltan a la vez no hacen saltar el objeto.
- **Deducidas** (desde `751d0d4`): si A ignora a B y B ignora a C, A y C también se ignoran
  (mano → objeto → pieza encajada). Llevan la marca `inferred` y desaparecen al romperse la cadena.
- **Cuerpo liberado** (parche [P6](../modificaciones/parches-al-nucleo.md#p6--gxdk-excepción-de-un-cuerpo-liberado),
  2026-11-29): si un cuerpo de un par se libera, GXDK quita su excepción del otro (al salir del
  árbol con `queue_free()`, o por RID con una llamada diferida tras `free()`). Sin eso, el servidor
  de física dejaba un nulo en `get_collision_exceptions()` del jugador.

## Capas de física

Convención del kit (KIT-15, 2026-11-29), con constantes en `GXDKPhysicsLayers`
(`misc/gxdk_physics_layers.gd`): máscaras de bits con nombre y `layer(n)` para pasar de número de
capa a máscara. GXDK no la impone (los `collision_mask` de `GXDKPickup`, `GXDKPointer`,
`GXDKTeleport` y `GXDKSnapZone` siguen valiendo 1 por defecto, como en upstream), pero es la que
usan `GXDKHandle`, el banco de pruebas y el estudio KIT-09. Úsala en vez de números sueltos:
`pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK`.

| Capa | Constante | Uso | Quién la usa hoy |
|---|---|---|---|
| 1 | `WORLD` | Mundo estático: suelo, paredes, muebles. | Capa por defecto de Godot: el cuerpo del jugador, las manos (`GXDKCollisionHand`, capa y máscara 1) y lo que no diga otra cosa. |
| 2 | `PICKABLE` | Lo que se coge con la mano. | El juego y las pruebas (`collision_layer = 3`: mundo y agarrable). |
| 3-8 | `PROJECT_SOLID` | Libres para el juego, **chocan con el cuerpo del jugador**. | El juego: 5 (escudo de la mano), 7 (trozos del estallido). |
| 9-18 | (ninguna) | Libres para el juego, sin choque con el jugador. | |
| 19 | `HANDLE` | Asas y pomos: fuera de 1-8 para que el jugador no tropiece con ellas en una puerta. | `GXDKHandle` (`DEFAULT_LAYER`), el juego (`TiradorAgarrable`). |
| 20 | `UI_POINTER` | Paneles de UI que toca el puntero (solo en la máscara de `GXDKPointer`). | El juego (`PanelUI3D`). |
| 21 | `ZONE` | `Area3D` de activación de zonas, que solo miran la sonda del jugador. | Estudio KIT-09 (`tests/bench/`). |
| 22 | `PLAYER_PROBE` | Sonda del jugador para las zonas (cuerpo pequeño, máscara 0). | Estudio KIT-09. |
| 23 | `INACTIVE` | Agarrables inactivos (congelados), fuera de `PICKUP_MASK`, para que no se cojan como estáticos (trepar). | Reservada: la variante B1s de KIT-09, si algún día se implementa. |
| 24-31 | (ninguna) | Libres. | |
| 32 | `GXDK_RESERVED` | **No usar.** `GXDK` la pone un instante en un cuerpo para comprobar si aún toca a otro antes de quitar una excepción de colisión. | `gxdk.gd` (`_on_collision_check_timer()`). |

Máscaras:

| Constante | Valor | Para |
|---|---|---|
| `PLAYER_BODY_MASK` | 255 (capas 1-8) | La máscara del `CharacterBody3D` de `prefabs/gxdk_character_body_3d.tscn`. |
| `PICKUP_MASK` | 262146 (capas 2 y 19) | `GXDKPickup.collision_mask` de un juego con asas. |

Diferencia con el demo de GXDK: llama a la capa 2 `Can't pickup`. El kit sigue al juego, donde la 2
es lo que se coge y los `GXDKPickup` miran solo la 2 (y la 19) para no agarrar paredes y muebles
como si se trepara. Los nombres para el editor (`layer_names/3d_physics/layer_n` en
`project.godot`) están en `GXDKPhysicsLayers.LAYER_NAMES`; el kit no los escribe en el proyecto.

Documenta siempre la `collision_mask` de manos, pickups, suelo, snap zones y rayos de cada escena.

## PID

`GXDKLinearPIDController` (`Resource`) lo usa `GXDKRaycastBody`. Desde `b29a1fa`,
`integral_saturation` del recurso por defecto vale 0,1 (antes 10).

## Jolt

El proyecto consumidor usa Jolt Physics. Con Jolt, empujar dedos con formas de colisión los
separa tarde y tiembla: por eso la extensión apoya los dedos con rayos, no con cuerpos (DEC-204).

Si `project.godot` no fija `physics/3d/physics_engine` (`DEFAULT`), Godot 4.7.2 usa **Godot
Physics**, no Jolt. Con Jolt, un `RigidBody3D` dormido casi no cuesta nada y uno despierto cuesta
1,1-1,5 µs por frame en el PC. Por eso no compensa activar las físicas por zonas: lo que hay que
conseguir es que los agarrables se duerman (KIT-09,
[medidas](../pruebas/medidas-fisica-por-zonas.md)). Con Jolt, `INFO_ACTIVE_OBJECTS` da siempre 0:
para contarlos está `GXDKPhysicsMonitor` ([depuración](../caracteristicas/depuracion-y-espectador.md)).
El plugin avisa en el editor si el proyecto no fija Jolt (P13), y `GXDKGrabPoint` y
`GXDKRigidBodyBehaviour` avisan si su `RigidBody3D` tiene `can_sleep` apagado (P14).
