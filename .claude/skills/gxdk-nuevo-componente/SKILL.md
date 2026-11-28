---
name: gxdk-nuevo-componente
description: Añadir una clase, nodo, escena o recurso nuevo a GXDK Advance (un componente, un proveedor de movimiento, un decorador de agarre, una opción de staging, un módulo) sin parchear el núcleo — dónde ponerlo, cómo nombrarlo, cómo extender las clases GXDK*, cómo generar su .uid y cómo probarlo sin casco. Usar al crear cualquier .gd o .tscn nuevo en el kit o al implementar una tarea P1/P2 del backlog.
---

# Añadir un componente nuevo

Un fichero nuevo no choca con upstream: es la forma preferida de evolucionar el kit. Si lo que
necesitas exige cambiar un fichero existente, empieza por
[gxdk-cambiar-nucleo](../gxdk-cambiar-nucleo/SKILL.md) para abrir el hueco y vuelve aquí.

## 1. Antes de escribir

1. Busca en [características](../../../DOC/caracteristicas/index.md) si ya hay un nodo que lo haga
   (o casi), y en [extensiones del proyecto](../../../DOC/modificaciones/extensiones-del-proyecto.md)
   si el juego ya lo resolvió. Si es así, usa [gxdk-portar-del-juego](../gxdk-portar-del-juego/SKILL.md).
2. Lee la página de [arquitectura](../../../DOC/arquitectura/index.md) de la pieza que vas a
   extender: los scripts de GXDK buscan ancestros y hermanos por tipo (`GXDKCollisionHand`,
   `XROrigin3D`, `GXDKLocomotionHandler`, `CharacterBody3D`).
3. **Dónde va y en qué idioma.** La extensión de cuerpo ya lo tiene decidido: carpeta `body/`
   (KIT-03) y API en inglés con prefijo `GXDK` (KIT-04). Para otro código propio del fork, mira en
   [decisiones.md](../../../DOC/modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n) si
   hay una `KIT-n` que lo cierre; si no, **pregunta al usuario antes de crear ficheros** y registra
   la respuesta. Mientras no se decida, lo que pueda acabar upstream va en las carpetas del núcleo,
   en inglés y con prefijo `GXDK`.

## 2. Escribirlo

- **Nombre:** fichero `gxdk_<cosa>.gd` en minúsculas y `class_name GXDK<Cosa>`, en la carpeta de su
  capacidad (`player/movement_providers/`, `components/decorators/`, `staging/`, `hands/`…).
- **Cabecera MIT:** créala con `python misc/workflow_scripts/copyright_headers.py <fichero>`
  después de escribir el fichero (rellena el nombre).
- **Forma de la clase:** copia la de un hermano real, por ejemplo
  `components/decorators/gxdk_grab_point.gd`:
  - `@tool` si se ve o se configura en el editor;
  - `##` de ayuda en la clase y en cada `@export`;
  - `#region` en el orden del núcleo;
  - `_get_configuration_warnings()` si depende de un padre o de un hermano;
  - `update_configuration_warnings()` en los setters que lo afecten.
- **Extender, no copiar:** hereda de la clase GXDK más cercana (`extends GXDKMovementProvider`,
  `extends GXDKGrabPoint`) y usa sus hooks (`_xr_custom_pickup_handler`, overrides de destino de
  `GXDKCollisionHand`, `GXDK.add_collision_exception()`…). Llama a `super()` en los métodos que
  sobrescribas.
- **Nada de un juego:** sin rutas `res://` fuera del kit, sin autoloads del juego (`ConfigManager`),
  sin nombres de personajes ni marcas. Lo que cambie por juego va en `@export`.
- **Escenas `.tscn`:** créalas desde Godot (o con el MCP `godot-ai`) mejor que a mano. Si es a mano:
  `ext_resource` con `uid` y `path` reales y nodos con `owner` correcto. No crees en `_ready()` la
  geometría que debería verse en el editor.
- **Capas de física:** usa las que documenta [física y utilidades](../../../DOC/arquitectura/fisica-y-utilidades.md);
  si necesitas una nueva, apúntala allí.
- **Plugin:** si añade un gizmo, un tipo personalizado o un autoload, regístralo en `plugin.gd`
  (`_enter_tree` / `_exit_tree`), como `snap_zone_gizmo`.

## 3. UID

Cada `.gd`, `.gdshader` y recurso nuevo lleva su `.uid` al lado, versionado. Genéralo con:

```powershell
python .claude/skills/gxdk-comprobar/comprobar.py --copiar-uid --salida "<scratchpad>/comprobar"
```

## Probarlo

1. Pasa [gxdk-comprobar](../gxdk-comprobar/SKILL.md). Deja montado el anfitrión en
   `<salida>/anfitrion/`.
2. Crea ahí, **fuera del repo**, `pruebas/prueba_<cosa>.tscn` con su script. El script monta lo
   mínimo, mueve los nodos que harían de mandos (con OpenXR apagado no hay tracking: fija a mano el
   `global_transform` de los `XRController3D`), comprueba el resultado e imprime `OK` o
   `FALLO <motivo>`. Termina con `get_tree().quit(0 o 1)`.
3. Ejecútalo:
   ```powershell
   & "C:/GODOT/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe" --headless --path "<salida>/anfitrion" res://pruebas/prueba_<cosa>.tscn
   ```
   Para capturas, quita `--headless` y guarda `get_viewport().get_texture().get_image()` tras
   `await RenderingServer.frame_post_draw`. Enseña las capturas al usuario.
4. Si la prueba merece quedarse, llévala al [banco de pruebas](../../../DOC/pruebas/banco-de-pruebas.md#añadir-una-prueba)
   (`tests/test_<cosa>.tscn`, con `OK`/`FALLO`) y pásala con `comprobar.py --pruebas`.
5. Lo que solo se puede ver con el casco queda **pendiente de validar en VR**: dilo.

## 4. Documentarlo

Usa [gxdk-documentar](../gxdk-documentar/SKILL.md): añade la clase a la página de su capacidad en
`DOC/caracteristicas/` (propiedades, señales y métodos con sus valores por defecto reales) y a la
lista de `class_name` de [caracteristicas/index.md](../../../DOC/caracteristicas/index.md), y marca
la tarea en el backlog.
