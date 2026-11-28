# Extensiones del proyecto consumidor

> **Cuándo leer:** buscas qué construyó el juego sobre GXDK y qué merece pasar al kit.
> **Fuentes:** *the game* (`C:\GODOT\Projects\the-game`).

## Uso de GXDK en el juego

53 stages extienden `GXDKStageBase`, y hay 99 scripts que usan clases de GXDK. Las más usadas son
`GXDKStageBase` (75 referencias), `GXDKPickup` (51), `GXDKCharacterBody3D` (29), `GXDKPointer` (23),
`GXDKPhysicalMovementHandler` (17) y `GXDKCollisionHand` (15). Todas las stages usan
`jugador_xr.tscn` como jugador.

## Inventario

| Pieza | Dónde (juego) | Hereda o compone | Qué aporta | ¿Al kit? |
|---|---|---|---|---|
| **`gxdk_cuerpo_xr`** (9 clases) | `addons/gxdk_cuerpo_xr/` | `GXDKCollisionHand`, `GXDKGrabPoint`, prefab del jugador | Brazos con IK, cuerpo completo, dedos, agarre por forma, colisión del antebrazo. Ver [extension-cuerpo](../extension-cuerpo/index.md). | **Portado (2026-11-28)** a `body/`, con la API en inglés ([migración del juego](../extension-cuerpo/migracion-del-juego.md)). El juego sigue con su copia. |
| `StagingJuego` | `scripts/ui/staging_juego.gd` | `extends GXDKStaging` | Pantalla de carga en **todos** los cambios de escena, al menos `tiempo_minimo_carga` (1,5 s), instanciando con ella a la vista (DEC-193). Sobrescribe `load_scene()`: hay que revisarlo cuando upstream cambie el suyo. | **Portado (2026-11-28)** como opción de `GXDKStaging` (parche P5): `always_show_loading_screen = true` y `minimum_loading_screen_time = 1.5`. El logo del juego (P3) pasa a `loading_screen_logo` (P4). El juego sigue con su copia. |
| `LocomocionPie` | `scripts/traje/locomocion_pie.gd` | `extends GXDKMovementProvider` | Avanzar y moverse en lateral, giro a pasos (30°) o suave, salto, agacharse y multiplicador de velocidad. | **Portado (2026-11-28)** como `GXDKWalkMovement` en `player/movement_providers/` (KIT-08), sin `TrajeEspacial`, `ConfigManager` ni `PausaCombate` ([locomoción](../caracteristicas/locomocion.md#diferencias-con-locomocionpie-del-juego)). El juego sigue con el suyo. |
| `TiradorAgarrable` | `scripts/componentes/tirador_agarrable.gd` | `StaticBody3D` + `_xr_custom_pickup_handler` | Pomo o tirador que encaja la mano (`normal_hoja`, `eje_tirador`, `holgura`) y reenvía el movimiento. Capa 19. | **Portado (2026-11-28)** como `GXDKHandle` en `components/handles/` (KIT-10), con `GXDKHandleJoint` en lugar del giro de `PuertaTirador` y el deslizamiento de `CajonTirador` ([asas y articulaciones](../caracteristicas/asas-y-articulaciones.md#diferencias-con-el-juego)). El juego sigue con el suyo. |
| `ManijaPuerta`, `TrampillaPuerta`, `CapsulaMuestras` | `scripts/…` | `_xr_custom_pickup_handler` + `encajar_en` | Puertas, trampillas y cajones agarrables. | Como ejemplos o demo; se pueden rehacer con `GXDKHandle` y `GXDKHandleJoint`. |
| `ModoSinCasco` | `autoloads/modo_sin_casco.gd` (168 líneas) | Autoload | Detecta que OpenXR no arranca e instala una cámara libre (teclado, ratón o `game_eval`). | **Portado (2026-11-28)** como `GXDKDesktopSimulator` + `GXDKFreeCamera` en `debug/` (KIT-07), con mandos simulados ([simulador de escritorio](../caracteristicas/simulador-de-escritorio.md#diferencias-con-modosincasco-del-juego)). El juego sigue con el suyo. |
| Calibración de altura y brazos | `ConfigManager.largo_brazo_calibrado`, `aplicar_altura()` | Rellena `CuerpoJugadorXR.largo_brazo_jugador` (en el kit, `GXDKPlayerAvatar.player_arm_length`) | Medir el brazo real del jugador. | **Portado (2026-11-28)** como `GXDKBodyCalibration` + `GXDKBodyMeasurements` en `body/` (KIT-11), con un paso más para la envergadura ([calibración](../extension-cuerpo/calibracion.md#diferencias-con-el-juego)). La UI la pone cada juego; el juego sigue con la suya. |
| Pruebas con mandos simulados | `poc/cuerpo_xr/`, `poc/colision_manos/` | Escenas y scripts | Capturas reproducibles sin casco. | **Portado (2026-11-28)** a `tests/` con un maniquí de ejemplo (KIT-05, [banco de pruebas](../pruebas/banco-de-pruebas.md)). Sin las que usan stages u objetos del juego. |
| `MontajeMano`, `PiezaMovilTraje` | `scripts/traje/` | Usan `guia_antebrazo`, `mano_cubierta`, marcos | Brazo-cañón del traje. | No (es del juego); sirve de ejemplo. |

## Reglas del juego que conviene heredar

- Un solo jugador por stage, siempre `jugador_xr.tscn`, llamado `Player`.
- `[editable path="Player"]` en toda escena que cambie nodos dentro de la instancia.
- No colgar de la mano nodos que no sean `Node3D`.
- Nada de geometría ni materiales creados por código en `_ready()` (para que todo se vea en el
  editor). La extensión de cuerpo es la excepción: crea el modelo en juego, sin owner.
- Probar sin casco antes de dar algo por hecho, y dejar pendiente lo que solo se ve en VR.
