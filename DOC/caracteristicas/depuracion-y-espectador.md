# Depuración y espectador

> **Cuándo leer:** necesitas ver información dentro del visor o grabar desde el PC.
> **Fuentes:** `debug/`, `spectator/`.

## Depuración

| Nodo | Tipo | Uso |
|---|---|---|
| `GXDKLogger` | `Logger` | Recoge los mensajes del motor; `get_entries(clear)`, señal `message_changed`. |
| `debug/gxdk_log.tscn` | `Node3D`, sin `class_name` | Panel 3D que enseña los mensajes del logger en el visor. |
| `GXDKBoneVisualiser` | `Node3D` | Dibuja un esqueleto (manos) para depurar poses. |
| `GXDKPhysicsMonitor` | `Node` | Cuenta los `RigidBody3D` despiertos, dormidos, congelados y que no se pueden dormir (ver abajo). |
| `debug/gxdk_axis.tscn` | sin `class_name` | Ejes de un transform. |
| `debug/gxdk_vector.tscn` | sin `class_name` | Un vector (`place_vector`; corregido en `b29a1fa`). |
| `debug/gxdk_bone.tscn` | escena | Pieza que usa el visor de huesos. |

`GXDKPhysicalMovementHandler.debug_show_info` muestra información del cuerpo en el visor.

### Cuerpos despiertos: `GXDKPhysicsMonitor`

Con Jolt, `PhysicsServer3D.get_process_info(INFO_ACTIVE_OBJECTS)` siempre da 0, y lo que cuesta
física son los cuerpos **despiertos** (KIT-09). Añade un `GXDKPhysicsMonitor` a la escena (o como
autoload) y mira el depurador de Godot, pestaña *Monitores*, grupo **GXDK**: `rigid_bodies_total`,
`_awake`, `_sleeping`, `_frozen` y `_cannot_sleep`. Funciona también con el juego en el Quest y el
depurador remoto.

| Propiedad / método | Uso |
|---|---|
| `enabled`, `update_interval` (0,5 s) | Recorrer la escena cuesta: cuenta cada medio segundo. |
| `root_path` | Desde dónde contar; vacío, todo el árbol. |
| `print_to_console` | Imprime los números cuando cambian. |
| `counts_changed(counts)` | Señal con el diccionario del recuento. |
| `update_counts()`, `count_bodies(root)` (estático) | Contar ahora, o contar a mano desde otro código. |
| `is_jolt()`, `get_engine_warning()` (estáticos) | Si el proyecto usa Jolt; el plugin avisa en el editor si no (P13). |

Si `awake` no baja al dejar la escena quieta, busca agarrables con `can_sleep = false` (el
`GXDKGrabPoint` y el `GXDKRigidBodyBehaviour` lo avisan en el editor, P14) o movidos desde un
script en cada frame. Lo comprueba `tests/test_physics_sleep`.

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
