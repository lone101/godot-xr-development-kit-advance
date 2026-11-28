---
name: gxdk-sincronizar-upstream
description: Traer a GXDK Advance los cambios nuevos de GodotVR/godot-xr-development-kit (el repositorio canónico) — fetch, revisar qué trae, fusionar en una rama, resolver conflictos con los parches del fork, comprobar y actualizar la documentación que el diff deja vieja. Usar para «actualiza desde upstream», «fusiona godotvr/main», la tarea P0 del backlog, o una revisión periódica.
---

# Sincronizar con upstream

La referencia es **`godotvr/main`**, no `upstream` (BastiaanOlij, que va por detrás). Remotos e
historial: [procedencia y remotos](../../../DOC/modificaciones/procedencia-y-remotos.md).

## 1. Ver qué trae

```powershell
git status --short
```
El árbol tiene que estar limpio; si no, para y pregunta.

```powershell
git fetch godotvr
```

```powershell
git log --oneline --no-merges main..godotvr/main
```

```powershell
git diff --stat main...godotvr/main
```

Si no hay commits nuevos, apúntalo en el historial (una línea con «sin cambios») y termina.

## 2. Fusionar en una rama

```powershell
git switch -c sync/godotvr-AAAA-MM-DD
```

```powershell
git merge --no-ff godotvr/main -m "Fusiona godotvr/main (<sha corto>)"
```

- Nunca hagas `rebase` de `main` sobre upstream ni `push --force`: `main` ya está publicado.
- **Conflictos:** solo deberían salir en los ficheros de
  [parches-al-nucleo.md](../../../DOC/modificaciones/parches-al-nucleo.md). En cada uno:
  - si upstream ya arregla lo mismo, quédate con upstream y marca el parche «absorbido por
    upstream en `<sha>`»;
  - si no, aplica el parche sobre el código nuevo, con la misma idea y el menor cambio posible;
  - si no está claro, para y enseña al usuario los dos lados.
- `DOC/`, `index.md`, `CLAUDE.md` y `.claude/` son solo nuestros y no deberían chocar nunca. Solo el
  `README.md` lleva una línea nuestra (el enlace a `index.md`): consérvala.

## 3. Revisar lo que cambió en la API

Para cada `.gd` del diff:

```powershell
git diff main...godotvr/main -- <fichero> | Select-String '^[+-](@export|signal |func [a-zA-Z]|enum |class_name)'
```

Compara con lo que dicen [características](../../../DOC/caracteristicas/index.md) y
[arquitectura](../../../DOC/arquitectura/index.md). Corrige en el mismo trabajo cada propiedad,
valor por defecto, señal o clase que haya cambiado. Si un cambio es demasiado grande para
verificarlo, deja en la página una nota fechada que diga qué parte no se ha revisado.

Busca también:
- acciones de OpenXR renombradas (ya pasó una vez, DEC-63): rompen en silencio los juegos;
- `plugin.cfg` (versión) y `VERSIONS.md`;
- `TODO` resueltos que estén en el backlog (P2): márcalos.

## 4. Comprobar

[gxdk-comprobar](../gxdk-comprobar/SKILL.md) completo, con Godot. Upstream trabaja con 4.6; si 4.7
re-guarda recursos al importar, eso pasa en el anfitrión temporal y no ensucia el repo.

## 5. Documentar y cerrar

- `procedencia-y-remotos.md`: fila nueva en el historial (fecha, `<sha anterior>` → `<sha nuevo>`,
  qué trae) y la tabla de repositorios al día. Quita los commits que ya no faltan.
- `index.md` de la raíz y `DOC/index.md`: el «Estado rápido» (base del fork, cuánto va por delante
  GodotVR).
- `parches-al-nucleo.md`: el estado de cada parche tocado.
- [Backlog](../../../DOC/evolucion/backlog.md): marca la tarea de sincronizar.
- Commit de la documentación en la misma rama, en español.

Después, **pregunta** antes de fusionar la rama en `main` y antes de hacer `push`. Si el juego tiene
que enterarse (acciones renombradas, API cambiada), díselo al usuario con la lista concreta.
