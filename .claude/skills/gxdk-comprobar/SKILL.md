---
name: gxdk-comprobar
description: Comprobar un cambio en GXDK Advance antes de dar la tarea por hecha o de hacer commit — cabeceras MIT, finales de línea LF, gdlint, y carga real del kit en Godot 4 dentro de un proyecto anfitrión temporal (errores de parseo, recursos rotos, .uid que faltan). Usar tras tocar cualquier .gd, .tscn, .tres o recurso del kit, al crear scripts nuevos (para generar su .uid), tras fusionar upstream, o cuando el CI «Static checks» falla.
---

# Comprobar el kit

Este repositorio **no es un proyecto de Godot**: es el contenido de
`addons/godot-xr-development-kit/`. Para cargarlo hace falta un proyecto anfitrión, y el script
lo monta en una carpeta temporal, sin tocar el repo ni el juego.

## Lanzarlo

```powershell
python .claude/skills/gxdk-comprobar/comprobar.py --salida "<scratchpad>/comprobar"
```

| Opción | Para qué |
|---|---|
| `--salida DIR` | Carpeta de trabajo (se borra al empezar). Usa el scratchpad, nunca el repo. |
| `--copiar-uid` | Copia al repo los `.uid` que Godot genere para scripts y recursos **nuevos**. |
| `--sin-godot` | Solo cabeceras, LF y gdlint (segundos en vez de ~1 min). |
| `--pruebas [PATRON]` | Además, ejecuta el [banco de pruebas](../../../DOC/pruebas/banco-de-pruebas.md) sin casco (`tests/test_*.tscn`, o las que contengan `PATRON`). Unos 10 min con todas. |
| `--godot RUTA` | Ejecutable de consola de Godot. Por defecto busca `GODOT` y `C:/GODOT/Godot_v4*/*_console.exe` (hoy 4.7.2). |

Qué hace, en orden:
1. **Cabeceras:** pasa `misc/workflow_scripts/copyright_headers.py` sobre una copia y avisa de los
   `.gd` cuya cabecera cambiaría. Se arreglan pasando ese mismo script sobre el fichero del repo.
2. **LF:** `.gitattributes` exige LF en `.gd`, `.tscn`, `.tres`, `.uid`… Un CRLF rompe GDScript
   (`reload failed (43)`).
3. **gdlint** sobre lo cambiado respecto a `origin/main`, como el CI: con
   `misc/workflow_scripts/gdlint_changed.py`, que solo falla si un fichero tiene más avisos que en
   `godotvr/main` (los heredados de upstream no cuentan, P10). Si no está:
   `python -m pip install --user "gdtoolkit==4.*"` (pide permiso antes de instalar).
4. **Godot:** copia el kit a `<salida>/anfitrion/addons/godot-xr-development-kit/` con el plugin
   activado y OpenXR apagado. Ejecuta `--import` **dos veces**, porque la primera da errores falsos
   de UID mientras se llena la caché. Después, `cargar_todo.gd` carga todos los `.gd`, `.tscn`,
   `.tres`, `.material` y `.gdshader` (salta las carpetas con `.gdignore`). El log completo queda
   en `<salida>/godot_import.log`.
5. **Pruebas** (con `--pruebas`): copia `tests/` a `res://tests/` del anfitrión (sin su
   `.gdignore`, KIT-05) y ejecuta cada escena con `--headless --xr-mode off`. Una prueba falla si
   no sale con 0, si no imprime `OK <nombre>` o si hay un `SCRIPT ERROR`; el log de cada una queda
   en `<salida>/<escena>.tscn.log`. Los `ERROR: GXDK: Couldn't locate head tracker!` son normales
   sin casco. Después, cada `tests/editor/<nombre>/` (un plugin de prueba) se activa en el
   anfitrión y se abre el editor sin ventana; el plugin imprime `OK` o `FALLO` y lo cierra (log en
   `<salida>/editor_<nombre>.log`, ver [pruebas en el editor](../../../DOC/pruebas/banco-de-pruebas.md#pruebas-en-el-editor)).

Salida `== Resultado: todo OK` → código 0. Cualquier `FALLO` → código 1.

## Cómo leer los fallos

- `SCRIPT ERROR: Parse Error` y `script no válido <ruta>`: error de sintaxis o de tipos. Arréglalo y
  vuelve a pasarlo.
- `FALTA UID: x.gd.uid`: el script es nuevo. Vuelve a lanzar con `--copiar-uid` y versiona el
  `.uid` junto al script. **Nunca inventes un UID a mano.**
- `invalid UID … using text path instead`: una referencia con un UID que ya no existe. Corrige el
  `uid=` del `ext_resource` con el de su `.uid` o `.import`.
- `res://addons/godot-xr-tools2/...` u otra ruta vieja: resto de XR Tools 2. Repáralo en el recurso.

## Lo que no cubre

- **Comportamiento.** Que todo cargue no prueba que funcione. Para eso, `--pruebas` (lo que cubre
  el banco de pruebas: hoy `body/` y las manos), una escena de prueba en el anfitrión (ver
  [gxdk-nuevo-componente](../gxdk-nuevo-componente/SKILL.md#probarlo)) o el juego.
- **El juego.** Probar el fork dentro de *the game* implica sustituir su
  `addons/godot-xr-development-kit/`, y el juego tiene la regla de no editarlo (DEC-02/203).
  Hazlo solo si el usuario lo pide, en una rama o worktree del juego, y nunca en su `main`.
- **VR.** Lo que solo se ve con el casco queda pendiente: dilo en el resumen y en la documentación.

## Al terminar

Di qué pasos pasaron y cuáles no se pudieron ejecutar (por ejemplo, gdlint sin instalar). No
digas «comprobado» si solo pasó `--sin-godot`.
