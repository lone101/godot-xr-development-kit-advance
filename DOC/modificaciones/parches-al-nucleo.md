# Parches al núcleo

> **Cuándo leer:** antes de tocar cualquier fichero de GXDK o de fusionar upstream.
> **Regla:** todo cambio dentro del núcleo se apunta aquí, con su motivo, su estado y si se puede
> enviar upstream.

Comparación hecha el 2026-11-28 entre la copia del juego y `git archive 605459a` de GodotVR,
sin tener en cuenta los finales de línea. La fusión de `godotvr/main` (2026-11-28, hasta
`605459a`) no toca ninguno de estos ficheros. P1 y P2 están aplicados en este repo desde el
2026-11-28; P3 no se trae (lo sustituye P4). P4 y P5 son propios de este repo (2026-11-28) y abren
opciones en `GXDKStaging`. P6 (2026-11-29) arregla las excepciones de colisión de un cuerpo
liberado, P7 (2026-11-29) hace que un `PhysicalBone3D` cogido gire con la mano y P8
(2026-11-29) lleva las poses de dedos al sistema de overrides de la mano. P9 registra el panel de
agarre en el editor y P10 hace que el CI pase gdlint de verdad. P11 y P12 (2026-11-29) quitan trabajo
repetido en `GXDKUI2Din3D` y en el temporizador de excepciones de `GXDK`. P13 y P14 avisan en el
editor si el proyecto no usa Jolt o si un agarrable no se puede dormir.

## P1 · `GXDKRaycastBody`: suelo CSG

- **Fichero:** `player/movement_providers/gxdk_raycast_body.gd`, en `_process_locomotion`.
- **Cambio:** `var collision_object : CollisionObject3D = collision.collider` pasa a
  `var collision_object = collision.collider` (sin tipo), con un comentario en inglés de dos líneas
  que explica por qué.
- **Motivo:** un `CSGShape3D` con `use_collision` no hereda de `CollisionObject3D`. La asignación
  daba `SCRIPT ERROR` en el hilo de física y rompía el frame de OpenXR
  (`XR_ERROR_CALL_ORDER_INVALID`). Las comprobaciones `is StaticBody3D` / `is RigidBody3D` que vienen
  después siguen siendo seguras; un CSG se trata con fricción por defecto (1,0).
- **Origen:** commit `cd5e0b47` del juego (2026-08-21).
- **Comprobado (sin casco):** en Godot 4.7.2 `--headless`, un rayo contra un `CSGBox3D` con
  `use_collision` devuelve el CSG como `collider`; asignarlo a una variable `CollisionObject3D` da
  `SCRIPT ERROR: Trying to assign value of type 'CSGBox3D'…` y sin tipo funciona. No se ha probado
  el `GXDKRaycastBody` completo andando sobre CSG ni en el casco.
  gdlint no añade problemas a los que el fichero ya trae de upstream
  ([detalle](borradores-pr-upstream.md#cómo-enviarlo)).
- **Estado en este repo:** aplicado (2026-11-28).
- **Upstream:** PR abierto, [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136) (2026-11-29), junto con P2 y P6:
  [borrador](borradores-pr-upstream.md#p1--suelo-csg).

## P2 · `GXDKUI2Din3D`: material nulo

- **Fichero:** `components/ui/gxdk_ui_2d_in_3d.gd`, en `_set_shader_parameters()`.
- **Cambio:** `if display_viewport:` pasa a `if display_viewport and _material != null:`, y el
  `else` a `elif _material != null:`.
- **Motivo:** con `custom_material` el nodo nunca crea su `ShaderMaterial` interno (`_material`
  sigue `null`), pero `_set_shader_parameters()` se sigue llamando desde los setters de
  `display_subrect` y `display_viewport` y desde `_process()`. Como `_viewport_size` no se actualiza,
  `_process()` lo repite en cada frame: `SCRIPT ERROR: Cannot call method 'set_shader_parameter' on
  a null value` en bucle, que en el juego congelaba el arranque.
- **Origen:** commit `45654838` del juego (2026-08-30), con un `GXDKUI2Din3D` con `custom_material`
  en `scenes/hub/entorno_casa.tscn`.
- **Comprobado (sin casco):** en Godot 4.7.2 `--headless`, un `GXDKUI2Din3D` con `SubViewport` y
  `custom_material`: antes, el error al cambiar `display_subrect` y en cada `_process()`; después,
  ninguno. Sin `custom_material`, los parámetros (`albedo_texture`, `uv_scale`) se siguen poniendo y
  la textura pasa a `null` al quitar el viewport. No se ha probado en el casco.
  gdlint no añade problemas a los que el fichero ya trae de upstream
  ([detalle](borradores-pr-upstream.md#cómo-enviarlo)).
- **Estado en este repo:** aplicado (2026-11-28).
- **Upstream:** PR abierto, [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136) (2026-11-29), junto con P1 y P6:
  [borrador](borradores-pr-upstream.md#p2--material-nulo-en-la-ui).

## P3 · Pantalla de carga: logo del juego

- **Fichero:** `staging/loading_screen/gxdk_loading_screen.tscn`.
- **Cambio:** la textura `2_y53v2` pasa de `icon.png` del kit a `res://assets/logo/logoV3_256.png`.
- **Motivo:** marca del juego.
- **Problema:** es un dato del juego dentro del núcleo. **No debe pasar a este repo.**
- **Estado:** sustituido por [P4](#p4--gxdkstaging-logo-y-textos-de-carga): el juego pone
  `loading_screen_logo` en la instancia de `gxdk_staging.tscn` de su `main.tscn` y deja la escena
  del kit sin tocar.

## P4 · `GXDKStaging`: logo y textos de carga

- **Fichero:** `staging/gxdk_staging.gd`: exports nuevos, `_ready()` y `_update_loading_screen()`
  nuevo.
- **Cambio:** grupo de inspector `Loading Screen` con `loading_screen_logo`,
  `loading_screen_splash`, `loading_screen_continue_text` y `loading_screen_button_icon`. Cada uno,
  si tiene valor, se pasa a la propiedad equivalente de `$LoadingScreen` (`spinning_logo`,
  `splash_screen`, `press_to_continue_text`, `button_icon`) en `_ready()` (también en el editor,
  como vista previa) y al cambiarlo. Vacíos (por defecto) no tocan nada.
- **Motivo:** la pantalla de carga es una instancia dentro de `gxdk_staging.tscn`. Para cambiar su
  logo había que editar la escena del kit (P3 del juego) o activar «Editable Children» en la
  instancia, que guarda en la escena del juego cualquier retoque de los nodos internos.
- **Origen:** commit `b4c258d` de este repo (2026-11-28). Backlog P2, sustituye a P3.
- **Comprobado (sin casco):** `tests/test_staging_loading_screen` (opciones puestas antes de entrar
  en el árbol y en juego; por defecto se queda el icono del kit y «Hold trigger to continue»). No se
  ha probado en el casco.
- **Límite:** un valor vacío significa «el de la escena», así que desde aquí no se puede quitar el
  logo. Para eso, «Editable Children» en la instancia o una textura transparente.
- **Estado en este repo:** aplicado (2026-11-28).
- **Upstream:** no se envía (KIT-20). Borrador, como referencia:
  [borradores-pr-upstream.md](borradores-pr-upstream.md#p4--logo-y-textos-de-la-pantalla-de-carga).

## P5 · `GXDKStaging`: carga siempre visible

- **Fichero:** `staging/gxdk_staging.gd`: exports nuevos y `load_scene()`.
- **Cambio:** `always_show_loading_screen` (`false`) añade una condición más al `if` que decide si se
  enseña la pantalla de carga y, con la escena ya cargada, la instancia con la pantalla a la vista
  (antes del fundido a negro) en vez de después. `minimum_loading_screen_time` (`0.0` s) mantiene la
  pantalla, una vez enseñada, al menos ese tiempo contado desde antes de su fundido de entrada. Con
  los valores por defecto `load_scene()` hace lo mismo que antes.
- **Motivo:** GXDK solo enseña la pantalla si la escena aún no ha terminado de cargar al acabar el
  fundido a negro. Con escenas en caché (volver a una stage, reintentar) el `instantiate()`, que
  puede tardar segundos, ocurre con la vista en negro y a tirones. El juego lo resolvió con
  `StagingJuego`, que **copia** `load_scene()` entero (DEC-193) y hay que revisar en cada cambio de
  upstream.
- **Origen:** commit `26acd20` de este repo (2026-11-28), a partir de
  `scripts/ui/staging_juego.gd` del juego.
  Diferencias con él: los temporizadores siguen como los del núcleo (no se paran con
  `get_tree().paused`) y, sin la opción, la instancia sigue haciéndose tras el fundido.
- **Comprobado (sin casco):** `tests/test_staging_loading_screen`: por defecto la recarga de una
  stage en caché no enseña la pantalla; con la opción y 1,5 s de mínimo la enseña, dura el mínimo
  más el fundido y la stage se instancia con ella a la vista. No se ha probado en el casco (tirones
  al instanciar con la pantalla a la vista y sensación del tiempo mínimo).
- **Estado en este repo:** aplicado (2026-11-28).
- **Upstream:** no se envía (KIT-20). Borrador, como referencia (iba después de P4): [borradores-pr-upstream.md](borradores-pr-upstream.md#p5--carga-siempre-visible).

## P6 · `GXDK`: excepción de un cuerpo liberado

- **Ficheros:** `gxdk.gd` (gestor de excepciones de colisión),
  `player/components/gxdk_physical_movement_handler.gd` (`_physics_process()`) y
  `player/movement_providers/gxdk_raycast_body.gd` (`_process_locomotion()`).
- **Cambio:** `CollisionExceptionPair` guarda los RID de sus dos cuerpos (`rid_a`, `rid_b`) y el
  gestor se conecta a `tree_exiting` de cada uno. Si el cuerpo sale del árbol para liberarse
  (`queue_free()`), quita en ese momento sus excepciones con el otro cuerpo; si no (`free()` o solo
  sale del árbol), lo mira con una llamada diferida y, si ya no existe, quita la excepción del
  cuerpo que queda **por RID**. El temporizador hace lo mismo con los pares inválidos, que antes
  solo borraba de su lista. Además, los tres bucles sobre `get_collision_exceptions()`
  (`check_body_collision()`, el fundido de la cabeza y el rayo del suelo) se saltan los nulos.
- **Motivo:** si se libera un objeto que aún es excepción de colisión del jugador (GXDK la quita
  del objeto soltado cuando deja de tocar la mano, tras un retardo de 1 s), el servidor de física
  se queda con su RID en la lista del `CharacterBody3D`. `get_collision_exceptions()` devuelve un
  nulo y, en cada llamada, `ERROR: Parameter "body" is null` (`body_get_object_instance_id`, con
  Jolt y con Godot Physics). `GXDKPhysicalMovementHandler` y `GXDKRaycastBody` fallaban en cada
  frame con `SCRIPT ERROR: Cannot call method 'get_rid' on a null value`, para siempre: el
  temporizador borraba el par sin quitar la excepción.
- **Origen:** visto en el banco de pruebas (`test_finger_grab`, 2026-11-28); arreglado el
  2026-11-29. Backlog P2.
- **Comprobado (sin casco):** `tests/test_pickup_bodies` coge una caja con la mano de GXDK, la
  suelta junto a la mano y la libera. Sin el parche, `SCRIPT ERROR` en cada frame; con él, ninguna
  excepción nula y ningún aviso del motor con `queue_free()`. Con `free()` directo quedan dos
  avisos del motor durante un frame (hasta la llamada diferida) y ningún `SCRIPT ERROR`. No se ha
  probado en el casco.
- **Visto, no incluido:** `_on_collision_check_timer()` dice recorrer una copia de la lista, pero
  la asigna sin `duplicate()`; al borrar un par se salta el siguiente hasta el próximo tic (0,1 s).
  No da errores.
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** PR abierto, [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136) (2026-11-29), junto con P1 y P2:
  [borrador](borradores-pr-upstream.md#p6--excepción-de-un-cuerpo-liberado).

## P7 · `GXDKPickup`: giro de un `PhysicalBone3D`

- **Ficheros:** `gxdk.gd`, en `apply_torque_to_target()`, y
  `player/interaction_functions/gxdk_pickup.gd`, en `_handle_picked_up_dynamic()`.
- **Cambio:** `apply_torque_to_target()` acepta un `PhysicsBody3D` (antes `RigidBody3D`): a un
  `RigidBody3D` le sigue aplicando `apply_torque()`, a un `PhysicalBone3D` le aplica el impulso del
  paso (`PhysicsServer3D.body_apply_torque_impulse(rid, par × delta)`), como ya hace
  `apply_force_to_target()` con la fuerza, y con otros tipos hace `push_error`. En
  `_handle_picked_up_dynamic()`, `if _picked_up is RigidBody3D:` pasa a incluir `PhysicalBone3D` y
  se quita el `else` con el TODO.
- **Motivo:** un `PhysicalBone3D` cogido (desde `605459a`) seguía la posición de la mano pero no
  su giro: `PhysicalBone3D` no tiene `apply_torque()` y el código dejaba un TODO.
- **Origen:** TODO de upstream; hecho en este repo el 2026-11-29. Backlog P2.
- **Comprobado (sin casco):** `tests/test_pickup_bodies` coge un `PhysicalBone3D` simulando (un
  hueso con su `PhysicalBoneSimulator3D`, sin articulación) y una caja rígida, los levanta y gira
  el mando 60° sobre la vertical. Antes, el hueso giraba 0,1°; después, 60,0°, igual que la caja.
  No se ha probado con un ragdoll con articulaciones ni en el casco.
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** no se envía (KIT-20). Borrador, como referencia:
  [borradores-pr-upstream.md](borradores-pr-upstream.md#p7--giro-de-un-physicalbone3d).

## P8 · `GXDKCollisionHand`: poses de dedos en los overrides

- **Ficheros:** `hands/gxdk_collision_hand.gd` (clase `TargetOverride`, `add_target_override()`,
  `_update_target()`, los setters de `finger_poses` y `open_finger_poses`, funciones nuevas
  `get_current_finger_poses()`, `get_current_open_finger_poses()`, `_get_finger_poses_override()` y
  `_update_finger_poses()`) y `player/interaction_functions/gxdk_pickup.gd` (`pickup_object()` y
  `drop_held_object()`).
- **Cambio:** `TargetOverride` lleva `finger_poses` y `open_finger_poses` opcionales, y
  `add_target_override(target, priority, offset, p_finger_poses = null, p_open_finger_poses = null)`
  los recibe. La mano aplica a su `GXDKFingerPosesModifier3D` las poses del override de más
  prioridad que las trae o, si ninguno, sus `finger_poses` y `open_finger_poses`. Si se vuelve a
  añadir el override de un `target` sin poses, se conservan las que tenía (así se puede mover el
  offset sin perderlas, como hacen `GXDKHandle` y `GXDKAvatarCollisionHand`). `GXDKPickup` pasa las
  poses del `GXDKGrabPoint` en el override, en vez de escribirlas en la mano, y al soltar ya no las
  pone a `null`. Con los valores por defecto, la API anterior funciona igual.
- **Motivo:** TODO de upstream en `pickup_object()`. El agarre pisaba las `finger_poses` propias
  de la mano (las de un juego se perdían al soltar) y otro override (un asa, una herramienta de
  agarre) no podía poner poses sin pelearse con el agarre.
- **Compatibilidad:** quien leía `hand.finger_poses` para saber las poses del objeto cogido debe
  usar `get_current_finger_poses()`; en este repo, `GXDKControllerFingersModifier3D` (KIT-12) y
  `GXDKArmsModifier3D` ya lo hacen. El módulo `gxdk_cuerpo_xr` del juego lee `finger_poses` en su
  copia de GXDK, sin este parche; al migrar a `body/` queda resuelto.
- **Encaje con KIT-12 y la herramienta de agarre del editor:** `GXDKControllerFingersModifier3D`
  deja los dedos a GXDK cuando la mano lleva poses, vengan del punto agarrado, de otro override o
  de la propia mano (antes solo miraba el `GXDKGrabPoint`). La futura herramienta puede dar las
  poses con un `GXDKGrabPoint` o pasarlas en un override propio, y el modificador de mandos se
  aparta solo.
- **Origen:** TODO de upstream; hecho en este repo el 2026-11-29. Backlog P2.
- **Comprobado (sin casco):** `tests/test_pickup_bodies` (poses propias en la mano, coger una caja
  con un `GXDKGrabPoint` con poses, actualizar su override sin poses, otro override de más
  prioridad con otras poses, quitarlo y soltar: en cada paso, las poses esperadas en
  `get_current_finger_poses()` y en el modificador, y las propias sin cambiar). El banco entero
  pasa (`test_controller_fingers`, `test_finger_grab`, `test_handles`…). No se ha probado en el
  casco.
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** no se envía (KIT-20). Borrador, como referencia:
  [borradores-pr-upstream.md](borradores-pr-upstream.md#p8--poses-de-dedos-en-los-overrides).

## P9 · `plugin.gd`: herramienta de agarre del editor

- **Fichero:** `plugin.gd`: constante `GRAB_POSE_DOCK`, variable `grab_pose_dock`, en
  `_enter_tree()` y `_exit_tree()`, y funciones nuevas `_handles()` y `_forward_3d_gui_input()`.
- **Cambio:** el plugin crea el panel «GXDK Grab Pose» (`editor/grab_pose/gxdk_grab_pose_dock.gd`,
  nuevo), lo quita al salir y le pasa `_handles()` (cuerpos y `GXDKGrabPoint`) y
  `_forward_3d_gui_input()`. El panel solo se queda el clic del visor mientras «Pick point» está
  activo. Antes, `plugin.gd` solo registraba el gizmo de las zonas de snap.
- **Motivo:** el panel necesita el clic en el visor 3D para marcar el punto de agarre, y eso solo
  lo da un `EditorPlugin` registrado. Un `plugin.cfg` propio no vale: Godot 4.7.2 no lista un
  `plugin.cfg` dentro de una carpeta que ya tiene el suyo (KIT-03). Un `EditorPlugin` no puede
  registrar otro ([KIT-17](decisiones.md#decisiones-propias-del-kit-kit-n)).
- **Compatibilidad:** a ningún proyecto le cambia nada en ejecución. En el editor aparece una
  pestaña más junto al Inspector, que se puede mover o cerrar.
- **Origen:** backlog P2 (herramienta de agarre), hecho en este repo el 2026-11-29.
- **Comprobado (sin casco):** `tests/editor/gxdk_test_grab_pose` dentro del editor sin ventana
  (clic, deshacer, cambiar de mano, espejo, guardar y volver a cargar) y una vez con ventana, para la
  captura. Falta probarlo a mano con el ratón
  ([herramienta de agarre](../caracteristicas/herramienta-de-agarre.md#pruebas)).
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** no se envía (KIT-20). Se propuso en el issue [GodotVR#137](https://github.com/GodotVR/godot-xr-development-kit/issues/137), cerrado el
  2026-11-29; sigue en el fork ([#1](https://github.com/lone101/godot-xr-development-kit-advance/issues/1), panel en inglés).
  [Borrador](borradores-pr-upstream.md#p9--herramienta-de-agarre-en-el-editor), como referencia.

## P10 · CI: gdlint de verdad, solo con avisos nuevos

- **Fichero:** `.github/workflows/static_checks.yml`, en el paso «Lint Godot XR Development Kit»,
  y el script nuevo `misc/workflow_scripts/gdlint_changed.py`.
- **Cambio:** el bucle de upstream (`if [ -f $file]; then`, sin espacio antes de `]`) nunca
  ejecutaba gdlint. Ahora el paso baja `main` de GodotVR (`git fetch --depth=1`) y llama a
  `gdlint_changed.py --base FETCH_HEAD` con los `.gd` cambiados. Un fichero falla si tiene **más**
  avisos que en GodotVR, o alguno si es nuevo, o si no se puede analizar y en GodotVR sí.
- **Motivo:** el código heredado trae unos 90 avisos de estilo y dos ficheros que gdlint no puede
  analizar (`gxdk_raycast_body.gd`, `gxdk_physical_movement_handler.gd`, por cadenas multilínea).
  Limpiarlos ensuciaría cada fusión con upstream. `comprobar.py` usa el mismo script con
  `godotvr/main`, o `origin/main` si no está el remoto.
- **Origen:** issue del fork [#2](https://github.com/lone101/godot-xr-development-kit-advance/issues/2), 2026-11-29.
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** no se envía (KIT-20).

## P11 · `GXDKUI2Din3D`: nada en cada frame con material propio

- **Fichero:** `components/ui/gxdk_ui_2d_in_3d.gd`, en `_process()`.
- **Cambio:** `if display_viewport:` pasa a `if display_viewport and not custom_material:`, con un
  comentario en inglés.
- **Motivo:** con `custom_material`, `_material` es nulo y `_viewport_size` no se actualiza nunca.
  Por eso `_process()` llamaba a `_set_shader_parameters()` en cada frame; desde P2 la llamada no
  hacía nada, pero se repetía. Con un viewport de fondo transparente, además, llamaba a
  `_update_material()` en cada frame. Con material propio no hay nada que sincronizar.
- **Origen:** nota del borrador de P2; issue del fork [#3](https://github.com/lone101/godot-xr-development-kit-advance/issues/3), 2026-11-29.
- **Comprobado (sin casco):** `tests/test_ui_custom_material`. Con material propio, 30 frames
  después de cambiar el subrect y el tamaño: 0 llamadas. Sin material propio, el tamaño nuevo se
  aplica una sola vez.
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** no se envía (KIT-20).

## P12 · `GXDK`: el temporizador de excepciones recorre una copia

- **Fichero:** `gxdk.gd`, en `_on_collision_check_timer()`.
- **Cambio:** `var pairs = _collision_exception_pairs` pasa a
  `_collision_exception_pairs.duplicate()`, como ya decía su comentario («We loop a copy»).
- **Motivo:** el bucle borraba pares del mismo array que recorría, así que se saltaba el par
  siguiente a cada uno borrado hasta el tic siguiente (0,1 s). No daba errores, solo retrasaba la
  limpieza. El fallo viene de upstream.
- **Origen:** visto al hacer P6; issue del fork [#4](https://github.com/lone101/godot-xr-development-kit-advance/issues/4), 2026-11-29.
- **Comprobado (sin casco):** `tests/test_collision_exception_timer` (tres pares soltados, un solo
  tic: antes quedaba uno; ahora, ninguno) y `test_pickup_bodies` sigue pasando.
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** no se envía (KIT-20).

## P13 · `plugin.gd`: aviso si el proyecto no usa Jolt

- **Fichero:** `plugin.gd`: constante `PHYSICS_MONITOR` y unas líneas al final de `_enter_tree()`.
- **Cambio:** al cargar el plugin en el editor, si `physics/3d/physics_engine` no es
  `"Jolt Physics"`, sale un `push_warning()` que dice cómo fijarlo. El texto y la comprobación son de
  `GXDKPhysicsMonitor.get_engine_warning()` / `is_jolt()` (`debug/`, clase nueva), que también
  avisa al arrancar el juego si está en la escena.
- **Motivo:** con `DEFAULT`, Godot 4.7.2 usa Godot Physics: un cuerpo despierto cuesta el triple y
  las pilas de cajas no llegan a dormirse (KIT-09). Todo el kit se ha medido con Jolt.
- **Origen:** backlog P2 (recomendar o fijar Jolt); issue del fork [#5](https://github.com/lone101/godot-xr-development-kit-advance/issues/5), 2026-11-29.
- **Comprobado (sin casco):** el editor del proyecto anfitrión de `comprobar.py`, que no fija
  Jolt, saca el aviso una vez al importar.
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** no se envía (KIT-20).

## P14 · `GXDKGrabPoint` y `GXDKRigidBodyBehaviour`: aviso con `can_sleep` apagado

- **Ficheros:** `components/decorators/gxdk_grab_point.gd` y
  `components/decorators/gxdk_rigid_body_behaviour.gd`, en `_get_configuration_warnings()`.
- **Cambio:** un aviso más si el padre es un `RigidBody3D` con `can_sleep = false` y sin congelar:
  no se duerme nunca y cuesta física en cada frame.
- **Motivo:** KIT-09 se apoya en que los agarrables se duerman; ningún fichero del kit tocaba
  `can_sleep`. El aviso solo sale en el editor (triángulo amarillo en el árbol de la escena).
- **Origen:** backlog P2; issue del fork [#6](https://github.com/lone101/godot-xr-development-kit-advance/issues/6), 2026-11-29.
- **Comprobado (sin casco):** `tests/test_physics_sleep` (sin aviso con `can_sleep` encendido, con
  aviso apagado) y que la caja con `GXDKGrabPoint` se duerme al soltarla, al salir de un
  `GXDKSnapZone` y con la mano quieta al lado.
- **Estado en este repo:** aplicado (2026-11-29).
- **Upstream:** no se envía (KIT-20).

## Re-guardados sin cambio funcional

Godot 4.7 volvió a guardar `hands/gxdk_hand_palm.shape`, `hands/gxdk_hand_digit.shape`,
`shaders/highlight_by_vertex.material` (binarios) y `hands/gltf/ghost_material.tres` (quita
`load_steps`). Son ruido: no hay que llevarlos a este repo. Si el kit sube a 4.7, se regenerarán
solos.

## Cambios en el proyecto, no en el núcleo

- **Action map** (`openxr_action_map.tres` del juego): añade `grip` (float), `primary_click` (bool) y
  `primary` (Vector2) con las mismas asociaciones que las antiguas `grab`/`teleport`/`move`
  (DEC-63), y `trigger_touch`/`thumb_touch` solo en el perfil Touch (DEC-206).
- **`.gxdk-source-commit`**: fichero del juego con el SHA de upstream de su copia.
