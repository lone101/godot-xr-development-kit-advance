# Skills de GXDK Advance para los juegos

Skills de Claude Code para **usar** el kit en un juego. Viajan con el addon en
`addons/godot-xr-development-kit/skills/`, y Godot no las importa (`.gdignore`). Las skills para
**modificar** el kit son otras: están en `.claude/skills/` del repositorio del kit.

| Skill | Úsala para… |
|---|---|
| [gxdk-jugador](gxdk-jugador/SKILL.md) | Arranque y escenas: `GXDKStaging`, stages, `load_scene`, pantalla de carga, jugador, acciones de entrada, Jolt y capas de física (`GXDKPhysicsLayers`). |
| [gxdk-agarre](gxdk-agarre/SKILL.md) | Objetos que se cogen (`GXDKPickup`, `GXDKGrabPoint`, panel «GXDK Grab Pose»), snap, asas, puertas, cajones y palancas (`GXDKHandle`); que los agarrables se duerman (KIT-09). |
| [gxdk-avatar](gxdk-avatar/SKILL.md) | Brazos o cuerpo completo (`body/`, `GXDKPlayerAvatar`): sentado, cabeza oculta, escala, dedos con mandos, agarre por forma y calibración. |
| [gxdk-locomocion](gxdk-locomocion/SKILL.md) | Andar con dos sticks (`GXDKWalkMovement`), un stick, teletransporte o un movimiento propio. |
| [gxdk-sin-casco](gxdk-sin-casco/SKILL.md) | Jugar y probar en el PC: simulador de escritorio y banco de pruebas del juego. |
| [gxdk-migrar](gxdk-migrar/SKILL.md) | Pasar un juego desde el GXDK original o desde `gxdk_cuerpo_xr`. |

Las rutas de las skills son desde la raíz del juego (`addons/godot-xr-development-kit/DOC/...`),
así que funcionan igual copiadas que enlazadas.

## Cómo importarlas en un juego

Claude Code solo carga las skills de `.claude/skills/<nombre>/SKILL.md` del proyecto (o de
`~/.claude/skills/`). **Si se quedan en `addons/`, no las ve.** En PowerShell, desde la raíz del
juego:

**Enlazarlas (recomendado: se actualizan con el kit).** Una junction de Windows por skill (no
necesita permisos de administrador):

```powershell
New-Item -ItemType Directory -Force .claude/skills | Out-Null
Get-ChildItem addons/godot-xr-development-kit/skills -Directory | ForEach-Object { New-Item -ItemType Junction -Path ".claude/skills/$($_.Name)" -Target $_.FullName -Force | Out-Null }
```

**Copiarlas** (se quedan fijas hasta que vuelvas a copiar):

```powershell
New-Item -ItemType Directory -Force .claude/skills | Out-Null
Copy-Item addons/godot-xr-development-kit/skills/gxdk-* .claude/skills/ -Recurse -Force
```

- **Junctions y git:** una junction es un enlace del disco local, no algo que git sepa guardar
  como enlace. Si las enlazas, añade `.claude/skills/gxdk-*` al `.gitignore` del juego, y vuelve a
  crear los enlaces después de clonar el juego en otro sitio o de `git submodule update` si el kit
  es un **submódulo**.
- **Comprobarlo:** en una sesión nueva de Claude Code en el juego, las skills `gxdk-*` aparecen en
  la lista de skills. Si no, mira que exista `.claude/skills/gxdk-jugador/SKILL.md`.
- Si el juego ya tiene una skill con el mismo nombre, enlaza la del kit con otro nombre de carpeta.

## Mantenerlas

Las mantiene el repositorio del kit: si cambia una API que citan, se actualizan en el mismo commit
([guía de documentación](../DOC/evolucion/skills-para-juegos.md)).
