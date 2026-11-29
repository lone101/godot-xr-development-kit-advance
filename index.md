# Godot XR Development Kit Advance — índice del repositorio

Fork personal de **Godot XR Development Kit (GXDK)** para evolucionarlo hacia un uso intensivo,
con las necesidades que van saliendo de los proyectos que lo usan (el primero,
*the game*, Meta Quest 3).

Toda la documentación propia está en [DOC/](DOC/index.md). El `README.md` es el del proyecto
original y se mantiene casi intacto para facilitar las fusiones con upstream.

## ¿Qué contexto necesitas? (pregunta obligada para la IA)

> Carga **solo** la carpeta que corresponda a la tarea; cada `index.md` dice qué fichero leer.
> No leas toda la documentación de golpe.

| Si la tarea es… | Empieza por |
|---|---|
| Entender cómo está montado GXDK (staging, rig, manos, física) | [DOC/arquitectura](DOC/arquitectura/index.md) |
| Saber qué nodo o clase usar para una capacidad | [DOC/caracteristicas](DOC/caracteristicas/index.md) |
| Brazos con IK, cuerpo completo, dedos del avatar, colisión del antebrazo | [DOC/extension-cuerpo](DOC/extension-cuerpo/index.md) |
| Probar sin casco, el banco de pruebas `tests/`, modelos de ejemplo y licencias | [DOC/pruebas](DOC/pruebas/index.md) |
| Qué se ha cambiado respecto al GXDK original y por qué | [DOC/modificaciones](DOC/modificaciones/index.md) |
| Qué queremos evolucionar, el backlog, cómo documentar | [DOC/evolucion](DOC/evolucion/index.md) |
| **Modificar** el kit (parche, componente nuevo, portar del juego, sincronizar, comprobar) | Las skills de [CLAUDE.md](CLAUDE.md#skills-del-proyecto-claudeskills), en `.claude/skills/` |
| **Usar** el kit desde un juego con Claude Code (skills `gxdk-*` para importar en el juego) | [skills/README.md](skills/README.md) y [skills para los juegos](DOC/evolucion/skills-para-juegos.md) |

## Estado rápido

- Base del fork: `GodotVR/godot-xr-development-kit@605459a` (el canónico), al día con su `main`
  desde el 2026-11-28. Partió de `BastiaanOlij/godot-xr-development-kit@751d0d4` (ver
  [procedencia](DOC/modificaciones/procedencia-y-remotos.md)).
- Godot objetivo: 4.6+ (upstream); el proyecto consumidor usa 4.7.x con renderer Mobile.
- Extensión de cuerpo en `body/` desde el 2026-11-28 (API en inglés, KIT-03 y KIT-04), probada sin
  casco con un maniquí de ejemplo en el banco de pruebas `tests/` (KIT-05); falta el casco.
- Cuerpo completo (2026-11-28): la cabeza se oculta separando su malla, sin escalar el hueso, y
  su sombra la conserva con `cast_shadows` (KIT-13); postura sentada o automática con la altura
  calibrada (KIT-14). El brazo «aplastado» de `IK_ARMS` era el corte abierto del maniquí, ya
  tapado. Falta el Quest (manchas con sombras).
- Pantalla de carga configurable desde `GXDKStaging` (logo, textos, carga siempre visible):
  parches P4 y P5 del 2026-11-28, probados sin casco (no se envían a GodotVR, KIT-20).
- Simulador de escritorio para jugar sin casco (`debug/gxdk_desktop_simulator.gd`, KIT-07): cabeza
  y mandos simulados con teclado y ratón, cámara libre y capturas.
- Locomoción a pie con dos sticks (`GXDKWalkMovement`, KIT-08): andar, giro a pasos, salto y
  agache opcionales; probada sin casco con el simulador.
- Asas, pomos y tiradores (`GXDKHandle` + `GXDKHandleJoint`, KIT-10): puertas, cajones, palancas y
  pomos que se mueven con la mano dentro de sus límites, sin hacer trepar al jugador; probados sin
  casco con el simulador.
- Físicas por zonas para los agarrables: estudiado y descartado con Jolt (KIT-09); lo que se pide
  es que los agarrables se duerman ([medidas](DOC/pruebas/medidas-fisica-por-zonas.md)).
- Núcleo (2026-11-29): parches P6 (excepción de colisión de un cuerpo liberado), P7 (giro de un
  `PhysicalBone3D` cogido) y P8 (poses de dedos en los overrides de la mano), probados sin casco;
  P6 está en el PR GodotVR#136; P7 y P8 no se envían (KIT-20). Capas de física con constantes en `GXDKPhysicsLayers` (KIT-15).
- Herramienta de agarre en el editor (2026-11-29, KIT-17, parche P9): panel «GXDK Grab Pose» que
  apoya la palma con un clic y cierra los dedos solos sobre el objeto (`GXDKFingerPoseSolver`), y
  lo guarda en el `GXDKGrabPoint`. Probada sin casco y en el editor sin ventana; falta probarla a
  mano con el ratón y la pose en el Quest.
- Skills para los juegos (2026-11-29, KIT-18): seis skills `gxdk-*` en `skills/`, que se
  importan en `.claude/skills/` del juego con una junction o una copia.
- Última revisión de esta documentación: 2026-11-29.
