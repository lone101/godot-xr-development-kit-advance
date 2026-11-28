# Decisiones que afectan al kit

> **Cuándo leer:** necesitas el porqué de un diseño. Fuente completa: `Doc/decisiones.md` del
> proyecto consumidor (lo más reciente arriba). Aquí, en orden cronológico y solo lo que toca al kit.

| DEC | Fecha | Decisión | Por qué / alternativas descartadas |
|---|---|---|---|
| 02 / 203 | 2026-08-20 / 2026-10-30 | GXDK se actualiza desde upstream **sin editarlo**; revisión semanal (viernes) que integra sola y para si hay retoques locales. | Mantener el kit actualizable. |
| 63 | 2026-09-21 | Ampliar el action map con `grip`, `primary_click` y `primary` en vez de cambiar las propiedades de cada nodo. | Upstream renombró las acciones y el pickup y el teletransporte dejaron de responder. |
| 108 | 2026-10-02 | **Addon propio `gxdk_cuerpo_xr`**: `ManoColisionXR` hereda de `GXDKCollisionHand`, `CuerpoJugadorXR` elige el modo y `jugador_xr.tscn` hereda del prefab. | (a) Editar GXDK: rompe las actualizaciones. (b) Script de raíz en el jugador: choca con los scripts del juego. Genérico para cualquier humanoide. |
| 115 | 2026-10-03 | Rig propio medido en la malla con los nombres VRM para modelos de IA; brazos aparte. | El rig de la herramienta de IA venía desplazado; la autodetección necesita nombres conocidos. |
| 143 | 2026-10-09 | Con la calibración, la escala la fija la mano y el resto del largo se alarga sin engordar. | Escalar todo daba manos gigantes; escalar solo la mano dejaba la muñeca estrecha de golpe. |
| 149 | 2026-10-11 | Antebrazo con **palanca cinemática** sobre el codo. | Un `RigidBody3D` resbalaba y el bucle del IK lo amplificaba; un fork de GXDK no hacía falta. |
| 193 | 2026-10-21 | La pantalla de carga sale siempre (`StagingJuego`). | Con escenas en caché, GXDK instanciaba con la vista en negro y a tirones. |
| 199 | 2026-10-25 | La mano física choca con los dedos del avatar (`fijar_formas_avatar`), manteniendo la palma de GXDK; los tiradores recolocan la mano; las esferas de agarre van en la capa 19. | Los dedos del avatar entraban en las paredes. Bajar la fuerza de la mano exigía tocar GXDK. |
| 204 | 2026-10-30 | Los dedos del avatar **copian** los de GXDK por dirección respecto a la palma y se apoyan con rayos; se quitan los puntos de agarre genéricos; encaje común para asas. | Copiar rotaciones locales depende de los ejes de cada esqueleto; empujar con formas tiembla con Jolt. |
| 206 | 2026-10-31 | `PuntoAgarreXR` calcula la pose según la forma; `ModificadorMandoXR` mezcla poses con toque capacitivo; se ignora la mano que el Quest saca del mando. | Un punto fijo por mano y objeto eran 112 poses a mano; `finger_poses` en la mano las pisa GXDK y no tiene toque. |
| 208 | 2026-10-31 | Las armas son un brazo-cañón rígido que lleva mano y antebrazo (`guia_antebrazo`, `mano_cubierta`). | Partido por la muñeca, se veía el muñón al girarla. |
| 213 | 2026-11-01 | Modelos estilizados: brazos a escala de cuerpo, sin calibración ni alargado (`escalar_por_brazo`); cuerpo sin cabeza en primera persona. | El alargado ×1,6 deformaba los brazos; ocultar la cabeza escalándola daba manchas en el Quest. |

## Decisiones propias del kit (KIT-n)

Las que se toman en este fork. Numeración propia para no chocar con las DEC del juego. Cómo
añadirlas: skill `gxdk-documentar`.

| KIT | Fecha | Decisión | Por qué / alternativas descartadas |
|---|---|---|---|
| 01 | 2026-11-28 | Las decisiones del fork se numeran `KIT-n` en esta tabla. | Seguir la numeración DEC del juego mezclaría dos registros que avanzan por separado. |
| 02 | 2026-11-28 | Los procedimientos para modificar el kit son skills de Claude Code versionadas en `.claude/skills/`, con sus scripts de comprobación al lado. | Ponerlos en `DOC/` no los carga el agente solo; ponerlos en `misc/` los mezcla con los scripts de upstream. |
| 03 | 2026-11-28 | La extensión de cuerpo vive en la carpeta hermana **`body/`** de este repo (opción a del backlog), sin `plugin.cfg` propio: va con el plugin GXDK. | Lo eligió el usuario frente a un segundo addon o a otro repositorio. Godot 4.7.2 no lista un `plugin.cfg` dentro de una carpeta que ya tiene el suyo (probado el 2026-11-28 con la lista de plugins del editor), y el módulo no necesita `EditorPlugin`: todo son `class_name`. Si algún día lo necesita, se registra desde `plugin.gd` (parche) o se pasa a un segundo addon. |
| 04 | 2026-11-28 | La API de la extensión de cuerpo está **en inglés y con prefijo `GXDK`**, como el núcleo, sin alias en español. Comentarios y documentación siguen en español. | Lo eligió el usuario. Dejarla en español mezclaba dos idiomas en la API del kit; los alias duplicaban todo. El juego migrará con la [tabla de renombrados](../extension-cuerpo/migracion-del-juego.md). |
| 05 | 2026-11-28 | El banco de pruebas sin casco vive en **`tests/`** en la raíz del repo, con `.gdignore`, y se ejecuta en el proyecto anfitrión de `comprobar.py --pruebas`, que lo copia a `res://tests/`. Ficheros en inglés (`test_*.tscn`), comentarios en español; cada prueba dice `OK` o `FALLO`. Modelos de ejemplo generados con Meshy, sin texturas, en `tests/models/` ([banco de pruebas](../pruebas/banco-de-pruebas.md)). | Dentro del addon sin `.gdignore`, cada juego importaría los `.glb` y cargaría los scripts de prueba. Un proyecto de demo con `project.godot` dentro del repo no cabe (el repo es el contenido del addon) y en otro repositorio se separaría de los cambios que prueba. |
| 06 | 2026-11-28 | Las opciones de pantalla de carga (logo, fondo, texto e icono; carga siempre visible y tiempo mínimo) son **propiedades nuevas de `GXDKStaging`** (parches P4 y P5, con PR a GodotVR en borrador), no una extensión. Los valores vacíos o por defecto mantienen el comportamiento de upstream. | Una subclase (`extends GXDKStaging`) tendría que copiar `load_scene()` entero, como `StagingJuego`, y revisarlo en cada fusión. Una escena heredada de la pantalla de carga solo resolvía el logo. Abrir el hueco en el núcleo es pequeño, genérico y candidato a upstream. |
| 07 | 2026-11-28 | El simulador de escritorio son **dos clases nuevas en `debug/`** del núcleo (`GXDKDesktopSimulator`, `GXDKFreeCamera`), en inglés con prefijo `GXDK`, sin parches. Simula **trackers** de cabeza y mandos en el `XRServer` en lugar de mover nodos, se usa como autoload o nodo (el plugin no lo registra) y en `AUTO` se activa si no hay interfaz XR inicializada. | `debug/` ya agrupa las herramientas de depuración del núcleo, y lo nuevo en las carpetas del núcleo puede acabar en upstream (skill `gxdk-nuevo-componente`); una carpeta propia como `body/` no se justifica para dos scripts. Con trackers funciona todo lo que GXDK lee de ellos sin tocar el rig; mover los `XRController3D` a mano se lo salta. Registrarlo como autoload desde `plugin.gd` era un parche y metía el simulador en todos los proyectos. El banco de pruebas usa su cámara libre y su captura en vez de las suyas ([simulador](../caracteristicas/simulador-de-escritorio.md)). |
| 08 | 2026-11-28 | La locomoción a pie es **una clase nueva del núcleo**, `GXDKWalkMovement` en `player/movement_providers/` (`extends GXDKMovementProvider`, sin parches), que lee los sticks de los trackers por mano. Por defecto, confort: 2,5 m/s adelante y 2 atrás y de lado, sin aceleración, giro a pasos de 30°, salto y agache apagados. Mantiene la subida del salto contra el PID de `GXDKRaycastBody` en vez de parchearlo. | Junto a `GXDKDirectMovement`, donde ya están los proveedores, y candidata a upstream como KIT-07. Ampliar `GXDKDirectMovement` era un parche grande para otro modelo de entrada (dos sticks en un solo nodo); leer los trackers por mano evita exigir nodos `XRController3D`, como en el juego. Quitar el freno del PID en `GXDKRaycastBody` tocaba el núcleo para todos los proveedores. Valores de confort razonados en [locomoción](../caracteristicas/locomocion.md#valores-por-defecto-y-confort). |
| 09 | 2026-11-28 | **No se activan las físicas de los agarrables por zonas** (un `Area3D` que los congela o los saca del espacio cuando el jugador se aleja). Lo que se pide a los agarrables es que **se duerman**: bien apoyados, sin `can_sleep = false` y sin moverlos desde un script en cada frame. Si algún día hace falta (miles de cuerpos que no se duermen), la variante es **B1s**: inactivo con `freeze` estático en una capa fuera de la máscara del pickup y, al entrar, `freeze = false` y `sleeping = true`, repartido en varios frames y saltándose lo cogido y lo capturado. Medidas en `tests/bench/`. | Medido sin casco con Jolt ([medidas](../pruebas/medidas-fisica-por-zonas.md)): 1000 o 5000 cuerpos dormidos cuestan lo mismo que un mundo vacío y apagarlos ahorra ≤ 35 µs por frame (≈0,1 ms en el Quest), mientras que activar una zona de 100 objetos cuesta de 0,14 a 4,7 ms (≈0,4-14 ms en el Quest). Descartadas: `process_mode` desactivado, forma desactivada, capas a 0 o sacar del árbol (picos 4-8 veces mayores que B1s y despiertan la zona), y cambiar `StaticBody3D` por `RigidBody3D` (31-41 µs por objeto y cambia la identidad del nodo). Un cuerpo congelado sin cambio de capa se coge como estático en `GXDKPickup` y arrastra al jugador. |

## Pendiente de validar en el casco

Casi todas están probadas solo sin casco: alineación de la palma, sensación del hombro, pasos del
cuerpo completo, agarre por forma, manchas del cuerpo recortado. Tenlo en cuenta antes de
considerarlas cerradas en el kit.

Los parches P1 (suelo CSG) y P2 (material nulo en la UI) también están comprobados solo sin casco
([parches](parches-al-nucleo.md)): falta andar sobre un suelo CSG con el `GXDKRaycastBody` real.
P4 y P5 (pantalla de carga) también: falta ver en el Quest el tirón al instanciar con la pantalla
a la vista y el logo y el texto propios. `GXDKWalkMovement` (KIT-08) también: falta ver en el
Quest si 2,5 m/s y el giro a pasos de 30° son cómodos, cómo se nota parar en seco y el salto.
KIT-09 (físicas por zonas) se midió en el PC: la escala ×3-4 al Quest es una estimación y falta
medirlo en el casco con el perfilador.

El [banco de pruebas](../pruebas/banco-de-pruebas.md) (KIT-05, 2026-11-28) pasa sin casco los tres
modos de `body/` con el maniquí de ejemplo, la colisión de manos, antebrazo y dedos, los dedos con
mandos y el agarre por forma. Queda por ver en el Quest, con el maniquí: la palma sobre el mando, el
hombro y el codo, los pasos del cuerpo completo, los dedos con mandos reales, cómo se ven los
agarres y el brazo de `IK_ARMS` que se aplasta junto al hombro visto desde fuera.
