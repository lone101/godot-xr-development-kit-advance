# Arquitectura — índice

Cómo está montado GXDK por dentro y cómo encaja con la extensión de cuerpo y con un proyecto
consumidor. Lee solo el fichero que necesites.

| Fichero | Contenido | Léelo si… |
|---|---|---|
| [vision-general.md](vision-general.md) | Las cuatro capas (núcleo, parches, extensión, juego), reglas de dependencia y mapa de carpetas. | Es tu primera sesión en el repo o vas a decidir dónde va un cambio. |
| [ciclo-de-vida.md](ciclo-de-vida.md) | Arranque de OpenXR, `GXDKStaging`, carga de stages, hooks de `GXDKStageBase`. | Tocas el arranque, las transiciones o la pantalla de carga. |
| [rig-jugador.md](rig-jugador.md) | Árbol del prefab `GXDKCharacterBody3D`, locomoción, cuerpo físico, altura de ojos. | Tocas el jugador, su movimiento o su colisión con el mundo. |
| [manos-e-interaccion.md](manos-e-interaccion.md) | `GXDKCollisionHand`, seguimiento de manos y mandos, dedos, overrides de objetivo, flujo de agarre. | Tocas manos, agarre, snap o puntero. |
| [fisica-y-utilidades.md](fisica-y-utilidades.md) | Utilidades estáticas `GXDK`, fuerzas y pares hacia objetivo, excepciones de colisión con contador y deducidas, capas. | Tocas física de manos u objetos, o ves colisiones raras. |

Para la API detallada de cada nodo, ver [caracteristicas/](../caracteristicas/index.md). Para los
brazos y el cuerpo, ver [extension-cuerpo/](../extension-cuerpo/index.md).
