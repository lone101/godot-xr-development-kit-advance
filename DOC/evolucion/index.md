# Evolución — índice

Hacia dónde llevamos GXDK Advance y cómo trabajamos.

| Fichero | Contenido | Léelo si… |
|---|---|---|
| [backlog.md](backlog.md) | Necesidades identificadas, priorizadas, con su origen. | Planificas trabajo o empiezas una tarea nueva. |
| [guia-documentacion.md](guia-documentacion.md) | Convenciones para escribir y mantener `DOC/` pensando en una IA. | Vas a crear o cambiar documentación. |
| [skills-para-juegos.md](skills-para-juegos.md) | Las skills de Claude Code de `skills/` para los juegos que usan el kit: cuáles hay, cómo importarlas (junction o copia) y cómo mantenerlas (KIT-18). | Vas a usar el kit desde un juego con Claude Code, o cambias una API que citan. |

## Objetivo

Una versión del kit lista para **uso intensivo** en producción: con los parches y las extensiones
que salen de los juegos que la usan, documentada para que cada sesión de IA cargue solo lo que
necesita, y fácil de sincronizar con GodotVR.

## Principios

1. **Núcleo cerca de upstream.** Los cambios genéricos se proponen upstream; los demás se aíslan
   en módulos.
2. **Módulos propios separados del núcleo** (como la extensión de cuerpo en `body/`), que heredan o componen.
3. **Nada de un juego concreto** dentro del kit: ni rutas, ni modelos, ni marcas.
4. **Todo cambio queda documentado**: un parche en [parches-al-nucleo.md](../modificaciones/parches-al-nucleo.md),
   un módulo en su carpeta de `DOC/`, una decisión en el backlog o en
   [decisiones.md](../modificaciones/decisiones.md).
5. **Comprobable sin casco**, con pruebas reproducibles; lo que solo se ve en VR queda marcado como pendiente.
