# Backlog de necesidades

> **Cuándo leer:** al planificar o al empezar una tarea. Actualízalo al cerrar cada una.
> Estado: `[ ]` pendiente · `[~]` en curso · `[x]` hecha · `[?]` por decidir.

## P0 · Base del fork

- [x] 2026-11-28 · **Fusionar `godotvr/main`** (4 commits: filtros de snap por grupo, callbacks de
  captura, huesos físicos). Sin conflictos; base del fork en GodotVR `605459a`
  ([procedencia](../modificaciones/procedencia-y-remotos.md#historial)).
- [x] 2026-11-28 · **Aplicar P1 y P2** ([parches](../modificaciones/parches-al-nucleo.md)): suelo
  CSG y `null` en la UI. Reproducidos y comprobados sin casco; falta probarlos en el casco.
- [ ] **Enviar los PR de P1 y P2 a GodotVR**: preparados en
  [borradores-pr-upstream.md](../modificaciones/borradores-pr-upstream.md), sin abrir. Lo decide el
  usuario.
- [?] **Identidad del plugin:** `plugin.cfg` (nombre, descripción, autor, versión) y ruta de
  instalación (`addons/godot-xr-development-kit` o una propia). Hay que decidirlo antes de que el
  juego pase a usar el fork.
- [?] **Cómo lo consume el juego:** submódulo de git en `addons/` (recomendado por upstream) o copia
  sincronizada. Con submódulo desaparece `.gxdk-source-commit` y la revisión semanal cambia.

## P1 · Traer la extensión de cuerpo

- [x] 2026-11-28 · **Mover `gxdk_cuerpo_xr` a este repositorio** como módulo propio, sin depender
  del juego: carpeta hermana `body/` ([KIT-03](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)).
  Godot 4.7.2 no detecta un `plugin.cfg` dentro de la carpeta del kit, así que va sin el suyo, con
  el plugin GXDK. Las 9 clases cargan sin errores; falta probarlas con un modelo y en el casco.
- [x] 2026-11-28 · **Idioma de la API:** inglés con prefijo `GXDK`, sin alias
  ([KIT-04](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)). Renombrados en
  [migración del juego](../extension-cuerpo/migracion-del-juego.md).
- [x] 2026-11-28 · Traer `poses/*.tres` y `jugador_xr.tscn` (`body/poses/gxdk_fingers_*.tres` y
  `body/gxdk_avatar_character_body_3d.tscn`, con UID nuevos y rutas del kit).
- [ ] **Migrar el juego** a `body/` ([pasos](../extension-cuerpo/migracion-del-juego.md#pasos-para-que-el-juego-use-el-kit)).
  Depende de cómo lo consuma (P0).
- [x] 2026-11-28 · **Banco de pruebas** en `tests/` (KIT-05) a partir de `poc/cuerpo_xr` y
  `poc/colision_manos`: 6 pruebas con `OK`/`FALLO` y `measure_hand.gd`, con un maniquí generado con
  Meshy (20 créditos). Se lanzan con `comprobar.py --pruebas`; todas en `OK` sin casco
  ([banco de pruebas](../pruebas/banco-de-pruebas.md)). Falta verlas en el casco.

## P2 · Mejoras detectadas

- [x] 2026-11-28 · **Logo y textos de la pantalla de carga configurables** desde fuera (sustituye a
  P3): parche P4, grupo `Loading Screen` de `GXDKStaging` (`loading_screen_logo`, `_splash`,
  `_continue_text`, `_button_icon`) ([KIT-06](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)).
  Probado sin casco (`test_staging_loading_screen`); falta verlo en el casco.
- [x] 2026-11-28 · **Carga siempre visible** como opción de `GXDKStaging` (lo que hace
  `StagingJuego`): parche P5, `always_show_loading_screen` y `minimum_loading_screen_time`. Probado
  sin casco; falta el casco y que el juego cambie `StagingJuego` por la opción.
- [ ] **Enviar los PR de P4 y P5 a GodotVR** (P5 después de P4): preparados en
  [borradores-pr-upstream.md](../modificaciones/borradores-pr-upstream.md), sin abrir. Lo decide el
  usuario.
- [x] 2026-11-28 · **Simulador de escritorio** a partir de `ModoSinCasco`: `GXDKDesktopSimulator` y
  `GXDKFreeCamera` en `debug/` ([KIT-07](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)),
  con cabeza y mandos simulados como trackers, cámara libre y capturas
  ([controles](../caracteristicas/simulador-de-escritorio.md)). Probado con `test_desktop_simulator`
  y con la staging; falta usarlo a mano un rato para ajustar controles y sensibilidad, y que el
  juego cambie `ModoSinCasco` por él.
- [x] 2026-11-28 · **Locomoción a pie** genérica a partir de `LocomocionPie`: `GXDKWalkMovement` en
  `player/movement_providers/` ([KIT-08](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)),
  con andar, giro a pasos o suave, salto y agache opcionales y valores de confort
  ([locomoción](../caracteristicas/locomocion.md#gxdkwalkmovement-gxdkmovementprovider)). Probado
  con `test_walk_movement` y el simulador (velocidades, giros, salto, pared); falta el casco y que el
  juego cambie `LocomocionPie` por él.
- [ ] **Viñeta de confort** genérica al andar y al girar (la del juego va en el shader de su visor,
  DEC-104): un nodo en la `XRCamera3D` que oscurezca la periferia con la velocidad, conectado a
  `GXDKWalkMovement` (`get_desired_velocity()`, `snap_turned`) y a `GXDKDirectMovement`.
- [x] 2026-11-28 · **Componente de asa, pomo o tirador** a partir de `TiradorAgarrable` +
  `encajar_en`: `GXDKHandle` y `GXDKHandleJoint` en `components/handles/`
  ([KIT-10](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)), con bisagra, raíl y
  giro de muñeca, límites, vuelta con muelle, bloqueo y suelta por distancia; la mano se encaja
  con el avatar y con las manos de GXDK, y el asa nunca hace trepar
  ([asas y articulaciones](../caracteristicas/asas-y-articulaciones.md)). Probado con
  `test_handles` y el simulador; falta el casco y que el juego cambie `TiradorAgarrable`,
  `PuertaTirador` y `CajonTirador` por ellas.
- [ ] **Asas: lo que el juego tenía y el kit aún no.** La manilla que gira al cogerla o al pulsar
  (`giro_manilla_grados` de `PuertaTirador`) y alternar abierto/cerrado con el gatillo con la mano
  en el asa (`PulsacionMano`). Las dos se pueden hacer encima de `GXDKHandle.grabbed` y
  `GXDKHandleJoint.move_to()`.
- [ ] **Asas que hacen trepar cuando se quiere** (una puerta con llave o un peldaño articulado):
  `GXDKPickup._process_locomotion()` se salta la lógica de cuerpo estático de todo cuerpo con
  `_xr_custom_pickup_handler`, devuelva lo que devuelva, así que con un `GXDKLocomotionHandler` no
  se puede delegar en GXDK. Haría falta un parche que respete el valor de vuelta del gancho
  (candidato a PR a GodotVR). Solo si un juego lo pide.
- [x] 2026-11-28 · **Calibración de brazo y altura** reutilizable: `GXDKBodyCalibration` y
  `GXDKBodyMeasurements` en `body/` (KIT-11, [calibración](../extension-cuerpo/calibracion.md)).
  La UI la pone cada juego. Pendiente de validar en el Quest: el hombro estimado y la holgura.
- [x] 2026-11-28 · **Ocultar la cabeza** en cuerpo completo sin escalar el hueso (manchas en el
  Quest, DEC-213): `GXDKHeadMeshSplitter` separa cabeza y cuello en una malla aparte que no se
  dibuja (KIT-13, [cuerpo completo](../extension-cuerpo/cuerpo-completo.md#cabeza-oculta-kit-13)).
  Pendiente de validar en el Quest: que se vayan las manchas.
- [x] 2026-11-28 · Cuerpo completo **en modo sentado** (salía agachado): `GXDKPlayerAvatar.posture`
  (`STANDING`, `SEATED` o `AUTO` con la altura calibrada) y caderas y piernas sentadas en
  `GXDKFullBodyModifier3D` (KIT-14, [sentado](../extension-cuerpo/cuerpo-completo.md#sentado-kit-14)).
  Pendiente de validar en el Quest con sillas reales.
- [x] 2026-11-28 · **Sombra del avatar** con cabeza: con `cast_shadows`, la cabeza separada de
  KIT-13 queda en `SHADOWS_ONLY` (no se ve y proyecta sombra); `cast_shadows` se puede cambiar en
  juego ([cuerpo completo](../extension-cuerpo/cuerpo-completo.md#cabeza-oculta-kit-13)).
  Pendiente de validar en el Quest con sombras (manchas).
- [x] 2026-11-29 · Orientación de un `PhysicalBone3D` agarrado (TODO upstream en `gxdk_pickup.gd`):
  parche [P7](../modificaciones/parches-al-nucleo.md#p7--gxdkpickup-giro-de-un-physicalbone3d),
  `GXDK.apply_torque_to_target()` le aplica un impulso de giro. Probado con `test_pickup_bodies`
  (60° con el mando a 60°; antes, 0,1°); PR en borrador, sin abrir. Falta verlo en el casco con un
  ragdoll de verdad (con articulaciones).
- [x] 2026-11-29 · `finger_poses` dentro del sistema de overrides (TODO upstream): parche
  [P8](../modificaciones/parches-al-nucleo.md#p8--gxdkcollisionhand-poses-de-dedos-en-los-overrides).
  `add_target_override()` acepta poses de dedos opcionales, manda el override de más prioridad que
  las trae y la mano ya no pierde las suyas al soltar. `GXDKControllerFingersModifier3D` (KIT-12) y
  `GXDKArmsModifier3D` miran `get_current_finger_poses()`. Probado con `test_pickup_bodies`; PR en
  borrador, sin abrir.
- [x] 2026-11-29 · Convención de **capas de física** documentada y con constantes (KIT-15):
  `GXDKPhysicsLayers` en `misc/` (1 mundo, 2 agarrables, 19 asas, 20 UI, 21-23 zonas e inactivos
  de KIT-09, 32 reservada por `GXDK`), usada por `GXDKHandle`, las pruebas y el estudio KIT-09
  ([capas de física](../arquitectura/fisica-y-utilidades.md#capas-de-física)).
- [x] 2026-11-29 · **Excepción de colisión nula** (fallo del núcleo, visto en el banco de pruebas el
  2026-11-28): si se liberaba un objeto que aún era excepción de colisión del jugador,
  `GXDKPhysicalMovementHandler` y `GXDKRaycastBody` llamaban a `get_rid()` sobre un nulo en cada
  frame. Parche [P6](../modificaciones/parches-al-nucleo.md#p6--gxdk-excepción-de-un-cuerpo-liberado):
  GXDK quita la excepción al liberar el cuerpo (por RID) y los bucles saltan los nulos. Probado con
  `test_pickup_bodies`; PR a GodotVR en borrador, sin abrir.
- [x] 2026-11-28 · **Dedos según el mando, con y sin el modelo del mando en la mano** (pedido por
  el usuario el 2026-11-28). `GXDKControllerFingersModifier3D` da un cierre por dedo (KIT-12): el
  pulgar a medias con los toques del stick, los botones o el reposapulgar (un cuarto con la
  proximidad), el índice proporcional al gatillo y los otros tres al agarre, suavizados. Igual con
  el modelo del mando visible u oculto, con la mano de GXDK y con el avatar. El simulador de
  escritorio da proximidad, toques y gatillo y agarre analógicos; `test_controller_fingers` mide
  las curvas ([dedos y agarre](../extension-cuerpo/dedos-y-agarre.md)). Pendiente de validar en el
  Quest: que lleguen la proximidad y `trigger_curl`, y los pesos y las rapideces.
- [x] 2026-11-29 · **Skills de Claude Code para los juegos que usan el kit** (pedido por el
  usuario). Seis skills `gxdk-*` en `skills/` (con `.gdignore`, viajan con el addon): jugador y
  staging, agarre y asas, avatar, locomoción, sin casco y migración. Se importan en
  `.claude/skills/` del juego con una junction o una copia; `comprobar_doc.py` revisa sus rutas
  (KIT-18, [skills para los juegos](skills-para-juegos.md)). Falta verlas listadas en una sesión de
  Claude Code dentro de un juego real.
- [x] 2026-11-29 · **Calculador de la posición de los dedos al agarrar y herramienta de editor
  para decidir cómo se agarra** cada objeto (pedido por el usuario el 2026-11-28, con este diseño:
  mover y girar el objeto, marcar un punto, la mano se coloca sola y después se ajustan a mano la
  mano y cada dedo). Panel «GXDK Agarre» en la escena del objeto, sobre sus `GXDKGrabPoint` (KIT-17,
  parche P9). `GXDKFingerPoseSolver` cierra los dedos con la piel de la malla hasta tocar las
  formas de colisión, y se guarda en el transform y las `finger_poses` del punto, que P8 lleva a la
  mano al coger ([herramienta de agarre](../caracteristicas/herramienta-de-agarre.md)). Probado
  sin casco: `test_finger_pose_solver`, `test_grab_pose_simulator` y el panel dentro del editor
  (`tests/editor/`). Falta probar el panel a mano con el ratón y la pose en el Quest. Pendientes
  aparte: calcular para el avatar de `body/` y que los dedos no choquen entre sí.
- [x] 2026-11-28 · Brazo de `IK_ARMS` **aplastado junto al hombro** con un modelo en T (maniquí de
  ejemplo, visto desde fuera). Se reproduce, pero **no es el giro**: la sección del brazo junto al
  hombro cambia menos de un 8 % y `twist_share` solo gira el antebrazo. Era el **corte abierto e
  irregular** del modelo de brazos (4–11 cm del hombro), que de canto parecía una placa. El
  maniquí lleva ahora el muñón tapado (`tests/models/tapar_brazos.py`) y `test_arm_shoulder` lo
  mide; los modelos de brazos deben venir con el corte cerrado
  ([modelos](../extension-cuerpo/modelos-y-huesos.md#requisitos-del-modelo)).
- [x] 2026-11-28 · **Estudio: activar las físicas de los agarrables por zonas.** No se hace
  (KIT-09): con Jolt, los cuerpos dormidos casi no cuestan y cada activación mete un pico
  ([medidas](../pruebas/medidas-fisica-por-zonas.md), banco en `tests/bench/`). Salen de él las tres
  tareas siguientes y la medida en el Quest (P3).
- [ ] **Recomendar o fijar Jolt.** Si `project.godot` no fija `physics/3d/physics_engine`
  (`DEFAULT`), Godot 4.7.2 usa Godot Physics, donde un cuerpo despierto cuesta el triple y las pilas
  de cajas no llegan a dormirse (KIT-09). Mínimo: decirlo en la documentación de instalación del
  kit. Más: un aviso del plugin (`plugin.gd`, sería un parche) cuando el motor no sea Jolt.
- [ ] **Comprobar que los agarrables de GXDK se pueden dormir** (`can_sleep`). A 2026-11-28 ningún
  fichero del kit toca `can_sleep` ni `sleeping` (solo `freeze`, en `GXDKSnapZone` y
  `GXDKCollisionHand`). Falta una prueba `test_` que compruebe que un `RigidBody3D` con
  `GXDKGrabPoint` o `GXDKRigidBodyBehaviour` se duerme tras soltarlo, tras salir de un
  `GXDKSnapZone` y con la mano quieta cerca. Valorar también un aviso de configuración si un
  agarrable tiene `can_sleep = false`.
- [ ] **Contar los cuerpos despiertos en el depurador.** Con Jolt,
  `PhysicsServer3D.get_process_info(INFO_ACTIVE_OBJECTS)` devuelve siempre 0 (KIT-09), así que hay
  que contar los `sleeping` de los `RigidBody3D` (por ejemplo, una herramienta en `debug/` junto al
  simulador) para vigilarlo en el casco.

## P3 · Calidad y mantenimiento

- [~] CI propia: checks de upstream (`static_checks.yml`, cabeceras, UIDs) y, más adelante, pruebas
  sin casco. Ya hay versión local: `.claude/skills/gxdk-comprobar/comprobar.py` (cabeceras, LF,
  gdlint y carga en Godot). Falta llevarla a GitHub Actions.
- [ ] **gdlint en rojo por código heredado** (2026-11-28, gdtoolkit 4.5.0): `comprobar.py` revisa todo
  lo que difiere de `origin/main` y encuentra 81 problemas de estilo que ya estaban en GodotVR
  (`gxdk_pickup.gd`, `gxdk_ui_2d_in_3d.gd`…); `gxdk_raycast_body.gd` no se puede analizar por una
  cadena multilínea. El CI de upstream no lo ve porque `static_checks.yml` tiene `if [ -f $file]`
  sin espacio antes de `]` y nunca ejecuta gdlint. Decidir: comparar solo contra los problemas que
  ya había (recomendado, no ensucia las fusiones), limpiar el estilo upstream o enviar el arreglo
  del CI a GodotVR.
- [ ] Llevar `comprobar.py --pruebas` (el [banco de pruebas](../pruebas/banco-de-pruebas.md)) a la CI
  propia: necesita Godot 4.7 en el runner y unos 10 minutos.
- [ ] Revisión periódica de GodotVR adaptada al fork (la del juego, DEC-203, es semanal).
- [ ] Validar en el Quest lo que solo se ha probado sin casco ([decisiones](../modificaciones/decisiones.md#pendiente-de-validar-en-el-casco)).
- [ ] **Medir la física en el Quest** con el perfilador de Godot o con OVR Metrics: el reposo con
  muchos agarrables, el coste de los cuerpos despiertos y el pico al activar muchos a la vez. La
  escala ×3-4 del PC al Quest de KIT-09 es una estimación sacada de Geekbench
  ([medidas](../pruebas/medidas-fisica-por-zonas.md#escala-al-quest-3)).
- [x] 2026-11-29 · Nota de licencias: MIT del kit y origen, prompt y licencia del maniquí en
  [modelos y licencias](../pruebas/modelos-y-licencias.md). La cuenta de Meshy es de pago: el
  maniquí es del autor y va bajo MIT.

## Hecho

- [x] 2026-11-28 · Fork creado, clonado y con remotos `origin`, `upstream` y `godotvr`.
- [x] 2026-11-28 · Primera documentación en `DOC/` (arquitectura, características, extensión de
  cuerpo, modificaciones, evolución).
- [x] 2026-11-28 · Skills para modificar el kit en `.claude/skills/` (KIT-02): cambiar el núcleo,
  componente nuevo, portar del juego, sincronizar upstream, comprobar y documentar.
