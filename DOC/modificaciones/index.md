# Modificaciones — índice

Qué hemos cambiado o añadido respecto al GXDK original, de dónde viene cada pieza y por qué.

| Fichero | Contenido | Léelo si… |
|---|---|---|
| [procedencia-y-remotos.md](procedencia-y-remotos.md) | GodotVR, BastiaanOlij, este fork, la copia del juego; remotos de git y cómo sincronizar. | Vas a actualizar desde upstream. |
| [parches-al-nucleo.md](parches-al-nucleo.md) | Cada cambio hecho **dentro** de GXDK, con su motivo y su estado. | Vas a tocar el núcleo o fusionar upstream. |
| [borradores-pr-upstream.md](borradores-pr-upstream.md) | Los PR a GodotVR: título, descripción, diff, cómo enviarlos y cuáles están abiertos (P1, P2 y P6 en GodotVR#136; nada más, KIT-20). | Vas a enviar un parche upstream. |
| [versiones.md](versiones.md) | Releases del fork: nombre (KIT-19), qué trae cada una y cómo publicarla. | Vas a publicar una versión. |
| [extensiones-del-proyecto.md](extensiones-del-proyecto.md) | Lo que el juego construyó encima de GXDK: el módulo de cuerpo y las clases propias (staging, locomoción, tiradores, modo sin casco). | Buscas qué se puede pasar al kit. |
| [decisiones.md](decisiones.md) | Resumen de las decisiones de diseño del juego (DEC-n) que afectan al kit y las propias del fork (KIT-n). | Necesitas el porqué de algo. |

## Resumen

- **Base:** GodotVR `605459a`, la misma que la copia del juego. El fork partió de BastiaanOlij
  `751d0d4` y fusionó `godotvr/main` el 2026-11-28.
- **3 parches funcionales** al núcleo en la copia del juego: suelo CSG en `GXDKRaycastBody` (P1),
  `null` en `GXDKUI2Din3D` (P2) y el logo de la pantalla de carga (P3). P1 y P2 están aplicados en
  este repo desde el 2026-11-28, P1 y P2 están propuestos en GodotVR#136; P3 no se trae.
- **2 parches propios** (2026-11-28) en `GXDKStaging`, sin enviar a GodotVR (KIT-20): logo y textos de la
  pantalla de carga desde fuera (P4, sustituye a P3) y carga siempre visible (P5, lo que hacía
  `StagingJuego`). **P6** (2026-11-29): `GXDK` quita la excepción de colisión de un cuerpo
  liberado, que dejaba un nulo en el jugador. Además, recursos
  re-guardados por Godot 4.7, sin cambio funcional.
- **1 extensión grande**: `gxdk_cuerpo_xr`, ya traída a `body/` (brazos con IK, cuerpo completo, dedos, agarre por
  forma, antebrazo).
- **5 clases del juego** que heredan de GXDK o lo componen y son candidatas a pasar al kit.
- **Action map ampliado:** `grip`, `primary`, `primary_click`, `trigger_touch`, `thumb_touch`.
