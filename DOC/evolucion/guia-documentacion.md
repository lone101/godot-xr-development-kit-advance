# Guía de documentación

> **Cuándo leer:** vas a crear o cambiar algo en `DOC/`.

## Para quién escribimos

Para una IA que llega **sin contexto** a una sesión y debe cargar lo mínimo. Cada fichero responde
a una pregunta concreta y se puede leer solo.

## Estructura

- `index.md` en la raíz del repo → `DOC/index.md` → un `index.md` por carpeta → ficheros de tema.
- Cada `index.md` es una tabla con **fichero · contenido · léelo si…**. Nada más largo.
- Una carpeta por área: `arquitectura`, `caracteristicas`, `extension-cuerpo`, `modificaciones`,
  `evolucion`. Un módulo nuevo tiene su propia carpeta, con su `index.md`, y se enlaza desde
  `DOC/index.md`.
- Nombres de fichero en minúsculas, con guiones y sin tildes.

## Cabecera de cada fichero de tema

```markdown
# Título

> **Cuándo leer:** situación concreta.
> **Fuentes:** rutas de código (y decisiones) en las que se basa.
```

## Contenido

- Español de España, frases cortas y claras.
- **Comprobado contra el código.** Si algo no se ha verificado, dilo. Pon rutas y nombres reales
  (`clase.metodo()`, `propiedad`, valor por defecto).
- Tablas para propiedades y opciones; diagramas Mermaid para flujos.
- El **porqué** va con su decisión (DEC-n) y con las alternativas descartadas, en una línea.
- No dupliques: enlaza. La API detallada está en `caracteristicas/` o en la carpeta del módulo; la
  arquitectura solo la resume.
- Lo que solo se ha probado sin casco se marca como pendiente de validar en VR.

## Al cerrar una tarea

El procedimiento paso a paso está en la skill `gxdk-documentar`
([.claude/skills/gxdk-documentar](../../.claude/skills/gxdk-documentar/SKILL.md)), que incluye el
comprobador de enlaces `comprobar_doc.py`.

1. Actualiza el fichero afectado y la fecha si la tiene.
2. Si es un parche al núcleo, añádelo a `modificaciones/parches-al-nucleo.md`.
3. Si es una decisión, añádela a `modificaciones/decisiones.md` como `KIT-n`.
4. Marca la tarea en `evolucion/backlog.md`.
5. Si creas o quitas un fichero, actualiza el `index.md` de su carpeta.
