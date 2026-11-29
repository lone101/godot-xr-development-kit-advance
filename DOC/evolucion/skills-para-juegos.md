# Skills para los juegos (`skills/`)

> **Cuándo leer:** vas a importar en un juego las skills de Claude Code del kit, o a crear o
> mantener una skill de `skills/` tras cambiar una API.
> **Fuentes:** `skills/README.md`, `skills/*/SKILL.md`, `.claude/skills/gxdk-documentar/comprobar_doc.py`;
> KIT-18. Revisado el 2026-11-29.

## Qué son y en qué se diferencian

| Carpeta | Para quién | Para qué |
|---|---|---|
| `skills/` | Sesiones de Claude Code en un **juego** que usa el kit | **Usar** el kit: montar el jugador, agarrables, avatar, locomoción, probar sin casco, migrar. |
| `.claude/skills/` | Sesiones en **este repositorio** | **Modificar** el kit: parches, componentes, upstream, comprobar, documentar ([CLAUDE.md](../../CLAUDE.md)). |

`skills/` va dentro del addon, así que en un juego queda en
`addons/godot-xr-development-kit/skills/`. Tiene `.gdignore`, de modo que Godot no la importa y
no aparece en el sistema de ficheros del editor.

## Las skills

| Skill | Cubre |
|---|---|
| `gxdk-jugador` | `GXDKStaging`, `GXDKStageBase`, `load_scene`, pantalla de carga (P4 y P5), jugador, acciones de entrada, Jolt y `GXDKPhysicsLayers`. |
| `gxdk-agarre` | `GXDKPickup`, `GXDKGrabPoint`, panel «GXDK Grab Pose», `GXDKFingerPoseSolver`, `GXDKHandle` y `GXDKHandleJoint`, dormir los cuerpos (KIT-09). |
| `gxdk-avatar` | `body/`: `GXDKPlayerAvatar`, sentado, cabeza oculta, escala, dedos con mandos, `GXDKShapeGrabPoint` y calibración. |
| `gxdk-locomocion` | `GXDKWalkMovement`, `GXDKDirectMovement`, `GXDKTeleport` y proveedores propios. |
| `gxdk-sin-casco` | `GXDKDesktopSimulator` y cómo hacer el banco de pruebas del juego. |
| `gxdk-migrar` | Del GXDK original (parches P1-P9) y de `gxdk_cuerpo_xr` (tabla de renombrados). |

Cada una es corta: pasos, la API que de verdad se usa y los errores habituales. Para el detalle
apunta a `DOC/`. Las rutas van **desde la raíz del juego** (`addons/godot-xr-development-kit/DOC/...`,
abreviado `<kit>/...`) y no como enlaces relativos. Así funcionan igual copiadas que enlazadas,
porque Claude interpreta un enlace relativo desde donde lee el fichero
(`.claude/skills/<nombre>/`), no desde el addon.

## Importarlas en un juego

Claude Code solo carga `.claude/skills/<nombre>/SKILL.md` del proyecto (o de `~/.claude/skills/`).
Dentro de `addons/` no las ve. Las dos formas, con los comandos de PowerShell, están en
[skills/README.md](../../skills/README.md#cómo-importarlas-en-un-juego):

- **Junction** por skill desde `.claude/skills/<nombre>` a `addons/godot-xr-development-kit/skills/<nombre>`
  (`New-Item -ItemType Junction`). Se actualizan con el kit. No hace falta ser administrador. Hay
  que volver a crearlas tras clonar el juego o actualizar el submódulo, y conviene ignorarlas en el
  `.gitignore` del juego.
- **Copia** (`Copy-Item`). Se quedan fijas hasta la siguiente copia.

Comprobado el 2026-11-29: una copia del kit en `addons/` de un proyecto temporal, con las seis
skills enlazadas por junction en su `.claude/skills/`, se leen por el enlace con su frontmatter, y
`comprobar.py` importa el kit con `skills/` sin errores. Que una sesión de Claude Code en un juego
real las liste es lo único que falta ver.

## Mantenerlas

- Si cambias una API, un valor por defecto o una página de `DOC/` que cita una skill de `skills/`,
  actualiza la skill en el mismo commit.
- `comprobar_doc.py` revisa que cada `skills/*/SKILL.md` tenga `name` (igual a su carpeta) y
  `description`, y que existan las rutas del kit que cita, con sus anclas.
- Una skill nueva: carpeta `skills/gxdk-<tarea>/SKILL.md`, frontmatter con `name` y una
  `description` con disparadores claros (qué hace y cuándo usarla), y una fila en
  `skills/README.md` y en la tabla de arriba.
