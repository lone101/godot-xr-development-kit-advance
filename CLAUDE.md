# Instrucciones para agentes de IA

- Idioma: español de España («tú»). Documentación y mensajes de commit en español.
- Punto de entrada: [index.md](index.md). Elige **un área** y lee solo su `index.md`; desde ahí,
  solo los ficheros que la tarea necesite.
- La documentación propia vive en `DOC/` (con `.gdignore`, Godot no la importa). Del `README.md`
  solo es del fork la sección «GXDK Advance» de arriba, hasta la línea `---` (KIT-16). Mantenla al
  día con cada cambio visible y no toques el texto original de debajo: así las fusiones con
  upstream solo chocan, como mucho, en la cabecera.
- Antes de cambiar código del núcleo de GXDK, lee
  [DOC/modificaciones/parches-al-nucleo.md](DOC/modificaciones/parches-al-nucleo.md) y apunta
  cada parche nuevo allí.
- Al terminar una tarea, actualiza el documento afectado y su `index.md`. Las convenciones están
  en [DOC/evolucion/guia-documentacion.md](DOC/evolucion/guia-documentacion.md).

- `skills/` (con `.gdignore`) son skills para los **juegos** que usan el kit, no para modificarlo
  (KIT-18). Si cambias una API, un valor por defecto o una página de `DOC/` que citan, ponlas al
  día en el mismo commit ([skills para los juegos](DOC/evolucion/skills-para-juegos.md)).

## Skills del proyecto (`.claude/skills/`)

Antes de modificar el kit, carga la skill que corresponda; cada una enlaza la documentación que
necesita.

| Skill | Para |
|---|---|
| [gxdk-cambiar-nucleo](.claude/skills/gxdk-cambiar-nucleo/SKILL.md) | Tocar un fichero que viene de upstream: parche o extensión, convenciones, registro del parche y su issue en el fork (nada a GodotVR, KIT-20). |
| [gxdk-nuevo-componente](.claude/skills/gxdk-nuevo-componente/SKILL.md) | Crear una clase, escena o recurso nuevo, con su `.uid`, y probarlo sin casco. |
| [gxdk-portar-del-juego](.claude/skills/gxdk-portar-del-juego/SKILL.md) | Traer al kit una pieza de *the game* (`gxdk_cuerpo_xr`, staging, locomoción…). |
| [gxdk-sincronizar-upstream](.claude/skills/gxdk-sincronizar-upstream/SKILL.md) | Fusionar `godotvr/main` y poner al día parches y documentación. |
| [gxdk-comprobar](.claude/skills/gxdk-comprobar/SKILL.md) | Validar antes de hacer commit: cabeceras, LF, gdlint, carga en Godot y banco de pruebas sin casco (`comprobar.py --pruebas`). |
| [gxdk-documentar](.claude/skills/gxdk-documentar/SKILL.md) | Actualizar `DOC/`, registrar decisiones `KIT-n` y comprobar enlaces (`comprobar_doc.py`). |
