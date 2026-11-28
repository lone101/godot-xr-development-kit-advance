# Extensión de cuerpo (`gxdk_cuerpo_xr`) — índice

Módulo que sustituye las manos sueltas de GXDK por **brazos completos con IK** o por **cuerpo
completo** de cualquier humanoide, sin editar GXDK. Conserva la física, el agarre, el puntero y las
señales de las manos de GXDK: el avatar solo cambia lo que se ve, y la mano física se adapta a él.

- **Código hoy:** `the-game/addons/gxdk_cuerpo_xr/` (9 scripts, unas 2.900 líneas,
  `jugador_xr.tscn` y 4 poses de dedos). **Aún no está en este repositorio.** Traerlo es la
  primera tarea del [backlog](../evolucion/backlog.md).
- **Decisiones de origen:** DEC-108 (diseño), DEC-143 (escala calibrada), DEC-149 (antebrazo),
  DEC-199, DEC-204 y DEC-206 (dedos y agarre), DEC-208 (piezas sobre el brazo) y DEC-213 (brazos
  sin calibración). Resumen en [decisiones.md](../modificaciones/decisiones.md).

| Fichero | Contenido | Léelo si… |
|---|---|---|
| [arquitectura.md](arquitectura.md) | Clases, árbol de `jugador_xr.tscn`, qué pasa en cada frame y por qué funciona sin tocar GXDK. | Primera vez con la extensión. |
| [cuerpo-jugador.md](cuerpo-jugador.md) | `CuerpoJugadorXR`: modos, montaje en una stage, escala, calibración, marcos públicos. | Pones el avatar en una escena o lo escalas. |
| [mano-colision.md](mano-colision.md) | `ManoColisionXR`: representación externa, marco de palma, formas del avatar, encajes, mano del mando. | Tocas la mano física o un agarre propio. |
| [brazos-ik.md](brazos-ik.md) | `ModificadorBrazosXR` (los 8 pasos) e `IKDosHuesos`. | Codos, hombros, muñecas o dedos del avatar salen mal. |
| [cuerpo-completo.md](cuerpo-completo.md) | `ModificadorCuerpoXR`: cabeza, tronco, piernas y pasos. | Tocas el modo de cuerpo completo. |
| [colision-antebrazo.md](colision-antebrazo.md) | `AntebrazoColisionXR`: la palanca cinemática sobre el codo. | El antebrazo atraviesa cosas o frena raro. |
| [dedos-y-agarre.md](dedos-y-agarre.md) | Dedos copiados de GXDK, `ModificadorMandoXR`, contacto, `PuntoAgarreXR`, asas y pomos. | Los dedos o el agarre no se ven naturales. |
| [modelos-y-huesos.md](modelos-y-huesos.md) | `PerfilHuesosXR`, requisitos de un modelo y cómo añadir uno nuevo. | Añades un avatar o falla la detección de huesos. |
| [piezas-sobre-el-brazo.md](piezas-sobre-el-brazo.md) | Montar armas o herramientas sobre antebrazo y mano: `guia_antebrazo`, `mano_cubierta`, grosor. | Haces un brazo-cañón, un guante o un brazal. |
| [pruebas-y-depuracion.md](pruebas-y-depuracion.md) | Pruebas sin casco, síntomas y causas. | Algo se ve mal y no sabes por qué. |
