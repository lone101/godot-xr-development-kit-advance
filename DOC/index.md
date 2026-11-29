# DOC — índice general

Documentación de **GXDK Advance**: cómo funciona el kit, qué le hemos añadido o cambiado y
hacia dónde lo llevamos. Está organizada para que una IA cargue solo el contexto de la tarea.

## Áreas

| Carpeta | Qué contiene | Cuándo cargarla |
|---|---|---|
| [arquitectura/](arquitectura/index.md) | Capas del sistema, ciclo de vida (staging → stage), rig del jugador, manos e interacción, física y utilidades `GXDK`. | Para entender o tocar el núcleo de GXDK. |
| [caracteristicas/](caracteristicas/index.md) | Catálogo por capacidad: locomoción, agarre y snap, UI y puntero, staging y carga, depuración, simulador de escritorio. | Para elegir el nodo adecuado y conocer su API. |
| [extension-cuerpo/](extension-cuerpo/index.md) | El módulo de cuerpo del jugador (`body/`): brazos con IK, cuerpo completo, dedos, agarre por forma y colisión del antebrazo. | Para todo lo que sea «brazos completos en lugar de manos». |
| [pruebas/](pruebas/index.md) | Banco de pruebas sin casco (`tests/`), medidas de rendimiento (`tests/bench/`), el maniquí de ejemplo y las licencias de los assets. | Para comprobar un cambio sin casco o añadir una prueba o un modelo de ejemplo. |
| [modificaciones/](modificaciones/index.md) | De dónde viene el código, parches hechos al núcleo, extensiones del proyecto consumidor y decisiones tomadas. | Antes de actualizar desde upstream o de parchear el núcleo. |
| [evolucion/](evolucion/index.md) | Backlog de necesidades, hoja de ruta y convenciones de documentación. | Para planificar trabajo nuevo o escribir documentación. |

## Glosario mínimo

- **Núcleo**: el código de GXDK tal como viene de upstream (la raíz de este repositorio).
- **Parche**: un cambio hecho dentro del núcleo. Hay que mantenerlo al fusionar con upstream.
- **Extensión**: código que hereda de clases de GXDK o se compone con ellas sin tocarlas (por ejemplo, la extensión de cuerpo de `body/`).
- **Proyecto consumidor**: un juego que usa el kit. Hoy, *the game*, en
  `C:\GODOT\Projects\the-game`. Allí GXDK está copiado en
  `addons/godot-xr-development-kit/` y la extensión, en `addons/gxdk_cuerpo_xr/`.
- **Decisión DEC-n**: entrada del registro de decisiones del proyecto consumidor
  (`Doc/decisiones.md`), resumidas en [modificaciones/decisiones.md](modificaciones/decisiones.md).
- **Decisión KIT-n**: decisión propia de este fork, en la misma página.
- **Skill**: procedimiento para modificar el kit, en `.claude/skills/` (lista en
  [CLAUDE.md](../CLAUDE.md#skills-del-proyecto-claudeskills)). Las de `skills/` son para usar el
  kit desde un juego ([skills para los juegos](evolucion/skills-para-juegos.md)).

## Estado

- 2026-11-28: primera versión. Documenta GXDK hasta `605459a` (GodotVR) y la extensión de cuerpo
  tal como está en el proyecto consumidor.
- 2026-11-28: fusionado `godotvr/main`; la base del fork es GodotVR `605459a`, al día con el
  canónico.
- 2026-11-28: traída la extensión de cuerpo a `body/` (KIT-03), con la API en inglés (KIT-04). El
  juego sigue con su copia; cómo pasar a la del kit, en
  [migración del juego](extension-cuerpo/migracion-del-juego.md).
- 2026-11-28: banco de pruebas sin casco en `tests/` (KIT-05), con un maniquí generado con Meshy;
  todo en `OK` sin casco ([pruebas](pruebas/index.md)).
- 2026-11-28: simulador de escritorio `GXDKDesktopSimulator` en `debug/` (KIT-07), a partir de
  `ModoSinCasco` del juego ([controles](caracteristicas/simulador-de-escritorio.md)).
- 2026-11-28: estudio con medidas de activar las físicas de los agarrables por zonas: no compensa
  con Jolt (KIT-09, [medidas](pruebas/medidas-fisica-por-zonas.md)).
- 2026-11-28: calibración de altura y brazos (`GXDKBodyCalibration`, `GXDKBodyMeasurements`) en
  `body/` (KIT-11), a partir de `ConfigManager.medir_cuerpo()` del juego
  ([calibración](extension-cuerpo/calibracion.md)).
- 2026-11-29: primera release, `1.0.0-dev3-advance.1` ([versiones](modificaciones/versiones.md)),
  y PR a GodotVR con P1, P2 y P6 ([#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136)).
