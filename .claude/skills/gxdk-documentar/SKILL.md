---
name: gxdk-documentar
description: Escribir o actualizar la documentación de GXDK Advance en DOC/ (pensada para que una IA cargue solo lo que necesita) y registrar decisiones propias del kit (KIT-n) — dónde va cada cosa, el formato de cada fichero, los índices por carpeta y la comprobación de enlaces. Usar al cerrar cualquier tarea que cambie el kit, al crear una página o una carpeta en DOC/, cuando se decide algo entre varias opciones, o cuando se pide «documéntalo».
---

# Documentar

Las convenciones completas están en la
[guía de documentación](../../../DOC/evolucion/guia-documentacion.md). Aquí está el procedimiento.

## 1. Dónde va cada cosa

| Lo que ha cambiado | Fichero |
|---|---|
| API de una clase (export, señal, método, valor por defecto) | Su página en `DOC/caracteristicas/` y la lista de `class_name` de su `index.md` |
| Cómo encajan las piezas, el flujo o el orden por frame | La página de `DOC/arquitectura/` correspondiente (solo un resumen que enlaza a características) |
| Módulo de cuerpo (`body/`) | `DOC/extension-cuerpo/` (y los renombrados, en `migracion-del-juego.md`) |
| Un cambio dentro del núcleo | `DOC/modificaciones/parches-al-nucleo.md` (formato en [gxdk-cambiar-nucleo](../gxdk-cambiar-nucleo/SKILL.md)) |
| Fusión con upstream | `DOC/modificaciones/procedencia-y-remotos.md` |
| Algo que se trae del juego | `DOC/modificaciones/extensiones-del-proyecto.md` |
| Una elección entre opciones | `DOC/modificaciones/decisiones.md` (abajo) |
| Una tarea hecha o nueva | `DOC/evolucion/backlog.md` |
| Un módulo nuevo | Una carpeta nueva `DOC/<modulo>/` con `index.md`, enlazada desde `DOC/index.md` y desde la tabla del `index.md` de la raíz |

No dupliques: enlaza con la página que ya lo cuenta.

## 2. Formato

- Español de España, frases cortas. Rutas y nombres reales entre comillas invertidas
  (`GXDKPickup.pick_up_object()`, `grip_action = "grip"`).
- Cada página de tema empieza así (el comprobador lo exige):
  ```markdown
  # Título

  > **Cuándo leer:** situación concreta.
  > **Fuentes:** rutas de código y DEC/KIT en que se basa.
  ```
- Cada `index.md` es una tabla de **fichero · contenido · léelo si…**, sin más.
- Nombres de fichero en minúsculas, con guiones y sin tildes.
- **Comprueba contra el código** lo que escribas: `grep -nE "^@export|^signal |^func [a-zA-Z]|^enum "`
  sobre el `.gd`. Lo que no hayas comprobado, dilo. Lo que solo se ha probado sin casco va como
  **pendiente de validar en VR**.
- Las fechas siempre absolutas (AAAA-MM-DD), nunca «ayer» ni «la semana pasada».

## 3. Decisiones del kit (KIT-n)

Las `DEC-n` son del juego y su numeración es suya. Las decisiones de este fork van como **`KIT-n`**
en la sección «Decisiones propias del kit» de
[decisiones.md](../../../DOC/modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n):

1. Número: el siguiente al más alto. Para verlo:
   ```powershell
   Select-String -Path DOC/modificaciones/decisiones.md -Pattern 'KIT-\d+' -AllMatches | ForEach-Object { $_.Matches.Value } | Sort-Object { [int]($_ -replace 'KIT-') } | Select-Object -Last 1
   ```
2. Fila en la tabla: `| KIT-n | AAAA-MM-DD | Qué se decidió | Por qué; alternativas descartadas en una línea |`.
3. Si reemplaza otra, dilo («sustituye a KIT-m») y marca la vieja como sustituida, sin borrarla.
4. Si cierra un `[?]` del backlog, cámbialo a `[x]` y enlaza la KIT.

Si solo había una vía razonable, no es una decisión: no la registres.

## 4. Comprobar

```powershell
python .claude/skills/gxdk-documentar/comprobar_doc.py
```

Revisa `index.md`, `CLAUDE.md`, `DOC/**` y `.claude/skills/**`. Detecta enlaces relativos rotos,
anclas `#seccion` que no existen, páginas de `DOC/` que su `index.md` no enlaza y páginas sin
«Cuándo leer». Tiene que terminar en `0 fallos`.

## 5. Cerrar

1. Actualiza la fecha de «Estado» o de «Última revisión» si la página la tiene.
2. Marca la tarea en el backlog con fecha (`- [x] AAAA-MM-DD · …`).
3. Commit en español junto con el cambio de código que documenta, no en otro aparte, salvo que el
   usuario lo pida. No edites el `README.md` (solo lleva el enlace a `index.md`).
