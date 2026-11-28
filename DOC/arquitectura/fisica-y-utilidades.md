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

GXDK no impone capas, pero el demo usa la 1 (`Default`) y la 2 (`Can't pickup`). El cuerpo del
jugador choca con las capas 1-8. Convención del proyecto consumidor, útil como referencia:

| Capa | Uso |
|---|---|
| 1 | Mundo estático (suelo, paredes). |
| 2 | Interactuables que se cogen. |
| 19 | Tiradores y pomos (fuera de 1-8, para que el cuerpo del jugador no choque con ellos en las puertas). Es la capa por defecto de `GXDKHandle` (`DEFAULT_LAYER`). |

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
[medidas](../pruebas/medidas-fisica-por-zonas.md)). Con Jolt, `INFO_ACTIVE_OBJECTS` da siempre 0.
