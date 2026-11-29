# Versiones del fork

> **Cuándo leer:** vas a publicar una release de GXDK Advance o quieres saber qué trae cada una.
> **Fuentes:** etiquetas de git, [releases de GitHub](https://github.com/lone101/godot-xr-development-kit-advance/releases),
> KIT-19 en [decisiones.md](decisiones.md).

## Nombre

`<versión de upstream>-advance.<n>` (KIT-19): la última etiqueta de GodotVR sobre la que va el fork
y un contador propio que vuelve a 1 cuando cambia la de upstream. Ejemplo: `1.0.0-dev3-advance.1`.
Es pre-release mientras upstream lo sea. `plugin.cfg` no se toca (es del núcleo y sigue diciendo
`1.0.0`).

## Publicadas

| Etiqueta | Fecha | Base upstream | Qué trae |
|---|---|---|---|
| `1.0.0-dev3-advance.1` | 2026-11-29 | GodotVR `605459a` (después de `1.0.0-dev3`) | Primera release: parches P1, P2 y P4–P9, `body/`, asas, locomoción a pie, simulador de escritorio, capas de física, herramienta de agarre del editor, banco `tests/` y skills para juegos (KIT-01 a KIT-18). Sin validar en el casco. |

## Cómo publicar una

1. `main` limpio y al día con `origin/main`; `comprobar.py --pruebas` y `comprobar_doc.py` sin
   fallos (skills `gxdk-comprobar` y `gxdk-documentar`).
2. Añade la fila de arriba y apunta en la sección «GXDK Advance» del `README.md` la versión.
   Commit y push.
3. Etiqueta anotada sobre ese commit y súbela:

   ```powershell
   git tag -a <etiqueta> -m "GXDK Advance <etiqueta>"
   git push origin <etiqueta>
   ```

4. El zip del addon, ya con la ruta de Godot (sin `.claude/`, `.github/` ni `CLAUDE.md`, que son
   para mantener el kit):

   ```powershell
   git archive --format=zip --prefix=addons/godot-xr-development-kit/ -o "$env:TEMP\gxdk-advance-<etiqueta>.zip" <etiqueta> -- . ':!.claude' ':!.github' ':!CLAUDE.md' ':!.pre-commit-config.yaml'
   ```

5. La release, con las notas en español (cambios frente a upstream y lo pendiente de validar):

   ```powershell
   gh release create <etiqueta> "$env:TEMP\gxdk-advance-<etiqueta>.zip" --repo lone101/godot-xr-development-kit-advance --prerelease --title "GXDK Advance <etiqueta>" --notes-file <notas.md>
   ```

Ojo: `gh` sin `--repo` apunta a BastiaanOlij (el padre del fork en GitHub), no a este repo.
