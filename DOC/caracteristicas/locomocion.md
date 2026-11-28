# Locomoción

> **Cuándo leer:** añades o ajustas movimiento del jugador.
> **Fuentes:** `player/components/gxdk_locomotion_handler.gd`, `player/movement_providers/`,
> `player/teleport_function/gxdk_teleport.gd`. Arquitectura: [rig-jugador.md](../arquitectura/rig-jugador.md).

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
- Ejemplo real: `LocomocionPie` del proyecto consumidor (avanzar y moverse en lateral, giro a
  pasos de 30° o suave, saltar, agacharse, multiplicador de velocidad). Candidato a módulo del
  kit ([backlog](../evolucion/backlog.md)).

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
