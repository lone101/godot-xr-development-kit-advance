---
name: gxdk-locomocion
description: Mover al jugador en un juego con GXDK Advance — andar con dos sticks (GXDKWalkMovement: velocidades, giro a pasos o suave, salto, agache, confort), un stick (GXDKDirectMovement), teletransporte (GXDKTeleport), proveedores de movimiento propios (GXDKMovementProvider) y GXDKLocomotionHandler. Úsala al añadir o ajustar el movimiento del jugador, el giro, el salto o el agachado, si el jugador no se mueve con el stick, se mueve en la dirección equivocada, o para decidir valores cómodos para el Quest.
---

# Locomoción con GXDK Advance

Rutas desde la raíz del juego: el kit está en `addons/godot-xr-development-kit/` (abajo,
`<kit>`). Lee `<kit>/DOC/caracteristicas/locomocion.md`; para el árbol del jugador,
`<kit>/DOC/arquitectura/rig-jugador.md#locomoción`.

## Andar con dos sticks: `GXDKWalkMovement`

1. Añade un nodo `GXDKWalkMovement` **como hijo del `CharacterBody3D` del jugador**, junto al
   `GXDKLocomotionHandler` (no en una mano). Lee los sticks de los trackers `left_hand` y
   `right_hand`, así que no necesita nodos `XRController3D` y funciona con el simulador de
   escritorio.
2. Stick de andar: `move_hand` (`LEFT`) con `move_action` (`"primary"`). Stick de girar:
   `turn_hand` (`RIGHT`) con `turn_action`.
3. Por defecto, confort: `forward_speed` 2,5 m/s, `backward_speed` y `strafe_speed` 2 m/s,
   `acceleration` 0 (arranca y para en seco), `turn_mode = SNAP` con `snap_turn_angle` 30°, y
   `jump_enabled` y `crouch_enabled` apagados. `move_direction` (`BODY` por defecto) decide si
   «adelante» es hacia donde mira el cuerpo o la cabeza.
4. Señales: `snap_turned(angle)`, `jumped`, `crouch_changed(is_crouched)`. Desde código:
   `get_desired_velocity()`.

Antes de cambiar los valores de confort, lee por qué son esos:
`<kit>/DOC/caracteristicas/locomocion.md#valores-por-defecto-y-confort`.

## Otras opciones

- **Un solo stick:** `GXDKDirectMovement`.
- **Teletransporte:** `GXDKTeleport` en una mano (es un `GXDKHandAttachment`), con `primary_click`.
- **Viñeta de confort:** un `GXDKComfortVignette` como hijo de la `XRCamera3D`. No hay que
  conectarlo: mide lo que se mueve el `XROrigin3D`. `enabled` para la opción del menú;
  `max_intensity`, `speed_full` y `turn_full` para ajustarla.
- **Movimiento propio** (vehículo, escalada, nadar): hereda de `GXDKMovementProvider` y sobrescribe
  `_process_locomotion(delta)`. `GXDKLocomotionHandler` llama a los proveedores, aplica la gravedad
  y hace `move_and_slide()`. Ejemplo en `<kit>/DOC/caracteristicas/locomocion.md#proveedor-propio`.

## Errores habituales

- **No se mueve:** el nodo no es hijo del `CharacterBody3D`, el action map no tiene `primary`, o
  no hay tracker de mano (sin casco, usa el simulador: skill `gxdk-sin-casco`).
- **Gira dos pasos con un empujón:** sube `release_threshold`. Hay que soltar el stick por debajo
  de ese valor para dar el siguiente paso.
- **El salto no sube:** `jump_enabled` está apagado por defecto.
- **Agachado no baja la cámara:** es así a propósito. La altura de la cámara la da el visor;
  agachado solo reduce la velocidad (`crouch_speed_factor`).
- Pendiente de validar en el Quest: si 2,5 m/s y los pasos de 30° son cómodos
  (`<kit>/DOC/modificaciones/decisiones.md#pendiente-de-validar-en-el-casco`).
