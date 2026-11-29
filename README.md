# GXDK Advance

Fork de [Godot XR Development Kit](https://github.com/GodotVR/godot-xr-development-kit) para usarlo
de forma intensiva en producción (Meta Quest 3, Godot 4.7, renderer Mobile y Jolt). Está al día con
GodotVR `605459a`. La documentación del fork empieza en [index.md](index.md) → [DOC/](DOC/index.md),
y el texto original de GXDK sigue intacto [más abajo](#godot-xr-development-kit-gxdk).

## Cambios respecto al original

**Parches al núcleo** (detalle y borradores de PR a GodotVR en
[parches-al-nucleo.md](DOC/modificaciones/parches-al-nucleo.md)):

| Parche | Qué cambia |
|---|---|
| P1 | `GXDKRaycastBody` admite suelos CSG. |
| P2 | `GXDKUI2Din3D` no falla con un material nulo. |
| P4 | `GXDKStaging`: logo, splash, textos e icono de la pantalla de carga configurables. |
| P5 | `GXDKStaging`: opción de pantalla de carga siempre visible, con tiempo mínimo. |
| P6 | `GXDK` quita la excepción de colisión de un cuerpo liberado (antes daba un nulo en cada frame). |
| P7 | `GXDKPickup`: un `PhysicalBone3D` cogido gira con la mano. |
| P8 | `GXDKCollisionHand`: las poses de dedos entran en el sistema de overrides. |
| P9 | `plugin.gd` registra el panel «GXDK Grab Pose» del editor. |
| P10 | El CI ejecuta gdlint de verdad y solo falla con avisos nuevos respecto a GodotVR. |
| P11 | `GXDKUI2Din3D` no recalcula nada en cada frame con un `custom_material`. |
| P12 | `GXDK`: el temporizador de excepciones de colisión ya no se salta pares al borrar. |
| P13 | `plugin.gd` avisa en el editor si el proyecto no usa Jolt. |
| P14 | `GXDKGrabPoint` y `GXDKRigidBodyBehaviour` avisan si su `RigidBody3D` no se puede dormir. |

**Componentes nuevos** (API en inglés con prefijo `GXDK`, documentación en español):

| Dónde | Qué |
|---|---|
| `body/` | Cuerpo del jugador: brazos con IK de dos huesos, cuerpo completo (de pie, sentado o automático), dedos con los mandos (pulgar a medias por proximidad, índice con el gatillo, el resto con el agarre), agarre por forma, colisión del antebrazo, cabeza oculta sin escalar el hueso y sombra con cabeza, y calibración de altura y brazos (`GXDKBodyCalibration`). Viene de *the game*, generalizado ([extensión de cuerpo](DOC/extension-cuerpo/index.md)). |
| `components/handles/` | Asas, pomos y tiradores para puertas, cajones y palancas (`GXDKHandle`, `GXDKHandleJoint`). |
| `player/movement_providers/` | Locomoción a pie (`GXDKWalkMovement`). |
| `effects/vignette/` | Viñeta de confort al moverse o girar con locomoción artificial, sin conectarla a nada (`GXDKComfortVignette`). |
| `debug/` | Simulador de escritorio para jugar sin casco: cámara libre, mandos simulados, gatillos analógicos, toques capacitivos y capturas (`GXDKDesktopSimulator`, `GXDKFreeCamera`). Contador de cuerpos despiertos en los monitores del depurador, también en el Quest (`GXDKPhysicsMonitor`). |
| `editor/grab_pose/`, `hands/poses/` | Herramienta de agarre en el editor: con un clic se apoya la palma en el objeto, los dedos se cierran solos hasta tocarlo (`GXDKFingerPoseSolver`, `GXDKGrabSurface`) y se ajustan a mano. Se guarda en el `GXDKGrabPoint` ([herramienta de agarre](DOC/caracteristicas/herramienta-de-agarre.md)). |
| `misc/` | Convención de capas de física con constantes (`GXDKPhysicsLayers`). |
| `tests/` | Banco de pruebas sin casco (`comprobar.py --pruebas`) con un maniquí de ejemplo generado con Meshy, y medidas de rendimiento en `tests/bench/`. Godot no lo importa (`.gdignore`). |

**Versiones:** la primera release es `1.0.0-dev3-advance.1`, con el addon en un zip
([releases](https://github.com/lone101/godot-xr-development-kit-advance/releases),
[versiones](DOC/modificaciones/versiones.md)). Los arreglos P1, P2 y P6 están propuestos a GodotVR
en [#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136); no se envía nada más al original
(KIT-20): los fallos y las mejoras van en los
[issues del fork](https://github.com/lone101/godot-xr-development-kit-advance/issues).

**Decisiones** del fork, numeradas `KIT-n`, en [decisiones.md](DOC/modificaciones/decisiones.md).
Entre ellas está KIT-09: activar las físicas por zonas *no* ahorra con Jolt, así que no se hace.
Lo que solo se ha probado sin casco queda pendiente de validar en el Quest
([lista](DOC/modificaciones/decisiones.md#pendiente-de-validar-en-el-casco)).

**Para modificar el kit con IA:** [CLAUDE.md](CLAUDE.md) y las skills de `.claude/skills/`.

**Para usar el kit desde un juego con Claude Code:** skills `gxdk-*` en [skills/](skills/README.md)
(jugador y staging, agarre y asas, avatar, locomoción, sin casco y migración; KIT-18). Viajan con
el addon (`addons/godot-xr-development-kit/skills/`, que Godot no importa), pero Claude Code **no
las carga desde `addons/`**: hay que ponerlas en `.claude/skills/` del juego. Desde la raíz del
juego, en PowerShell, enlázalas con una junction por skill (se actualizan con el kit):

```powershell
New-Item -ItemType Directory -Force .claude/skills | Out-Null
Get-ChildItem addons/godot-xr-development-kit/skills -Directory | ForEach-Object { New-Item -ItemType Junction -Path ".claude/skills/$($_.Name)" -Target $_.FullName -Force | Out-Null }
```

o cópialas (`Copy-Item addons/godot-xr-development-kit/skills/gxdk-* .claude/skills/ -Recurse -Force`).
Con el kit como submódulo, o tras clonar el juego, vuelve a crear las junctions: git no las
guarda como enlaces (mejor ponerlas en el `.gitignore` del juego).

---

# Godot XR Development Kit (GXDK)

> [!IMPORTANT]
> This development kit is the spiritual successor to [Godot XR Tools](https://github.com/godotvr/godot-xr-tools).
> It does not have feature parity with XR Tools and likely won't until a few releases have been made.
> It also approaches a number of things structurally different from XR Tools.
>
> Check the demo branch for a demo showcasing current features.

This repository contains a number of support files and support scenes that can be used together with the various AR and VR interfaces for the Godot game engine.

![GitHub forks](https://img.shields.io/github/forks/GodotVR/godot-xr-development-kit?style=plastic)
![GitHub Repo stars](https://img.shields.io/github/stars/GodotVR/godot-xr-development-kit?style=plastic)
![GitHub contributors](https://img.shields.io/github/contributors/GodotVR/godot-xr-development-kit?style=plastic)
![GitHub](https://img.shields.io/github/license/GodotVR/godot-xr-development-kit?style=plastic)

## Versions

Official releases are tagged and can be found [here](https://github.com/GodotVR/godot-xr-development-kit/releases).

The following branches are in active development:

|  Branch  |  Description                  |  Godot version  |
|----------|-------------------------------|-----------------|
|  main    | Current development branch    |  Godot 4.6+     |
|  demo    | Demo project for GXDK         |  Godot 4.6+     |

> [!IMPORTANT]
> CI for release builds run through tags on the `demo` branch of this repository.
> CI on the `main` branch purely applies formatting checks.

## How to use

Documentation for this plugin will become available at a later date when the plugin is more complete.
For now check out [the demo branch](https://github.com/GodotVR/godot-xr-development-kit/tree/demo) in this repository.

## Installation

> [!Warning]
> At this point in time there are no stable releases of this plugin yet.
> Some of the information presented below only applies once a stable release is available.

### Godot Asset Store

Stable releases of this plugin can be found in the Godot Asset Store which is accessible from inside of the Godot IDE.
Simply search for `Godot XR Development Kit`, download the plugin and install it.

> [!Note]
> The store page is not live yet!

### GIT

If you use git for source control of your project, you can submodule Godot XR Development Kit. Godot XR Development Kit must be placed in a specific location.
Open a command prompt and in the root of your Godot project execute:

```
mkdir addons
cd addons
git submodule add https://github.com/GodotVR/godot-xr-development-kit
```

If you require a specific version of this plugin, cd into the `godot-xr-development-kit` folder and use `git checkout` to switch to the correct tag or commit.

### Downloading from Github

You can download a stable release from the releases page or use the download option in the `<> Code` dropdown menu on the main Github page.

Manually create the `addons/godot-xr-development-kit` folder in your project and unzip the contents of Godot XR Development Kit into that folder. 

### Enabling the plugin

Note that you can enable this plugin from within the project settings window after installing it.
While care is taken that the functionality within this plugin will work even when not enabled, enabling the plugin will activate various editor features.

## Upgrading to a new version of this plugin

When upgrading this plugin to a newer version, simply replace the contents of the `addons/godot-xr-development-kit` folder with the new version.
If you've submoduled the plugin, simply pull a new version by executing:
```
cd addons/godot-xr-development-kit
git pull origin main
```

> [!NOTE]
> It's best to do this when Godot is NOT running! 

## Demo

This repository contains a demo project that can be found in [the demo branch](https://github.com/GodotVR/godot-xr-development-kit/tree/demo).
A full project can be downloaded from the releases page.

To obtain the latest version we recommend using git from the command line, this will pull in submodules correctly:
```
git clone -b demo --recurse-submodules https://github.com/GodotVR/godot-xr-development-kit
```

## Licensing

Code in this repository is licensed under the MIT license.
Images are licensed under CC0 unless otherwise specified.

See `LICENSE` for the full license.

### Complying with the license

If you use Godot XR Development Kit in your project, this license must be accessible to your end users either by reproducing it in a credits/about screen or included as a distributed file.

## Contributing

We welcome meaningful contributions to this repository but do ask people to consider that we are a small team that may not be able to review your work in a timely manner.

Before contributing it is always appreciated to discuss changes first either by raising an issue or joining the XR channel on Godots official Discord server.

## About this repository

This repository is primarily maintained by:
- [Bastiaan Olij](https://github.com/BastiaanOlij/)
- [Malcolm Nixon](https://github.com/Malcolmnixon/)

For further contributors please see `CONTRIBUTORS.md`

> As a successor to the original Godot XR Tools, all original contributors are credited.
