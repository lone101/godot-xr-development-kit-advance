# Procedencia y remotos

> **Cuándo leer:** antes de actualizar desde upstream o de comparar con la copia del juego.

## Repositorios

| Repositorio | Papel | Estado (2026-11-28) |
|---|---|---|
| `GodotVR/godot-xr-development-kit` | **Canónico** desde el 2026-09-21 (antes era de BastiaanOlij). | `main` en `605459a` («Fix runtime errors around physical bones»). Tag `1.0.0-dev3`. |
| `BastiaanOlij/godot-xr-development-kit` | Fork personal del mantenedor (ahora es él quien hace fork de GodotVR). | `main` en `751d0d4`, 4 commits por detrás de GodotVR. |
| `lone101/godot-xr-development-kit-advance` | **Este repositorio.** Fork del de BastiaanOlij. | `main` = `751d0d4` + esta documentación. |
| Copia en *the game* | `addons/godot-xr-development-kit/`, copiada a mano. `.gxdk-source-commit` = `605459a`. | GodotVR `605459a` + parches locales. |

Commits de GodotVR que faltan en la base del fork:

- `99652f8` Add snap point filtering on grouping
- `825288d` Add calls to snapped object and retrieval of captured object to snap zone
- `ea4030c` Fix required snap point group if we have no snap point
- `605459a` Fix runtime errors around physical bones

## Remotos del clon local

```
origin    https://github.com/lone101/godot-xr-development-kit-advance.git   (nuestro)
upstream  https://github.com/BastiaanOlij/godot-xr-development-kit.git     (padre del fork)
godotvr   https://github.com/GodotVR/godot-xr-development-kit.git          (canónico)
```

Se clona por HTTPS (la cuenta no tiene clave SSH registrada); Git Credential Manager guarda las
credenciales para hacer push.

## Sincronizar

La referencia para actualizar es **`godotvr/main`**, no `upstream`:

```powershell
git fetch godotvr
```

```powershell
git log --oneline main..godotvr/main
```

```powershell
git merge godotvr/main
```

Antes de fusionar, lee [parches-al-nucleo.md](parches-al-nucleo.md): cada parche puede chocar. Al
terminar, apunta la sincronización en el historial de abajo.

## Historial

| Fecha | De → a | Notas |
|---|---|---|
| 2026-11-28 | — → `751d0d4` (BastiaanOlij) | Creación del fork. Pendiente: fusionar `godotvr/main` (4 commits). |

Historial previo de la copia del juego (resumen de su `Doc/Context/XrDeveloperToolkit/index.md`):
`9027501` → `b29a1fa` (2026-09-21, cambio de nombres de acciones) → `ea4030c` (2026-10-04,
inercia completa, excepciones deducidas, filtros de snap) → `605459a` (2026-10-20, huesos físicos).
