---
name: gxdk-portar-del-juego
description: Llevar a GXDK Advance una pieza que el juego the game construyó sobre GXDK — el módulo gxdk_cuerpo_xr (brazos con IK, cuerpo completo), StagingJuego, LocomocionPie, TiradorAgarrable, ModoSinCasco, la calibración o las escenas de prueba — quitándole todo lo del juego y sin romper al juego. Usar para las tareas P1 y P2 del backlog o cuando el usuario diga «trae X del juego al kit».
---

# Portar una pieza del juego al kit

El juego está en `C:\GODOT\Projects\the-game` y es **solo de lectura** desde aquí: no
lo cambies sin que el usuario lo pida. Inventario y prioridades:
[extensiones del proyecto](../../../DOC/modificaciones/extensiones-del-proyecto.md) y
[backlog](../../../DOC/evolucion/backlog.md).

## 1. Decisiones previas

Comprueba en [decisiones.md](../../../DOC/modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)
si ya hay una `KIT-n` para:
- **la ubicación** del código propio: carpeta hermana con su `plugin.cfg`, segundo addon en el
  repo, u otro repositorio;
- **el idioma de la API:** dejarla en español, traducirla, o traducirla con alias en español.

Si no la hay, **pregunta al usuario** (AskUserQuestion, con las opciones del backlog) antes de
copiar nada, y registra la respuesta con [gxdk-documentar](../gxdk-documentar/SKILL.md). Con
`gxdk_cuerpo_xr` (unas 2.900 líneas) el idioma cambia mucho el trabajo: no lo decidas tú.

## 2. Leer la pieza entera

- El código fuente del juego, no solo su documentación. En `gxdk_cuerpo_xr`, las 9 clases de
  `addons/gxdk_cuerpo_xr/`, `poses/*.tres` y `jugador_xr.tscn`.
- Su documentación aquí: [extensión de cuerpo](../../../DOC/extension-cuerpo/index.md) o la fila
  del inventario.
- Sus dependencias del juego. Búscalas con:
  ```powershell
  Select-String -Path <ficheros> -Pattern 'res://(?!addons/(godot-xr-development-kit|gxdk_cuerpo_xr))|ConfigManager|TrajeEspacial|ModoSinCasco|/root/'
  ```

## 3. Generalizar

| En el juego | En el kit |
|---|---|
| Ruta `res://assets/...`, modelo de un personaje | `@export` vacío, o un recurso de ejemplo libre de derechos |
| Autoload del juego (`ConfigManager.largo_brazo_calibrado`) | `@export` o señal; el juego lo rellena |
| Clase del juego (`TrajeEspacial`) | Señal o método virtual que el juego conecta |
| Valor ajustado para Mari o para el Quest 3 | Valor por defecto razonable y documentado |
| Rutas `res://addons/gxdk_cuerpo_xr/` | La ruta nueva que fije la decisión de ubicación |

- Mantén la herencia y la composición: si el juego hereda de `GXDKCollisionHand`, el kit también.
  Si la pieza llegó a sobrescribir algo de upstream (`StagingJuego.load_scene()`), valora abrir un
  hueco en el núcleo ([gxdk-cambiar-nucleo](../gxdk-cambiar-nucleo/SKILL.md)) en vez de copiar el
  método.
- Copia también el **porqué**: las DEC del juego que justifican cada decisión van en la página del
  módulo, resumidas.
- Lleva el historial a `git log` con un commit por pieza, en español, citando el commit de origen
  del juego.

## 4. Convenciones y comprobación

Las de [gxdk-nuevo-componente](../gxdk-nuevo-componente/SKILL.md): cabecera MIT, `class_name`,
`.uid` generados con `--copiar-uid`, sin geometría creada en `_ready()` salvo lo que ya era así en el
juego (el modelo del cuerpo, documentado). Después, [gxdk-comprobar](../gxdk-comprobar/SKILL.md) con
`--pruebas`: el [banco de pruebas](../../../DOC/pruebas/banco-de-pruebas.md) ya repite
`poc/cuerpo_xr` y `poc/colision_manos` con el maniquí de ejemplo; si la pieza trae su propia prueba,
añádela allí. **Nunca uses los modelos de Mari, Tani o Chio** ni otros assets del juego: los de
ejemplo se generan ([modelos y licencias](../../../DOC/pruebas/modelos-y-licencias.md)).

Lo que salió al traer `gxdk_cuerpo_xr` (2026-11-28):
- **UID nuevos, nunca los del juego:** no copies sus `.uid` ni el `uid=` de sus `.tscn`/`.tres`;
  si el juego llega a cargar las dos copias, chocarían. Quita el `uid=` de la cabecera y deja que
  Godot lo ponga al guardar.
- **`.tres` y `.tscn` con UID:** solo se los pone el editor. Con `--script` no hay UID y una escena
  heredada sale aplanada. Usa un `EditorPlugin` temporal en el anfitrión, lanzado con
  `--headless --editor`: `EditorInterface.open_scene_from_path(prefab, true)` (nueva escena
  heredada), cambia nodos y `EditorInterface.save_scene_as(ruta)`; después copia el fichero al repo.
- **`set_script()` en un nodo ya creado pierde sus variables de script** (la mano derecha quedaba
  con `hand = 0`). Guarda antes las propiedades con `PROPERTY_USAGE_SCRIPT_VARIABLE` y vuelve a
  ponerlas.
- gdlint pide el orden de definiciones de gdtoolkit (señales, enums, constantes, `@export`,
  variables públicas, privadas) y líneas de 100 columnas como mucho.

## 5. No romper al juego

El juego sigue con su copia hasta que se decida cómo consume el kit (submódulo o copia, backlog
P0). No cambies sus rutas ni su copia. Apunta en la página del módulo qué tendría que cambiar el
juego para pasar a la versión del kit: rutas, nombres de clase y propiedades renombradas.

## 6. Documentar

- Página del módulo actualizada (en `gxdk_cuerpo_xr`, `DOC/extension-cuerpo/`): quita «todavía no
  está en este repositorio» y pon las rutas nuevas.
- `extensiones-del-proyecto.md`: la fila pasa a «portado (AAAA-MM-DD)».
- Backlog: marca la tarea.
- Lo que el juego solo probó sin casco sigue **pendiente de validar en VR**.
