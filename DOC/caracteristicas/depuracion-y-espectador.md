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

- `GXDKDesktopSimulator` (`debug/`, KIT-07): cabeza y mandos simulados con teclado y ratón,
  cámara libre (`GXDKFreeCamera`) y capturas. Controles y API en
  [simulador de escritorio](simulador-de-escritorio.md).
- Banco de pruebas automático sin casco en `tests/` ([pruebas](../pruebas/index.md)).

Regla del juego: lanzar Godot desde la terminal siempre con `--xr-mode off` y sin `--headless`
para las pruebas visuales.
