# Locomoción

> **Cuándo leer:** añades o ajustas movimiento del jugador.
> **Fuentes:** `player/components/gxdk_locomotion_handler.gd`, `player/movement_providers/`,
> `player/teleport_function/gxdk_teleport.gd`, `tests/test_walk_movement.gd`; decisión
> [KIT-08](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n). Arquitectura:
> [rig-jugador.md](../arquitectura/rig-jugador.md).

## `GXDKDirectMovement` (`GXDKMovementProvider`)

| Propiedad | Por defecto | Nota |
|---|---|---|
| `movement_action` | `"primary"` | Cámbiala si tu action map usa otro nombre (en el juego era `"move"`). |
| `forward_movement_speed` | 5,0 m/s | |
| `strafe_movement_speed` | 0,0 | Sin desplazamiento lateral salvo que lo configures. |
| `movement_acceleration` | 15,0 | |
| `rotation_speed` | 90°/s | Solo con `rotation_step_angle = 0`. |
| `rotation_step_angle` | 0 | 0 = giro suave; > 0 = giro a pasos de ese ángulo. |

## Proveedor propio

```gdscript
class_name MiMovimiento
extends GXDKMovementProvider

func _process_locomotion(delta: float) -> void:   # sin super(); aún no es virtual
	var cuerpo := _character_body
	# Ajusta solo cuerpo.velocity (X/Z). Gravedad y move_and_slide() los hace
	# GXDKLocomotionHandler.
	if _locomotion_handler.is_on_floor():
		pass
```

- Se activa y desactiva con `enabled`.
- `_get_configuration_warnings()` avisa si falta el `CharacterBody3D` ancestro o el handler.
- Ejemplo completo: [`GXDKWalkMovement`](#gxdkwalkmovement-gxdkmovementprovider), abajo.

## `GXDKWalkMovement` (`GXDKMovementProvider`)

`player/movement_providers/gxdk_walk_movement.gd` ([KIT-08](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)).
Locomoción a pie con dos sticks, para escenas en el suelo. Viene de `LocomocionPie` del juego
(2026-11-28). Se pone **como hijo del `CharacterBody3D`** del jugador, junto al
`GXDKLocomotionHandler`. No hace falta colgarlo de una mano: lee los mandos de los trackers del
`XRServer` por mano (`left_hand`, `right_hand`), así que funciona sin nodos `XRController3D` y con el
[simulador de escritorio](simulador-de-escritorio.md) (`W A S D` el stick izquierdo, flechas el
derecho).

| Stick | Qué hace |
|---|---|
| De andar (`move_hand`, izquierdo) | Adelante, atrás y de lado, solo con los pies en el suelo. Al soltarlo se para en seco; en el aire conserva la velocidad. |
| De girar (`turn_hand`, derecho), eje X | Giro a pasos (un paso por empujón: hay que soltar por debajo de `release_threshold` para el siguiente) o suave, alrededor del eje del cuerpo, que en GXDK está bajo el cuello. |
| De girar, eje Y | Arriba salta (`jump_enabled`), abajo alterna agachado (`crouch_enabled`). Cada uno una vez por empujón. Agachado solo baja la velocidad: la altura de la cámara la da el visor. |

### Propiedades

| Grupo | Propiedad | Por defecto | Nota |
|---|---|---|---|
| | `enabled` | true | De `GXDKMovementProvider`. |
| Input | `move_action` / `turn_action` | `"primary"` | Acción `Vector2` del action map (en el juego, `"move"`). Pueden ser la misma porque son de manos distintas. |
| | `move_hand` / `turn_hand` | `LEFT` / `RIGHT` | Enum `Hand`. Para zurdos, cámbialas. |
| | `move_dead_zone` | 0,15 | Radial; por encima, la velocidad se reparte de 0 a 1. |
| | `press_threshold` / `release_threshold` | 0,6 / 0,3 | Umbrales del stick de girar (los del juego). |
| Movement | `forward_speed` | 2,5 m/s | |
| | `backward_speed` | 2,0 m/s | |
| | `strafe_speed` | 2,0 m/s | |
| | `acceleration` | 0 | 0 = arranque y parada instantáneos. |
| | `move_direction` | `BODY` | `BODY` (el cuerpo, que en GXDK gira con la cabeza: hacia donde se mira) o `CONTROLLER` (hacia donde apunta el mando de andar, pose `aim`, en horizontal). |
| Turning | `turn_mode` | `SNAP` | `SNAP`, `SMOOTH` o `NONE`. |
| | `snap_turn_angle` | 30° | Solo con `SNAP`. |
| | `smooth_turn_speed` | 90°/s | Solo con `SMOOTH`, con el stick a fondo. |
| Jump and crouch | `jump_enabled` | false | |
| | `jump_velocity` | 4 m/s | Unos 0,8 m de salto con la gravedad de la Tierra (0,78 m medidos con el prefab). |
| | `crouch_enabled` | false | Al apagarlo, se levanta. |
| | `crouch_speed_factor` | 0,5 | |

Variables públicas: `crouched` (se puede poner desde el juego; emite `crouch_changed`) y
`speed_multiplier` (1 = normal; para frenar al jugador con un efecto, una zona o una cinemática,
como el `freno` del juego). Señales: `snap_turned(angle)` (radianes, positivo a la izquierda),
`jumped`, `crouch_changed(is_crouched)`. Método `get_desired_velocity()`: la velocidad horizontal
que pide el stick, en el mundo, sin aplicarla. Avisos de configuración si los dos sticks son el
mismo o si `release_threshold` no es menor que `press_threshold`.

**El salto y `GXDKRaycastBody`.** El PID con el que `GXDKRaycastBody` sujeta el cuerpo al suelo lo
deja en reposo unos centímetros por debajo y frena la subida mientras el cuerpo sigue en esa franja
(el handler aún dice «en el suelo»): con el impulso solo, 4 m/s subían 0,27 m. `GXDKWalkMovement`
mantiene la velocidad del salto sin freno (la balística, restando la gravedad) hasta que el handler
deja de dar suelo o hay techo. Para eso tiene que ir **después** de `GXDKRaycastBody` entre los
hijos del cuerpo; en el prefab, cualquier nodo añadido ya lo está.

### Valores por defecto y confort

- **Velocidad:** 2,5 m/s adelante y 2 hacia atrás y de lado, algo por encima de andar deprisa
  (1,4 m/s) y por debajo de los 3 del juego. Hacia atrás y de lado marea más, por eso va más
  despacio.
- **Sin aceleración:** lo que marea en VR es acelerar (el oído interno no lo siente), así que se
  arranca y se para en seco. Con `acceleration` > 0 se suaviza, a costa del confort.
- **Giro a pasos de 30°,** como el juego: es lo más cómodo para la mayoría y por eso el juego lo
  dejó por defecto y añadió el suave como opción del menú (DEC-03 del juego). Un paso por empujón,
  como en el juego, para que mantener el stick no encadene giros.
- **Salto y agache apagados:** saltar con el stick marea a mucha gente y el agache cambia el
  significado del stick. Se encienden por juego, como en el de origen.
- **Viñeta:** aparte, con [`GXDKComfortVignette`](#viñeta-de-confort-gxdkcomfortvignette) en la
  cámara. `LocomocionPie` no la tenía: la del juego va en el shader de su visor (DEC-104 y DEC-116
  del juego).

### Diferencias con `LocomocionPie` del juego

| En el juego | En el kit |
|---|---|
| Acción `"move"` fija (`ACCION_MOVER`), izquierda anda y derecha gira. | `move_action`/`turn_action` y `move_hand`/`turn_hand`, por defecto `"primary"` (action map de upstream). |
| `velocidad_avance` 3, `velocidad_lateral` 2,5; atrás como adelante. | `forward_speed` 2,5, `backward_speed` 2, `strafe_speed` 2. |
| Sin zona muerta al andar. | `move_dead_zone` 0,15. |
| `giro_suave` (bool) + `angulo_giro_grados` / `velocidad_giro_suave_grados` en grados. | `turn_mode` (`SNAP`/`SMOOTH`/`NONE`), `snap_turn_angle` y `smooth_turn_speed` en radianes. |
| Salto y agache siempre encendidos. | `jump_enabled` y `crouch_enabled`, apagados. |
| `freno` (lo baja `TrajeEspacial.inmovilizar()`, DEC-226). | `speed_multiplier`. |
| Se para si `PausaCombate.menu_abierto()`; `ConfigManager.aplicar_locomocion()` pone `giro_suave`; `TrajeEspacial.set_modo()` pone `enabled`. | Nada del juego: el juego pone `enabled` y `turn_mode`. |
| Adelante es siempre el del cuerpo. | `move_direction` permite el del mando. |
| Sin señales. | `snap_turned`, `jumped`, `crouch_changed`. |

**Para que el juego pase al del kit:** cambiar `LocomocionPie` por `GXDKWalkMovement` en las
escenas a pie (hub, caps. 4, 5, 10 y 11), con `move_action = "move"`, `turn_action = "move"`,
`forward_speed = 3`, `backward_speed = 3`, `strafe_speed = 2,5`, `move_dead_zone = 0`,
`jump_enabled = true` y `crouch_enabled = true`; en `ConfigManager.aplicar_locomocion()` buscar
`"GXDKWalkMovement"` y poner `turn_mode` en vez de `giro_suave`; en `TrajeEspacial`, `freno` pasa a
`speed_multiplier` y `agachado` a `crouched`; y la comprobación de `PausaCombate` se hace poniendo
`enabled = false` al abrir el menú.

### Comprobado

`tests/test_walk_movement.tscn` (2026-11-28, Godot 4.7.2, sin casco, con el simulador y el prefab
`gxdk_character_body_3d.tscn`): con las teclas del simulador, en medio segundo anda 1,21 m
adelante (esperado 1,25), 0,97 atrás y 0,97 de lado (esperado 1,0), sin deriva (2 mm) y para en un
par de fotogramas al soltar; agachado, 0,60 m (0,625). La flecha derecha mantenida da un solo paso
de −30° y la izquierda lo deshace; el giro suave gira 90,0° en un segundo. El salto sube 0,78 m una
sola vez con la flecha mantenida y vuelve al suelo. Andando tres segundos contra una pared, el cuerpo
se queda a 0,30 m de la cara y la cámara a 0,20 m: no la atraviesan. **Pendiente de validar en el casco:** la
comodidad de las velocidades y del giro, el salto con el cuerpo de GXDK y cómo se nota parar en
seco.

## Viñeta de confort: `GXDKComfortVignette`

`effects/vignette/` (clase nueva del fork, issue [#8](https://github.com/lone101/godot-xr-development-kit-advance/issues/8)). Oscurece la periferia de la vista
mientras el jugador se mueve o gira **con locomoción artificial**. Va como **hija de la
`XRCamera3D`** y no se conecta a nada: mide en cada frame de física cuánto se mueve y gira el
`XROrigin3D` (lo que mueven `GXDKWalkMovement`, `GXDKDirectMovement` o un proveedor propio),
aplicado al punto de vista. Andar de verdad por la habitación no la enciende.

| Propiedad | Por defecto | Uso |
|---|---|---|
| `enabled` | `true` | Apagada, se queda en 0 (para una opción de confort del menú). |
| `max_intensity` | 0,8 | Hasta dónde se cierra. |
| `radius`, `softness` | 0,55, 0,3 | Abertura clara a intensidad 1 (1 = borde de la vista) y anchura del degradado. |
| `color`, `layers` | negro, capa 2 | Como `GXDKEffectFade`: el espectador no la ve. |
| `speed_start`, `speed_full` | 0,3 y 2,5 m/s | Rampa de velocidad: nada por debajo, máximo a partir de ahí. |
| `turn_start`, `turn_full` | 20 y 120 °/s | Rampa del giro suave. |
| `snap_angle`, `snap_flash` | 10°, 0,6 | Un giro mayor en un solo frame (giro a pasos) da un destello que se apaga solo. |
| `teleport_distance` | 1 m | Un salto mayor en un frame es un teletransporte y no cuenta. |
| `attack`, `release` | 6 y 2 por segundo | Lo que sube al empezar y lo que baja al parar. |
| `origin_path` | vacío | El `XROrigin3D`; vacío, el primero entre los padres. |

Métodos y señal: `add_impulse(amount)` (destello desde el juego, por ejemplo al ser empujado),
`get_last_motion()` (velocidad y giro medidos) e `intensity_changed(intensity)`. Pinta un cuadrado en
espacio de recorte, como el fundido de GXDK, que cubre cada ojo; solo está visible con intensidad
mayor que 0, así que en reposo no cuesta nada. Probado con `tests/test_comfort_vignette` (andar,
parar, andar de verdad, giro a pasos, giro suave y teletransporte, con captura). Falta el Quest: si
los valores por defecto son cómodos.

## `GXDKTeleport` (`GXDKHandAttachment`)

- Entrada: `teleport_action` = `"primary_click"`, `teleport_action_mode` Toggle/Hold,
  `rotate_action` = `"primary.x"` (subeje de una acción `Vector2`), `max_rotation_speed`.
- Destino: `can_color`, `can_not_color`, `no_target_color`, `max_target_angle` (15°).
- Física: `collision_mask`, `raycast_angle` (30°), `raycast_max_distance` (4 m), `fade_duration`.
- Señales `teleport_started`, `teleport_cancelled`, `teleport_done`; estáticas
  `register_on_teleport(callable)` / `unregister_on_teleport(callable)`.

## `GXDKLocomotionHandler`

Callbacks para no sondear cada frame: `register_on_floor_callback()` (aterrizar, despegar) y
`register_floor_friction_callback()` (cambio de superficie). Útiles para pisadas o sigilo.
