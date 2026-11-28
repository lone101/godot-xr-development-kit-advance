# Simulador de escritorio

> **Cuándo leer:** quieres jugar o probar una escena del kit sin casco, con teclado y ratón, o
> pilotar los mandos desde un script.
> **Fuentes:** `debug/gxdk_desktop_simulator.gd`, `debug/gxdk_free_camera.gd`,
> `tests/test_desktop_simulator.gd`; decisión [KIT-07](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n).
> Viene de `ModoSinCasco` y `CamaraLibre` del juego (2026-11-28).

## Qué hace

`GXDKDesktopSimulator` (`Node`) registra en el `XRServer` un tracker de cabeza (`head`) y dos de
mando (`left_hand`, `right_hand`) y los mueve con el teclado y el ratón. Todo lo de GXDK que lee
trackers funciona igual que con el visor: la `XRCamera3D`, los `XRController3D`, las
`GXDKCollisionHand`, `GXDKPickup`, `GXDKPointer`, `GXDKDirectMovement`, `GXDKTeleport`, el botón
de mantener de la pantalla de carga y la altura de `GXDKPhysicalMovementHandler` (sin el error
`Couldn't locate head tracker!`).

Además:
- Hace actual cada fotograma la `XRCamera3D` del `XROrigin3D` actual. Sin esto, sin sesión XR la
  ventana queda en negro. Sigue a la staging: en la pantalla de carga usa el origen de la staging
  y, al cargar la stage, el suyo.
- Trae una cámara libre, `GXDKFreeCamera` (`F2`).
- Guarda capturas sin la línea de estado (`F12`).
- Enseña una línea de estado arriba a la izquierda y la ayuda con `F1`.

Las poses van en el espacio del `XROrigin3D` (como las de un visor). La cabeza está quieta a
`head_height` sobre el origen y solo gira, y las manos se guardan **en el espacio de la cabeza**:
acompañan a la mirada. El jugador se mueve con los sticks simulados, por los proveedores de
movimiento que tenga la escena.

## Activarlo

**Como autoload** (recomendado: sigue a la escena aunque cambie, y se crea antes que el jugador):
Proyecto → Configuración → Autoload, ruta
`res://addons/godot-xr-development-kit/debug/gxdk_desktop_simulator.gd`, nombre
`GXDKDesktopSimulator`. **Como nodo**: añádelo en cualquier parte de la escena; si va después del
jugador, este no encuentra el tracker de cabeza en su `_ready()` y avisa una vez.

| `activation` | Qué hace |
|---|---|
| `AUTO` (por defecto) | Se activa al entrar en el árbol si no hay ninguna interfaz XR inicializada. Si una arranca después (por ejemplo, `GXDKStartXR` con OpenXR apagado en el proyecto y el visor conectado), se desactiva solo. |
| `ALWAYS` | Siempre. Con una interfaz XR en marcha, sustituye sus trackers (los devuelve al desactivarse) y pone `use_xr = false` en la ventana. Úsalo solo para depurar: con el visor puesto, el visor y el simulador se pisan. |
| `NEVER` | Nunca. |

En la línea de órdenes, `--gxdk-desktop` lo fuerza (`ALWAYS`) y `--gxdk-no-desktop` lo apaga;
mandan sobre `activation`. Como autoload de script no se puede cambiar `activation` en el
inspector: usa los argumentos o un `.tscn` con el nodo configurado.

Para que el runtime de OpenXR no saque su aviso de «casco no conectado» en cada arranque, lanza
Godot con `--xr-mode off` o apaga `xr/openxr/enabled`: son ajustes distintos del simulador (el
juego lo explica en `Doc/godot/depuracion-sin-casco.md`).

## Controles

### Vista del jugador

| Entrada | Qué hace |
|---|---|
| Mover el ratón | La **mano activa** sigue al cursor, a 0,5 m de los ojos (`hand_distance_default`), y apunta hacia él (el láser de `GXDKPointer` va donde el cursor). |
| Rueda | Acerca o aleja la mano activa (entre 0,15 y 1,2 m, `hand_distance_range`). |
| Botón derecho mantenido + ratón | Mirar (gira la cabeza). El cursor se captura mientras se mantiene y vuelve a su sitio al soltar. |
| `Ctrl` mantenido + ratón | Girar la mano activa (cabeceo y guiñada). |
| `Ctrl` + rueda | Girar la muñeca (alabeo). |
| Clic izquierdo | Gatillo de la mano activa (`trigger` = 1, `trigger_click`, `trigger_touch`). |
| `G` | Agarre **fijo** de la mano activa (`grip` = 1, `grip_click`); otra vez, suelta. Sigue apretado al cambiar de mano o de vista. |
| `Shift` + rueda · `Alt` + rueda | Gatillo · agarre **fijos** de la mano activa, de 0,1 en 0,1 (`analog_levels`): para ver los dedos a medio cerrar. El clic y `G` los suben a 1 mientras se pulsan. |
| `T` | Dedos de la mano activa sobre el mando (`finger_rest`): lejos → **cerca** (`trigger_proximity`, `thumb_proximity`) → **tocando** (además `trigger_touch` y `thumbrest_touch`) → lejos. |
| `5` | Pulgar sobre el reposapulgar (`thumbrest_touch`) mientras se mantiene. |
| Botón central | Agarre mientras se mantiene. |
| `1` · `2` · `3` · `4` | `ax_button` (A/X) · `by_button` (B/Y) · `primary_click` (clic del stick: teletransporte de GXDK) · `menu_button`, de la mano activa. |
| `Tab` | Cambiar de mano activa (el cursor salta a la mano nueva). |
| `W A S D` | Stick izquierdo (`primary` del mando izquierdo): con `GXDKDirectMovement`, andar y girar. |
| Flechas | Stick derecho (`primary` del mando derecho). |
| `C` | Agacharse o levantarse (`crouch_factor` = 0,6 de la altura). |
| `R` | Manos a su reposo, sin giros. |

### En cualquier vista

| Tecla | Qué hace |
|---|---|
| `F1` | Ayuda en pantalla. |
| `F2` | Cámara libre ↔ vista del jugador. La cámara libre empieza donde está la cabeza. |
| `F12` | Captura en `screenshot_folder` (`user://screenshots/gxdk_<fecha>.png`), sin la línea de estado. |

### Cámara libre (`F2`)

`W A S D` mover, `Q E` bajar y subir, `Shift` ×4, `Alt` ×0,25, botón derecho mantenido para mirar,
rueda para la velocidad (`speed`, 6 m/s). Mientras está activa, los sticks simulados valen cero (el
jugador no anda) y las manos se quedan donde estaban.

Las teclas son **físicas** (posición en el teclado), no dependen de la distribución. El simulador
lee la entrada en `_unhandled_input()`: una UI de escritorio del juego que consuma el evento tiene
prioridad.

## Entradas que publica cada mando

`trigger`, `trigger_click`, `trigger_touch`, `trigger_proximity`, `grip`, `grip_click`,
`primary` (`Vector2`), `primary_click`, `primary_touch` (stick movido o pulsado), `ax_button`,
`ax_touch`, `by_button`, `by_touch`, `menu_button`, `thumbrest_touch`, `thumb_touch` (con
cualquier botón de la cara, el stick o el reposapulgar) y `thumb_proximity`. `trigger` y `grip`
son analógicos con `analog_levels`; la proximidad y el toque sin pulsar salen de `finger_rest`
(lo que hace `T`). Una entrada forzada con `set_hand_input()` que el simulador no publica por su
cuenta (`trigger_curl`, por ejemplo) vuelve a su valor en reposo (0, `false`) al quitarla con
`clear_hand_inputs()`. Son los nombres del
action map de upstream (ver [rig del jugador](../arquitectura/rig-jugador.md#acciones-de-entrada));
si un nodo usa otro nombre, fuérzalo con `set_hand_input()`. Poses: `default`, `aim` y `grip`, las
tres iguales, con velocidad lineal (para lanzar). No publica `palm_pose` (`GXDKCollisionHand` cae
a `grip`), ni seguimiento de manos, ni vibración.

## Propiedades

| Propiedad | Por defecto | Nota |
|---|---|---|
| `activation` | `AUTO` | Ver arriba. |
| `head_height` | 1,7 m | Ojos sobre el `XROrigin3D`. `GXDKPhysicalMovementHandler` la recalibra a su `player_target_eye_height` al recentrar. |
| `crouch_factor` | 0,6 | |
| `mouse_sensitivity` | 0,004 rad/px | Mirar y girar la mano. |
| `hand_distance_default` | 0,5 m | |
| `hand_distance_range` | (0,15; 1,2) m | |
| `screenshot_folder` | `user://screenshots` | |
| `show_hud` | true | |
| `view` | `PLAYER` | `PLAYER` o `FREE`. |
| `active_hand` | `RIGHT` (1) | Constantes `LEFT` (0) y `RIGHT` (1). |
| `crouched` | false | |
| `analog_levels` | `[(0, 0), (0, 0)]` | Gatillo (`x`) y agarre (`y`) fijos de cada mano, 0..1 (`Shift`/`Alt` + rueda). Se publican en el siguiente fotograma o con `set_hand_input()`. |
| `finger_rest` | `[OFF, OFF]` | Dedos de cada mano sobre el mando (`T`), enum `FingerRest`: `OFF`, `NEAR` (proximidad), `TOUCHING` (proximidad y toque del gatillo y del reposapulgar). |

## API para scripts (pruebas, IA)

| Método | Qué hace |
|---|---|
| `is_active()`, `activate()`, `deactivate()` | Estado; `activate()` lo enciende ya, aunque haya XR. |
| `get_origin()`, `get_xr_camera()`, `get_free_camera()` | El `XROrigin3D` que sigue, su cámara y la cámara libre. |
| `get_head_transform()` | Pose de la cabeza en el espacio del origen. |
| `set_head_rotation(yaw_deg, pitch_deg)`, `look_at_point(punto)` | Girar la cabeza. |
| `get_hand_transform(mano)`, `set_hand_transform(mano, pose)` | Mano en el espacio de la cabeza. |
| `get_hand_global_transform(mano)`, `set_hand_global_transform(mano, pose)` | Mano en el mundo. |
| `reset_hands()` | Manos a su reposo. |
| `set_grip_locked(mano, bool)`, `is_grip_locked(mano)` | Lo que hace `G`. |
| `set_hand_input(mano, nombre, valor)`, `clear_hand_inputs(mano)` | Forzar una entrada (gana al teclado) y dejar de forzarla. |
| `capture_screenshot(ruta = "")` | Corrutina: guarda la captura y devuelve la ruta, o `""` sin ventana. |
| `capture_viewport(viewport, ruta)` | Estática, corrutina: captura de cualquier `Viewport` (la usa el banco de pruebas). |

Señales: `activated`, `deactivated`, `screenshot_saved(path)`.

`GXDKFreeCamera` (`Camera3D`): `speed`, `mouse_sensitivity`, `input_enabled`; `place(pos, giro)`,
`look_from(desde, hacia)` (también en vertical), `where()` → `"x,y,z | pitch,yaw,roll"`; señal
`moved`. Solo lee el teclado si es la cámara actual y `input_enabled`.

Ejemplo, con el simulador como autoload:

```gdscript
var sim := get_node("/root/GXDKDesktopSimulator") as GXDKDesktopSimulator
sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT, Transform3D(Basis(), taza.global_position + Vector3(0, 0.08, 0)))
sim.set_grip_locked(GXDKDesktopSimulator.RIGHT, true)   # coge
await get_tree().create_timer(0.5).timeout
print(await sim.capture_screenshot())
```

## Diferencias con `ModoSinCasco` del juego

| En el juego | En el kit |
|---|---|
| Solo una `CamaraLibre`; el jugador y sus manos no se mueven. | Trackers de cabeza y mandos: se juega con el rig de GXDK. La cámara libre es la vista secundaria (`F2`). |
| Ajustes de proyecto `the_game/depuracion/modo_sin_casco` (`auto`/`si`/`no`) y `--sin-casco`. | `activation` (`AUTO`/`ALWAYS`/`NEVER`) y `--gxdk-desktop`/`--gxdk-no-desktop`. Sin ajustes de proyecto. |
| Decide dos fotogramas después de arrancar. | Decide al entrar en el árbol y se apaga si XR arranca después. |
| Posición inicial con `camara_inicial` (`"x,y,z\|pitch,yaw,roll"`). | Sin posición inicial: la cabeza es la del jugador. `GXDKFreeCamera.where()` da el mismo formato. |
| El cursor nunca se captura. | Se captura solo mientras se mantiene el botón derecho o `Ctrl`. |
| Grupo `PausaCombate.GRUPO_ACTIVO` para seguir con el menú en pausa. | Nada del juego. Si el juego pausa el árbol, pon `process_mode = PROCESS_MODE_ALWAYS` al nodo. |

**Para que el juego pase al del kit:** quitar el autoload `ModoSinCasco` y poner
`GXDKDesktopSimulator`; cambiar `--sin-casco` por `--gxdk-desktop`; las llamadas de `game_eval` a
`/root/ModoSinCasco.mirar_a()` pasan a `get_free_camera().look_from()` tras `view = FREE`, y
`donde()` a `get_free_camera().where()`.

## Comprobado

`tests/test_desktop_simulator.tscn` (2026-11-28, Godot 4.7.2, sin casco): se activa solo sin XR,
la `XRCamera3D` es la actual a 1,70 m, el cursor en el centro lleva la mano a (0, 0, −0,5), el clic
da el gatillo, la mano derecha coge una caja de una mesa con `G` y la sube 0,247 m de 0,25, `G`
la suelta, `S` hace retroceder 2,45 m en un segundo y `F2` va y vuelve de la cámara libre. Con la
staging de GXDK (`prompt_for_continue`), el gatillo simulado pasa la pantalla de carga y el
simulador cambia al origen de la stage cargada (prueba a mano en el anfitrión, no está en el banco).

`tests/test_controller_fingers.tscn` (2026-11-28) usa `analog_levels`, `finger_rest` y
`set_hand_input()` para mover los dedos con gatillo y agarre a cuartos, proximidad y cada toque
([dedos y agarre](../extension-cuerpo/dedos-y-agarre.md)). `Shift`/`Alt` + rueda y `T` no se han
probado a mano; en algunos sistemas `Shift` + rueda llega como rueda horizontal.

No se ha probado a mano con un jugador real delante del teclado: la comodidad de los controles y la
sensibilidad están por ajustar con el uso.
