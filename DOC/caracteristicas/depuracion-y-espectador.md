# Depuración y espectador

> **Cuándo leer:** necesitas ver información dentro del visor o grabar desde el PC.
> **Fuentes:** `debug/`, `spectator/`.

## Depuración

| Nodo | Tipo | Uso |
|---|---|---|
| `GXDKLogger` | `Logger` | Recoge los mensajes del motor; `get_entries(clear)`, señal `message_changed`. |
| `debug/gxdk_log.tscn` | `Node3D`, sin `class_name` | Panel 3D que enseña los mensajes del logger en el visor. |
| `GXDKBoneVisualiser` | `Node3D` | Dibuja un esqueleto (manos) para depurar poses. |
| `debug/gxdk_axis.tscn` | sin `class_name` | Ejes de un transform. |
| `debug/gxdk_vector.tscn` | sin `class_name` | Un vector (`place_vector`; corregido en `b29a1fa`). |
| `debug/gxdk_bone.tscn` | escena | Pieza que usa el visor de huesos. |

`GXDKPhysicalMovementHandler.debug_show_info` muestra información del cuerpo en el visor.

## Espectador

- `GXDKStabilizedCamera` (`Node3D`): sigue la cabeza con interpolación (`weight` 0,08) para un
  vídeo de escritorio estable; `cull_mask`, `make_current()`.
- `spectator/gxdk_spectator_camera.tscn` (sin `class_name`): cámara libre de espectador;
  `show_camera_in_hmd`, `cull_mask`, `make_current()`.

## Pruebas sin casco

El núcleo no trae simulador de escritorio. El proyecto consumidor tiene `ModoSinCasco` (cámara
libre cuando OpenXR no arranca) y escenas de prueba con mandos simulados
(`poc/cuerpo_xr/`, `poc/colision_manos/`), que hacen capturas en varias poses. Son la base
propuesta para un simulador y un banco de pruebas del kit ([backlog](../evolucion/backlog.md)).

Regla del juego: lanzar Godot desde la terminal siempre con `--xr-mode off` y sin `--headless`
para las pruebas visuales.
