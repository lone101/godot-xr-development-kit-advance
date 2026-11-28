---
name: gxdk-cambiar-nucleo
description: Cambiar un fichero existente del núcleo de GXDK (cualquier .gd, .tscn o recurso que viene de upstream) en GXDK Advance — decidir si es un parche o una extensión, hacerlo con las convenciones del kit, apuntarlo en parches-al-nucleo.md y preparar su PR a GodotVR. Usar para arreglar un fallo de GXDK, aplicar los parches P1/P2 pendientes, añadir una propiedad o señal a una clase GXDK*, o cuando una tarea dice «toca el núcleo».
---

# Cambiar el núcleo

El núcleo es todo lo que viene de GodotVR (la raíz del repo, salvo `DOC/`, `index.md`,
`CLAUDE.md` y `.claude/`). Cada línea cambiada aquí hay que mantenerla en cada fusión con upstream,
así que **un parche es el último recurso**.

## 1. ¿Hace falta tocar el núcleo?

Lee antes [parches-al-nucleo.md](../../../DOC/modificaciones/parches-al-nucleo.md) y la página de
[arquitectura](../../../DOC/arquitectura/index.md) de la pieza. Después elige:

| Situación | Camino |
|---|---|
| Fallo genérico de GXDK (null, tipos, error en consola) | **Parche** mínimo + PR upstream. |
| Comportamiento nuevo que se puede añadir heredando (`extends GXDKCollisionHand`) o componiendo (hooks como `_xr_custom_pickup_handler`, overrides de destino) | **Extensión**: no es este skill, usa [gxdk-nuevo-componente](../gxdk-nuevo-componente/SKILL.md). |
| Hace falta un punto de extensión que no existe (una señal, un método virtual, una propiedad) | **Parche pequeño que abre el hueco** + la lógica en una extensión. Es el mejor candidato a PR. |
| Dato de un juego (logo, rutas, nombres) | **Nunca en el núcleo.** Hazlo configurable (P3 → P4). |

Si dudas entre parche y extensión, pregunta al usuario y apunta la respuesta en
[decisiones.md](../../../DOC/modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n).

## 2. Hacer el cambio

- Trabaja en una rama (`parche/<tema>`) salvo que el usuario diga otra cosa.
- **Mínimo y local:** no reformatees, no reordenes, no cambies nombres. Cada línea de más es un
  conflicto futuro.
- Convenciones del código de upstream (respétalas aunque no te gusten):
  - cabecera MIT de `misc/workflow_scripts/copyright_headers.py`, con el nombre del fichero;
  - `@tool` si la clase se ve en el editor, luego `class_name GXDK…` y `extends`;
  - tabuladores, tipos explícitos (`var x : float = 0.0`), `##` para la ayuda del inspector;
  - secciones con `#region Export variables`, `#region Signals`, `#region Public functions`,
    `#region Private variables` y `#region Private functions`;
  - comentarios y API **en inglés** (es el núcleo; el castellano va en `DOC/`);
  - `_get_configuration_warnings()` para avisar de un montaje incorrecto en vez de fallar en juego;
  - rutas `res://addons/godot-xr-development-kit/...`: no las cambies mientras la identidad del
    plugin siga por decidir ([backlog](../../../DOC/evolucion/backlog.md)).
- No edites a mano UIDs ni `.import`. Los recursos binarios (`.material`, `.shape`, `.res`) solo
  cambian si es imprescindible, guardándolos desde Godot 4.6 (la versión de upstream). Si Godot 4.7
  los re-guarda sin cambio funcional, **descarta** ese cambio.
- Si añades `@export`, `signal` o `func` públicos, deja los valores por defecto como estaban: las
  escenas de los juegos ya guardadas dependen de ellos.

## 3. Comprobar

Pasa [gxdk-comprobar](../gxdk-comprobar/SKILL.md). Si el fallo se ve en ejecución, reprodúcelo antes
y después con una escena de prueba mínima en el proyecto anfitrión, y anota cómo se reprodujo.

## 4. Apuntarlo

Añade la entrada a `parches-al-nucleo.md` con el siguiente número libre (`P4`, `P5`…) y este
formato:

```markdown
## Pn · `ClaseGXDK`: qué cambia, en cuatro palabras

- **Fichero:** `ruta/del/fichero.gd`, en `funcion()`.
- **Cambio:** antes → después, en una o dos líneas.
- **Motivo:** el fallo o la necesidad real, con el mensaje de error si lo hay.
- **Origen:** commit de este repo (o del juego) y fecha.
- **Estado en este repo:** aplicado (AAAA-MM-DD).
- **Upstream:** candidato a PR / PR #n abierto / aceptado en `<sha>` / no procede (por qué).
```

Al aplicar un parche que ya figuraba como «no aplicado» (P1, P2), cambia su estado y marca la tarea
en el [backlog](../../../DOC/evolucion/backlog.md). Si cambia una API documentada, actualiza su
página de `DOC/caracteristicas/` (skill [gxdk-documentar](../gxdk-documentar/SKILL.md)).

## 5. PR a GodotVR (si procede)

Prepáralo, pero **no lo abras sin permiso del usuario** (es público):
- una rama limpia desde `godotvr/main` con **solo** el cambio, sin `DOC/` ni nada del fork;
- mensaje y descripción en inglés, con el error y cómo reproducirlo;
- `git push origin <rama>` y `gh pr create --repo GodotVR/godot-xr-development-kit`, cuando el
  usuario lo apruebe;
- apunta el número del PR en el parche.

Commit en este repo: en español, con el parche nombrado (`Parche P4: …`).
