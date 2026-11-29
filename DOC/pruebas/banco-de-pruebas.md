# Banco de pruebas sin casco

> **Cuándo leer:** vas a comprobar sin casco un cambio en `body/`, en las manos de GXDK, en la
> pantalla de carga de `GXDKStaging` o en la locomoción, o a añadir una prueba nueva.
> **Fuentes:** `tests/` (KIT-05), `.claude/skills/gxdk-comprobar/comprobar.py`, y en el juego
> `poc/cuerpo_xr/` y `poc/colision_manos/` (a 2026-11-28).

## Dónde está y cómo se ejecuta

- **`tests/`** en la raíz del repo, con `.gdignore`: dentro de
  `addons/godot-xr-development-kit/` Godot no lo importa, así que un juego que use el kit no carga
  ni las pruebas ni sus modelos.
- Se ejecutan en el **proyecto anfitrión** que monta `comprobar.py`: el kit en
  `res://addons/godot-xr-development-kit/` y `tests/` copiado a `res://tests/` (sin `.gdignore`).
  Por eso las pruebas usan rutas `res://tests/...` y no versionan `.uid` (el anfitrión es
  desechable y las escenas apuntan a los scripts por ruta).
- Cada `tests/test_*.tscn` es un nodo con su script: monta lo que necesita, imprime medidas,
  termina con `OK <nombre>` o `FALLO <nombre>: <motivos>` y sale con código 0 o 1.

```powershell
python .claude/skills/gxdk-comprobar/comprobar.py --salida "<scratchpad>/comprobar" --pruebas
python .claude/skills/gxdk-comprobar/comprobar.py --salida "<scratchpad>/comprobar" --pruebas finger
```

El primero pasa todas (unos 10 min en total con la importación); el segundo, solo las que
contienen `finger`. El log de cada prueba queda en `<salida>/<escena>.tscn.log`. Para lanzar una a
mano, con argumentos o con capturas (sin `--headless`), sobre el anfitrión que deja `comprobar.py`:

```powershell
& "C:/GODOT/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe" --xr-mode off --resolution 960x720 --path "<salida>/anfitrion" res://tests/test_avatar_modes.tscn -- -1 "<carpeta de capturas>"
```

Sin casco salen dos `ERROR: GXDK: Couldn't locate head tracker!` por jugador, de
`GXDKPhysicalMovementHandler`, y un `ERROR: OpenXR: Failed to initialize` por cada
`GXDKStartXR` (la staging): son del núcleo y no cuentan como fallo. Cuenta un `SCRIPT ERROR`.

## Ficheros

| Fichero | Qué es |
|---|---|
| `gxdk_test_bench.gd` | Utilidades (`preload`, sin `class_name`): jugador con el maniquí (`make_player(mode)`), trackers falsos de mando, cajas, luz, cámara de escritorio (`GXDKFreeCamera` sin teclado), capturas (`GXDKDesktopSimulator.capture_viewport()`), lectura de huesos tras los modificadores (`read_bones`) y `finish()`. |
| `test_avatar_modes` | Los tres modos de `GXDKPlayerAvatar` en cuatro poses de cabeza. |
| `test_full_body` | Cuerpo completo de `GXDKPlayerAvatar`: cabeza oculta separando su malla y su sombra (KIT-13), y sentado (KIT-14). |
| `test_arm_shoulder` | Brazo de `IK_ARMS` junto al hombro con el maniquí en T: sección del brazo en la pose frente al reposo, muñón cerrado y `twist_share`. |
| `test_hand_wall` | Mano física contra un muro, en los tres modos. |
| `test_forearm_wall` | `GXDKForearmCollision`: el antebrazo frena la mano sobre un murete. |
| `test_finger_wall` | Dedos del avatar contra un muro, con y sin `avatar_shapes`. |
| `test_controller_fingers` | `GXDKControllerFingersModifier3D` con el simulador: curva de cada dedo con gatillo, agarre, proximidad y toques, sin saltos, con las manos de GXDK y con el avatar, con y sin modelo del mando. |
| `test_finger_grab` | `GXDKShapeGrabPoint` y contacto de dedos al coger cajas, cilindros y una esfera. |
| `test_pickup_bodies` | `GXDKPickup` con la mano de GXDK: liberar un objeto que aún es excepción de colisión (parche P6) y girar lo cogido, una caja rígida y un `PhysicalBone3D` (parche P7), y las poses de dedos de los overrides de destino (parche P8). |
| `test_staging_loading_screen` | Opciones de pantalla de carga de `GXDKStaging` (parches P4 y P5), con la staging de GXDK. |
| `test_collision_exception_timer` | El temporizador de excepciones de colisión de `GXDK` quita todos los pares soltados en un tic (P12). |
| `test_ui_custom_material` | `GXDKUI2Din3D` con material propio: sin errores (P2) y sin trabajo en cada frame (P11). |
| `test_physics_sleep` | Los agarrables se duermen (soltados, tras un `GXDKSnapZone`, con la mano al lado), el aviso de `can_sleep` (P14) y `GXDKPhysicsMonitor`. |
| `test_comfort_vignette` | `GXDKComfortVignette`: andar, parar, andar de verdad, giro a pasos, giro suave y teletransporte. |
| `test_desktop_simulator` | `GXDKDesktopSimulator` con el jugador de GXDK: ratón, gatillo, coger con `G`, andar con `S` y cámara libre. |
| `test_walk_movement` | `GXDKWalkMovement` con el jugador de GXDK, movido con las teclas del simulador: velocidades, parada, agache, giros, salto y pared. |
| `test_handles` | `GXDKHandle` y `GXDKHandleJoint` con el simulador: puerta, cajón, palanca y pomo hechos con primitivas, con el jugador de GXDK y con el avatar. |
| `test_finger_pose_solver` | `GXDKFingerPoseSolver` y `GXDKGrabSurface` (herramienta de agarre): palma y dedos sobre caja, esfera, cilindro, cápsula y convexa, con las dos manos; frente al modificador real, el espejo y guardar y cargar el `GXDKGrabPoint`. |
| `test_grab_pose_simulator` | Coger con el simulador una caja con un `GXDKGrabPoint` hecho con el calculador: la mano llega al punto y los dedos reproducen la pose. |
| `editor/gxdk_test_grab_pose/` | Plugin de prueba del panel «GXDK Grab Pose» dentro del editor sin ventana: clic en el visor, deshacer, ajuste de un dedo, cambio de mano, espejo, lista de puntos y guardar y volver a cargar ([pruebas de editor](#pruebas-en-el-editor)). |
| `test_body_calibration` | `GXDKBodyCalibration` con el simulador y el avatar: medidas con cabeza y mandos en posiciones conocidas, señales, aplicar al avatar y a GXDK, guardar el recurso y fallos. |
| `gxdk_test_stage.tscn` / `.gd` | Stage mínima (`GXDKStageBase` con `XROrigin3D` y `XRCamera3D`) que guarda cuándo se instanció. No empieza por `test_`, así que no se ejecuta sola. |
| `measure_hand.gd` | Herramienta (`--script`): largo de brazo y mano de un modelo, por huesos y malla; con un `GXDKBodyMeasurements` guardado (`.tres`), también la escala de brazos que daría. |
| `bench/` | Medidas de rendimiento, no pruebas (no empiezan por `test_` y `--pruebas` no las lanza): activar las físicas por zonas, con su lanzador `medir_fisica_zonas.py` ([medidas](medidas-fisica-por-zonas.md), KIT-09). |
| `models/` | El maniquí de ejemplo y los scripts que lo generan ([modelos y licencias](modelos-y-licencias.md)). |

### Qué comprueba cada prueba

| Prueba | Argumentos (tras `--`) | Falla si… |
|---|---|---|
| `test_avatar_modes` | `[modo 0\|1\|2\|-1] [carpeta]` | Hay modelo en `GXDK_HANDS` o falta en los otros; la palma del avatar (`get_hand_frame`) queda a más de 5 cm de la de la mano física; en `FULL_BODY`, la cabeza del modelo queda a más de 25 cm de la cámara. |
| `test_full_body` | `[carpeta]` | Con `hide_head`: no hay mallas de cabeza, alguna se ve, tienen menos de 500 triángulos o queda en el cuerpo algún triángulo de cabeza y cuello; el hueso de la cabeza está escalado (< 0,5) o a más de 25 cm de la cámara. Con `cast_shadows` la cabeza no está en `SHADOWS_ONLY` y visible, o el cuerpo no proyecta sombra; sin ellas, la cabeza no está apagada o el cuerpo proyecta sombra. Sentado (`AUTO`, 1,6 m de pie, ojos a 1,18 m): se sienta antes de `seated_detect_time` o no se sienta a los 2 s; caderas fuera de 0,35–0,70 m, algún muslo a más de 35° de la horizontal, rodilla a menos de 25 cm delante de la cadera o tobillo a más de 20 cm del suelo; inclinarse 25 cm mueve el asiento más de 1 cm; al volver a 1,6 m no se levanta (caderas < 0,8 m). Con carpeta (y ventana), capturas desde fuera, desde los ojos y mirando abajo, agachado, sentado e inclinado. |
| `test_arm_shoulder` | `[carpeta]` | El modelo de brazos tiene bordes abiertos (muñón sin tapar); con los mandos delante del pecho, la anchura o el grosor del brazo entre el 10 % y el 40 % de su largo (piel calculada sobre la pose) cambian más de un 15 % respecto al reposo; cambiar `twist_share` mueve esa sección más de 2 mm. Con carpeta (y ventana), capturas de cada hombro desde fuera y desde detrás. |
| `test_hand_wall` | `[modo 0\|1\|2\|-1] [capa_muro]` | El origen de una mano física pasa más de 2 cm de la cara del muro. |
| `test_forearm_wall` | `[modo 1\|2\|-1]` | Con antebrazos, la mano derecha no queda al menos 10 cm más arriba que sin ellos. |
| `test_finger_wall` | `[modo 1\|2] [caja\|malla\|malla2]` | Con `avatar_shapes`, algún dedo (punta incluida) entra más de 2 cm en el muro. |
| `test_controller_fingers` | `[modo 0\|1\|2\|-1 = 0 y 1] [carpeta]`; `DOS_MANOS=1`, `MANO_DEL_MANDO=1` | En alguno de 22 estados (gatillo 0–1 a cuartos, agarre a cuartos, `trigger_curl`, proximidad y cada toque del pulgar, solos y juntos) el cierre del pulgar, el índice o el corazón se aparta más de 0,02 de la curva esperada, o anular y meñique no van con el corazón; la punta del índice no se acerca a la muñeca en cada paso del gatillo o la del corazón en cada paso del agarre; el pulgar no se mueve 5 mm al tocar, cerca no queda entre suelto y tocando, o el agarre lo mueve más; al cambiar de golpe la entrada, índice, pulgar o corazón saltan (menos de dos valores intermedios o bajan); con el modelo del mando visible, cierres o puntas cambian más de 2 mm; con avatar, su índice o su corazón no se acercan 1 cm a la palma, o el pulgar 3 mm. |
| `test_finger_grab` | `[modo 1\|2] [con\|sin_contacto\|sin_gxdk] [carpeta]`; `MANO_DEL_MANDO=1` | No se coge el objeto, la palma entra más de 5 mm en él, o el objeto no sube al menos 15 cm cuando la mano sube 20. |
| `test_pickup_bodies` | ninguno | Tras coger una caja, soltarla junto a la mano y liberarla (con `queue_free()` y con `free()`), el jugador o la mano se quedan con una excepción de colisión nula, o con `queue_free()` el motor avisa de un cuerpo nulo (cuenta los errores con un `Logger`); la caja rígida o el `PhysicalBone3D` (un hueso con su `PhysicalBoneSimulator3D`) no se cogen o, levantados y con el mando girado 60° sobre la vertical, giran menos de 45° o más de 75°; con poses propias en la mano, al coger una caja con un `GXDKGrabPoint` con poses, al volver a añadir su override sin poses, con otro override de más prioridad con otras poses, al quitarlo o al soltar, `get_current_finger_poses()` o el `GXDKFingerPosesModifier3D` no dan las poses esperadas, o cambian las propias de la mano. |
| `test_staging_loading_screen` | ninguno | Por defecto el logo no es `icon.png` o el texto no es «Hold trigger to continue», o la recarga de una stage en caché enseña la pantalla; el logo y el texto puestos (en juego o antes de entrar en el árbol) no llegan a la pantalla ni a su `Label3D`; con `always_show_loading_screen` y 1,5 s de mínimo la recarga no la enseña, dura menos de 1,5 s más el fundido (1 s), o la stage no se instancia con ella a la vista. Pulsa «continuar» por su cuenta cuando la staging lo pide. |
| `test_collision_exception_timer` | ninguno | Tras soltar las excepciones de tres pares de cuerpos separados, sin retraso, un tic de `GXDK._on_collision_check_timer()` deja algún par o alguna excepción. |
| `test_ui_custom_material` | ninguno | Con `custom_material`, 30 frames después de cambiar `display_subrect` y el tamaño del viewport (de fondo transparente), `_set_shader_parameters()` o `_update_material()` se llaman alguna vez, o la pantalla no usa ese material; sin él, el tamaño nuevo no se aplica exactamente una vez. |
| `test_physics_sleep` | ninguno | La caja con `GXDKGrabPoint` no se duerme en 360 frames tras soltarla, tras salir de un `GXDKSnapZone` o con la mano quieta a 2 cm; `GXDKGrabPoint` o `GXDKRigidBodyBehaviour` avisan con `can_sleep` encendido o no avisan apagado; `GXDKPhysicsMonitor` no cuenta 3 cuerpos (1 despierto que no se puede dormir, 1 dormido, 1 congelado) o su monitor de rendimiento no da 1 despierto. |
| `test_comfort_vignette` | `[carpeta]` | Quieta no está en 0 u oculta; con el `XROrigin3D` a 2,5 m/s no llega a `max_intensity` o no se ve; al parar no vuelve a 0; con la cabeza a 2,5 m/s dentro del origen se enciende; un giro de 30° en un frame no da `snap_flash` (±0,05) o no se apaga; a 120°/s no llega al máximo; un salto de 5 m la enciende. Con carpeta (y ventana), captura al máximo. |
| `test_desktop_simulator` | `[carpeta]` | No se activa solo sin XR; la `XRCamera3D` no es la actual o no está a `head_height`; el cursor en el centro no lleva la mano derecha a (0, 0, −0,5); el clic izquierdo no da el gatillo o no lo suelta; la caja no se coge con `G`, no sube 15 cm cuando la mano sube 25 o no se suelta con `G`; `S` no hace retroceder 30 cm en un segundo; `F2` no va a la cámara libre o no vuelve. Teclas y ratón con `Input.parse_input_event()`. |
| `test_walk_movement` | `[carpeta]` | Con `W`, `S`, `D` (y `W` agachado) en medio segundo la distancia se aparta más de un 15 % de la velocidad configurada, se desvía más de 5 cm o sigue más de 10 cm tras soltar; la flecha abajo no agacha o no levanta; la flecha derecha mantenida no da un solo paso de −30° o la izquierda no lo deshace; la flecha arriba mantenida salta más de una vez, sube fuera de 0,6–1,0 m o no vuelve al suelo; en tres segundos hacia la pared no llega a 0,6 m de ella, o el cuerpo o la cámara la pasan; el giro suave se aparta más de 10° de 90° en un segundo. |
| `test_finger_pose_solver` | `[carpeta]` | El rayo no toca el objeto; en caja, esfera, cilindro o cápsula algún vértice de la piel de la mano entra más de 0,5 mm o tocan menos de 4 dedos; en la convexa (consultas de física) algún dedo atraviesa ya abierto; la mano de GXDK con `GXDKFingerPosesModifier3D` pone una punta a más de 1 mm del calculador; la derecha en el punto reflejado se aparta más de 0,5 mm del espejo de la izquierda; el `GXDKGrabPoint` guardado en una escena no se carga con el mismo transform y poses. Con carpeta (y ventana), capturas. |
| `test_grab_pose_simulator` | ninguno | No se coge con `G`; la mano no aplica las poses del punto; las puntas, en el marco del metacarpiano de la mano, quedan a más de 2 mm de las del calculador; el metacarpiano queda a más de 1 cm del punto; al soltar sigue con esas poses. |
| `test_body_calibration` | ninguno | Con la cabeza a 1,62 m y las manos donde dan brazos de 0,58 y 0,60 m y envergadura de 1,55 m, alguna medida se aparta más de 5 mm; las señales salen en otro orden; el avatar no recibe el brazo (su escala no cambia) o la altura; `GXDKPhysicalMovementHandler` no recibe la altura; el `.tres` guardado no se lee igual; con los brazos caídos, agachado, moviéndose o con `cancel()` no da `BAD_POSE`, `NOT_STANDING`, `MOVED` o `CANCELLED`, o un fallo cambia las medidas. |
| `test_handles` | `[modo -1\|0\|1] [carpeta]` | Con el jugador de GXDK (0) y con el avatar en `IK_ARMS` (1): no se coge un asa; la palma queda a más de 2 cm de su sitio al cogerla o mientras la puerta y el cajón se mueven; tirando 20 cm de un cajón bloqueado, el cajón se mueve o el jugador se mueve más de 1 cm, o el cajón salta al desbloquearlo con la mano en el asa; la puerta, empujada hasta 105°, no se para en 90°, no avisa del límite o no se queda abierta al soltarla; el cajón no se para en 0,35 m, no avisa o se suelta antes de tiempo, o no se suelta solo (ni avisa) al alejar la mano 40 cm más; la palanca no llega a 45° o no vuelve a 0° en un segundo; el pomo se aparta más de 10° de los 150° de la muñeca; el jugador se mueve más de 3 cm en toda la prueba. Al final, como control, informa de cuánto mueve GXDK al jugador al tirar de un `StaticBody3D` normal. Con carpeta (y ventana), capturas de la puerta y el cajón con la mano en el asa. |

Por defecto (`comprobar.py --pruebas`) cada una corre sin argumentos: modos `-1` donde se admite,
`IK_ARMS` en las de dedos.

## Pruebas en el editor

Cada carpeta `tests/editor/<nombre>/` es un **plugin de prueba** (`plugin.cfg` + `plugin.gd`).
`comprobar.py --pruebas` lo copia a `res://addons/<nombre>/` del anfitrión, lo activa y abre el
editor sin ventana (`--headless --editor`). El plugin monta su escena, usa las herramientas del
editor, imprime `OK <nombre>` o `FALLO <nombre>: …` y cierra el editor. Después, `comprobar.py`
deja el anfitrión como estaba. El log queda en `<salida>/editor_<nombre>.log`. El
`ERROR: Parameter "t" is null` de `texture_2d_get` al guardar viene de la miniatura de la escena
sin ventana y no cuenta.

Para verlo con ventana (por ejemplo, para una captura), copia la carpeta a mano a
`<salida>/anfitrion/addons/`, añádela a `editor_plugins/enabled` de su `project.godot` y abre
`--editor` sin `--headless`.

## Diferencias con las pruebas del juego

- **Modelos:** el maniquí de Meshy en lugar de los modelos de los personajes del juego.
- **`test_finger_grab`:** seis objetos genéricos con las medidas y formas de agarre de los del juego
  (bote, limón, botella, taza, cuaderno, peluche), sin sus modelos. No trae la cápsula de muestras
  (`CapsulaMuestras` es del juego; las asas genéricas se prueban en `test_handles`).
- **Criterios de `OK`/`FALLO`:** las del juego solo imprimían medidas. Los umbrales salen de las
  medidas con el maniquí del 2026-11-28.
- **Cámara:** las del juego usaban el autoload `ModoSinCasco` si estaba. Aquí `desktop_camera()` es
  una `GXDKFreeCamera` del [simulador de escritorio](../caracteristicas/simulador-de-escritorio.md)
  sin teclado, actual y colocada con `look_from()`, porque sin sesión XR nadie hace actual la
  `XRCamera3D`. Las pruebas que mueven mandos siguen con sus trackers falsos
  (`add_controller_tracker`) para fijar cada pose a mano; el simulador entero se prueba en
  `test_desktop_simulator`.
- **Lectura de huesos:** fuera del paso de los modificadores el esqueleto da la pose sin IK; las
  pruebas leen los huesos en `skeleton_updated` (`read_bones()`).
- **No se traen:** `prueba_agarre_hub` (usa el hub y sus objetos), `prueba_manos_stage` (una stage
  del juego), `auditar_agarres`, `inventario_capas` y `comprobar_exportado` (recorren escenas y
  stages del juego). Se pueden rehacer cuando el kit tenga una stage de demo.

## Resultados (2026-11-28, Godot 4.7.2, sin casco)

Todas en `OK` (las 7 de nuevo tras P4 y P5, el mismo día). Medidas con el maniquí:

- **Modos:** palma del avatar a 1–1,3 cm de la física en `IK_ARMS` y a 1–2 mm en `FULL_BODY`;
  cabeza a 12,5 cm de la cámara en las cuatro poses (agachado incluido).
- **Muro:** la mano física se queda a 5–12 cm de la cara en los tres modos.
- **Antebrazo:** con antebrazos la mano derecha se queda en y = 1,03 (`IK_ARMS`) y 0,99
  (`FULL_BODY`), sobre el murete; sin ellos baja a 0,75.
- **Dedos contra el muro:** sin `avatar_shapes` los dedos se quedan 1–7 cm delante del muro (la mano
  física ya los frena); con ellas, entre 6 mm delante y 1 mm dentro.
- **Dedos con mandos:** índice de 7,3 a 4,5 cm de la palma con el gatillo; corazón de 6,9 a 2,9 cm
  con el agarre (`IK_ARMS`). Igual con `MANO_DEL_MANDO=1` en `FULL_BODY`.
- **Agarre:** los 12 agarres (6 objetos, por delante y por arriba) se cogen y siguen a la mano en
  los dos modos. La palma queda a 1–1,5 cm de la cara, salvo el libro por arriba (4 mm dentro,
  dentro del umbral) y por delante (en la cara). Tocan 15 de 15 falanges, salvo con el libro.

- **Pantalla de carga** (`test_staging_loading_screen`, 2026-11-28): por defecto la recarga en caché
  no enseña la pantalla; con `always_show_loading_screen` y 1,5 s sale una vez, está 2,49 s a la
  vista (1,5 + 1 s de fundido de salida) y la stage se instancia a 1,01 s, al acabar el fundido de
  entrada. Logo y texto llegan a la pantalla en los dos casos. Unos 12 s.
- **Simulador de escritorio** (`test_desktop_simulator`, 2026-11-28): activo al entrar en el árbol,
  cámara a 1,70 m, mano a (0, 0, −0,5) con el cursor en el centro, caja cogida con `G` que sube
  0,247 m de 0,25, 2,45 m hacia atrás con `S` en un segundo. Sin el error del tracker de cabeza.
- **Locomoción a pie** (`test_walk_movement`, 2026-11-28): 1,21 m adelante en medio segundo (de
  1,25), 0,97 atrás y de lado (de 1,0), 0,60 agachado (de 0,625), deriva de 2 mm; un paso de −30°
  con la flecha mantenida, 90,0° de giro suave en un segundo, salto de 0,78 m y, contra la pared,
  el cuerpo a 0,30 m de la cara y la cámara a 0,20 m.
- **Asas** (`test_handles`, 2026-11-28): con las dos manos, puerta en 90,0° (la mano a 105°), cajón
  en 0,350 m y suelto solo al alejar la mano, palanca en 45,0° y de vuelta a 0,0° en un segundo,
  pomo en 150,0°; palma a menos de 1 mm de su sitio; el cajón bloqueado no se mueve ni mueve al
  jugador (0,000 m) y el jugador se mueve 1-1,3 cm en toda la prueba. El control con un
  `StaticBody3D` normal mueve al jugador 0,2-0,4 m. Unos 20 s.
- **Agarre de cuerpos** (`test_pickup_bodies`, 2026-11-29): con `queue_free()`, ninguna excepción
  nula ni aviso del motor; con `free()`, ninguna excepción nula y dos avisos del motor durante un
  frame. Sin P6, `SCRIPT ERROR` de `get_rid` en cada frame. Con el mando girado 60°, la caja y el
  `PhysicalBone3D` giran 60,0° y suben los 15 cm de la mano; sin P7, el hueso gira 0,1°. Poses de
  dedos: las del punto mientras se sujeta (también tras volver a añadir su override sin poses), las
  del override de más prioridad mientras está y las propias de la mano al soltar. Unos 20 s.

## Hallazgos

- **Simulador al liberar un jugador** (arreglado el 2026-11-28, visto con `test_handles`):
  `GXDKDesktopSimulator._refresh_origin()` filtraba sus orígenes con una lambda de parámetro
  tipado y asignaba el resultado sin tipo a un `Array[XROrigin3D]`. Al liberar el `XROrigin3D`
  actual daba un `SCRIPT ERROR` en cada frame y las manos simuladas quedaban referidas al origen
  liberado.
- **Fallo del núcleo** (arreglado el 2026-11-29 con el parche
  [P6](../modificaciones/parches-al-nucleo.md#p6--gxdk-excepción-de-un-cuerpo-liberado)): si se
  liberaba un objeto que aún era excepción de colisión del jugador (GXDK la quita del objeto soltado
  cuando deja de tocar la mano, tras un retardo), `get_collision_exceptions()` devolvía un nulo y
  `GXDKPhysicalMovementHandler` y `GXDKRaycastBody` fallaban con `get_rid` en cada frame. Lo
  reproduce `test_pickup_bodies`. La prueba de agarre sigue esperando a que GXDK quite la excepción
  antes de liberar cada objeto (`_free_object()`), aunque ya no hace falta.
- **Brazo aplastado junto al hombro** en `IK_ARMS` con el maniquí, visto desde fuera (resuelto el
  2026-11-28): no era el giro. Con la piel calculada sobre la pose, la sección del brazo entre el
  10 % y el 40 % de su largo mide 6,0 × 4,5 cm frente a 6,2 × 4,8 cm en reposo (menos de un 8 %), y
  `twist_share` solo gira el antebrazo. Era el corte abierto e irregular del modelo de brazos,
  entre 4 y 11 cm del hombro, que de canto parecía una placa. `tests/models/tapar_brazos.py` lo
  tapa y `test_arm_shoulder` lo comprueba.
- **Manos grandes:** el maniquí tiene una mano de 0,416 veces el brazo (`measure_hand.gd`), frente a
  `hand_ratio = 0.30`; en `IK_ARMS` las manos salen a escala 0,79.

## Pendiente de validar en el casco

De la pantalla de carga: el tirón al instanciar una stage grande con la pantalla a la vista (en el
juego, DEC-193, se veía mejor que en negro) y que el logo y el texto propios se lean bien.

Del resto, lo mismo que en el juego: alineación de la palma con el mando, sensación del hombro y del codo,
pasos del cuerpo completo, cómo se ven los agarres y los dedos con mandos reales, y el muñón tapado
del hombro de arriba. Ver [decisiones](../modificaciones/decisiones.md#pendiente-de-validar-en-el-casco).

## Añadir una prueba

1. `tests/test_<cosa>.gd` con `extends Node3D` y `const Bench := preload("res://tests/gxdk_test_bench.gd")`,
   y `tests/test_<cosa>.tscn` con un solo nodo y el script (por ruta, sin `uid`).
2. Termina siempre con `Bench.finish(get_tree(), "<cosa>", _failures)`.
3. Cabecera MIT (`python misc/workflow_scripts/copyright_headers.py tests/test_<cosa>.gd`),
   gdlint limpio y una fila en las tablas de arriba.
