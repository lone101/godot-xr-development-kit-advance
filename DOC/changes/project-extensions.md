# Extensions of the consumer project

> **When to read:** you look for what the game built on top of GXDK and what deserves to move to
> the kit.
> **Sources:** *the game* (`C:\GODOT\Projects\the-game`).

## How the game uses GXDK

53 stages extend `GXDKStageBase`, and 99 scripts use GXDK classes. The most used are
`GXDKStageBase` (75 references), `GXDKPickup` (51), `GXDKCharacterBody3D` (29), `GXDKPointer` (23),
`GXDKPhysicalMovementHandler` (17) and `GXDKCollisionHand` (15). Every stage uses `jugador_xr.tscn`
as the player.

## Inventory

| Piece | Where (game) | Inherits or composes | What it brings | To the kit? |
|---|---|---|---|---|
| **`gxdk_cuerpo_xr`** (9 classes) | `addons/gxdk_cuerpo_xr/` | `GXDKCollisionHand`, `GXDKGrabPoint`, the player prefab | IK arms, full body, fingers, shape grab, forearm collision. See [body](../body/index.md). | **Ported (2026-11-28)** to `body/`, with an English API ([game migration](../body/game-migration.md)). The game still has its copy. |
| `StagingJuego` | `scripts/ui/staging_juego.gd` | `extends GXDKStaging` | Loading screen on **every** scene switch, at least `tiempo_minimo_carga` (1.5 s), instancing with it in view (DEC-193). It overrides `load_scene()`: it has to be reviewed when upstream changes its own. | **Ported (2026-11-28)** as a `GXDKStaging` option (patch P5): `always_show_loading_screen = true` and `minimum_loading_screen_time = 1.5`. The game's logo (P3) becomes `loading_screen_logo` (P4). The game still has its copy. |
| `LocomocionPie` | `scripts/traje/locomocion_pie.gd` | `extends GXDKMovementProvider` | Forwards and sideways movement, snap (30°) or smooth turn, jumping, crouching and a speed multiplier. | **Ported (2026-11-28)** as `GXDKWalkMovement` in `player/movement_providers/` (KIT-08), without `TrajeEspacial`, `ConfigManager` or `PausaCombate` ([locomotion](../features/locomotion.md#differences-with-the-games-locomocionpie)). The game still has its own. |
| `TiradorAgarrable` | `scripts/componentes/tirador_agarrable.gd` | `StaticBody3D` + `_xr_custom_pickup_handler` | A knob or pull that fits the hand (`normal_hoja`, `eje_tirador`, `holgura`) and forwards the movement. Layer 19. | **Ported (2026-11-28)** as `GXDKHandle` in `components/handles/` (KIT-10), with `GXDKHandleJoint` instead of `PuertaTirador`'s turn and `CajonTirador`'s slide ([handles and joints](../features/handles-and-joints.md#differences-with-the-game)). Lever turn and `PulsacionMano` added on 2026-11-29. The game still has its own. |
| `ManijaPuerta`, `TrampillaPuerta`, `CapsulaMuestras` | `scripts/…` | `_xr_custom_pickup_handler` + `encajar_en` | Grabbable doors, trapdoors and drawers. | As examples or a demo; they can be redone with `GXDKHandle` and `GXDKHandleJoint`. |
| `ModoSinCasco` | `autoloads/modo_sin_casco.gd` (168 lines) | Autoload | Detects that OpenXR does not start and installs a free camera (keyboard, mouse or `game_eval`). | **Ported (2026-11-28)** as `GXDKDesktopSimulator` + `GXDKFreeCamera` in `debug/` (KIT-07), with simulated controllers ([desktop simulator](../features/desktop-simulator.md#differences-with-the-games-modosincasco)). The game still has its own. |
| Height and arm calibration | `ConfigManager.largo_brazo_calibrado`, `aplicar_altura()` | Fills `CuerpoJugadorXR.largo_brazo_jugador` (in the kit, `GXDKPlayerAvatar.player_arm_length`) | Measuring the player's real arm. | **Ported (2026-11-28)** as `GXDKBodyCalibration` + `GXDKBodyMeasurements` in `body/` (KIT-11), with one more step for the arm span ([calibration](../body/calibration.md#differences-with-the-game)). Each game provides the UI; the game still has its own. |
| Tests with simulated controllers | `poc/cuerpo_xr/`, `poc/colision_manos/` | Scenes and scripts | Reproducible screenshots without a headset. | **Ported (2026-11-28)** to `tests/` with a sample mannequin (KIT-05, [test bench](../testing/test-bench.md)). Without the ones that use the game's stages or objects. |
| Comfort vignette | The game's headset shader (DEC-104, DEC-116) | Shader | Darkens the edge of the view when moving. | **New in the kit (2026-11-29)** as `GXDKComfortVignette`, independent of the game's shader. |
| `MontajeMano`, `PiezaMovilTraje` | `scripts/traje/` | Use `guia_antebrazo`, `mano_cubierta`, frames | The suit's arm cannon. | No (it belongs to the game); it is an example. |

## Game rules worth inheriting

- A single player per stage, always `jugador_xr.tscn`, named `Player`.
- `[editable path="Player"]` in every scene that changes nodes inside the instance.
- Do not hang non-`Node3D` nodes from the hand.
- No geometry or materials created from code in `_ready()` (so everything is visible in the
  editor). The body extension is the exception: it creates the model in game, without an owner.
- Test without a headset before considering something done, and leave pending what can only be
  seen in VR.
