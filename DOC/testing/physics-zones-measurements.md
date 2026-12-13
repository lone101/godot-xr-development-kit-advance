# Measurements: enabling the physics of grabbables by zones

> **When to read:** you are considering freezing, disabling or swapping distant grabbables to save
> CPU, or you want to know how much a sleeping or awake `RigidBody3D` costs with Jolt or with
> Godot Physics.
> **Sources:** `tests/bench/` (KIT-09), `player/interaction_functions/gxdk_pickup.gd`,
> `components/snapping/gxdk_snap_zone.gd`, `staging/gxdk_start_xr.gd`. Measured on 2026-11-28 with
> Godot 4.7.2 on a PC (i7-10750H), without a headset.

## Verdict

**Not worth it with Jolt** (KIT-09). The idea was that one `Area3D` per zone would enable the
physics of its objects when the player came near. But a **sleeping** `RigidBody3D` already costs
almost nothing: with 1,000 or 5,000 sleeping, the frame costs the same as an empty world. Removing
the distant ones from the space saves at most **16-35 µs per frame** (≈0.1 ms on the Quest), and
freezing them saves nothing measurable. On the other hand, each activation of a 100-object zone
adds a **0.14 to 4.7 ms spike** (≈0.4-14 ms on the Quest) and odd grab cases. What does cost is an
**awake** body: 1.1-1.5 µs per frame with Jolt and about 3 µs with Godot Physics. Grabbables must
**fall asleep**.

It only pays off when the bodies do not sleep. In the measurements it happened with stacks of
boxes in Godot Physics (3.5 ms with 1,000 against 0.05 ms frozen). It would also happen with
objects with `can_sleep = false` or moved from a script every frame. The editor now warns about
`can_sleep = false` on grabbables (P14) and `GXDKPhysicsMonitor` counts the awake bodies.

## How it works today

- `GXDKPickup` does not use an `Area3D`: in `_process` it does a shape query (`get_rest_info`,
  sphere of `detection_radius`), which costs ~23 µs with Jolt and ~12 µs with Godot Physics,
  independently of N. Measured before patch P43 (2026-12-13), which turned it into
  `get_rest_info_into()` without setting the radius and the exclusions every frame. `pickup_object()` grabs what it found the previous frame.
- A frozen `RigidBody3D` or a `StaticBody3D` **is grabbed as static** (`_grab_as_static_body`,
  `gxdk_pickup.gd:321`): it moves the player, as when climbing. In the measurement, the
  `CharacterBody3D` shot off at 22 m/s when the hand went up 0.3 m.
- When grabbing an object, `GXDK.apply_force_to_target()` calls `apply_central_force`, which
  **wakes up** a sleeping body with both engines.
- `GXDKSnapZone` freezes what it captures and gives its `freeze` back on release
  (`_captured_was_frozen`).
- `GXDKStartXR` sets physics to the headset's frequency (`physics_rate_multiplier = 1`): one step
  per frame at 72 or 90 Hz.
- **Engine:** if `project.godot` has no `physics/3d/physics_engine` (`DEFAULT`), Godot 4.7.2 uses
  **Godot Physics** (the RIDs it creates are `GodotBody3D`). The game sets `"Jolt Physics"`.
- A body woken without moving goes back to sleep in 44 frames with Jolt and in 46 with Godot
  Physics at 90 Hz (0.5 s by default in both).
- With Jolt, `PhysicsServer3D.get_process_info(INFO_ACTIVE_OBJECTS)` **always** returns 0, so it
  is useless to count awake bodies: count `sleeping` (`GXDKPhysicsMonitor`) or use the profiler.

## Measurements (PC, Jolt, loose objects)

Ten zones with N/10 boxes of 0.15 m each, 25 activations per cell and 3,000 frames × 3 at rest. The
net spike is measured against variant A, which carries the same instrumentation.

| Variant: far → on entering | Saving at rest, N=1000 / 5000 | Net spike with 100 per zone (median / max) | With 500 per zone (median) | Awake on activation |
|---|---|---|---|---|
| A: asleep, doing nothing (reference) | 0 | 0 | 0 | 0 |
| A0: `can_sleep = false` (bound) | **−1.08 / −7.3 ms** | — | — | all |
| B1: static `freeze` → `freeze = false` | noise | 0.49 / 0.94 ms | 2.0 ms | 100 (0.5 s) |
| **B1s: B1 plus `sleeping = true`** | noise | **0.14 / 2.4 ms** | **0.55 ms** | **0** |
| B2: kinematic `freeze` | noise | 0.40 / 0.83 ms | 1.4 ms | 100 |
| C1: `process_mode` disabled (out of the space) | +24 / +23 µs | 0.64 ms (one isolated 29 ms spike) | 2.3 ms | 100 |
| C2: `disabled` shape + `freeze` | noise | 0.74 / 1.5 ms | 2.9 ms | 100 |
| C3: out of the tree (`remove_child`) | +16 / +35 µs | 1.15 / 2.5 ms | 4.7 ms | 100 |
| C4: layer and mask at 0 + `freeze` | noise | 0.51 / 1.2 ms | 2.0 ms | 100 |
| D: `StaticBody3D` → new `RigidBody3D` | noise | **3.9 / 6.4 ms** | **18 ms** | 100 |

- What the activation script costs, per object: B1s ~1.4 µs, C1 ~2 µs, C3 5-8 µs and D 31-41 µs
  (creating and freeing nodes). Deactivating costs about half, except D, which costs the same.
- After activating, B1, B2 and the C variants keep the zone awake for 44 frames. With 100 objects
  that is +7 ms in total with B1 and +14 ms with C1, spread over 0.5 s.
- **Godot Physics:** 42-50 µs per frame at rest with any N and no variant saves anything. The
  spikes are similar or somewhat bigger (with 1,000 objects, B1s 0.43 ms and D 4.7 ms).
- **Stacks** (columns of 4 touching boxes): with Jolt they fall asleep and move ≤ 1 mm when
  activated. With Godot Physics they do not sleep and settle 2.8 cm each time.
- **Detecting the zone:** 10 `Area3D`s cost ~15 µs per frame with Jolt (1,000 areas, ~120 µs) and
  ~60 µs with Godot Physics; checking distances in GDScript, ~0.09 µs per zone. The `Area3D`
  reports **2 frames** after the player crosses the edge. Jolt also has a fixed cost of ~150 µs per
  frame even with an empty world (Godot Physics, ~12 µs).
- **Grabbing:** in the 2,000 activations, the pickup's query finds the body already dynamic **in the
  same frame**, after the physics step. Before the step too, except C2 with Godot Physics. In the
  400 grab tests, the object rises 0.35 m with the hand, even B1s, which is still asleep when
  grabbed. Far from the zone, the hand grabs B and D objects as static, and does not detect C ones.

## Scale to the Quest 3

The XR2 Gen 2 (Cortex-A78C, up to 2.36 GHz) scores about 660-780 single-core points in Geekbench
6, against ~1540-1720 for the i7-10750H: about 2.3 times less. Counting CPU levels, heat and that
Jolt has fewer cores for its threads, it is estimated at **×3 (×4 in the worst case)**. A frame
gives 13.9 ms at 72 Hz and 11.1 ms at 90 Hz for the whole main thread; physics should not go over
1-2 ms.

| With Jolt and 100 objects per zone | PC | Quest (×3 / ×4) |
|---|---|---|
| Maximum saving at rest (C1/C3) | 0.016-0.035 ms | 0.05-0.14 ms (≤ 1.3 % of the frame) |
| B1s spike | 0.14-0.35 ms | 0.4-1.4 ms |
| B1, B2 or C4 spike | 0.4-0.55 ms | 1.2-2.2 ms |
| C1 / C3 spike | 0.64 / 1.2 ms | 1.9-2.6 / 3.5-4.6 ms |
| D spike (500 per zone) | 3.9 ms (18 ms) | 12-16 ms (54-72 ms): dropped frames |
| Each body that does not sleep | 1.1-1.5 µs per frame | 3-6 µs per frame (500 → 1.6-3 ms) |

With objects that fall asleep **it does not pay off with any measured N (up to 5,000)**: the saving
does not grow with N and the spike does grow with the zone's size. In accumulated CPU, C1 would pay
back after ~4 s in a zone, but in VR what matters is each frame's spike, not the average. **It
still has to be measured on the Quest** with Godot's profiler or OVR Metrics.

## Risks if it is ever implemented

1. **Grabbing frozen objects as static** (B and D): an inactive object within reach becomes a
   handhold to climb. The zone's radius must exceed the hand's reach plus 2 frames of delay at top
   speed. With teleport that is not enough: the inactive object must be on a layer outside
   `GXDKPickup.collision_mask`.
2. **Grabbing nothing** (C): the object is not detected until the zone is activated, for example
   right after a teleport or loading a scene. On loading, decide the state by distance, without
   waiting for the `Area3D` signal.
3. **Held or flying objects:** skip those with `GXDKPickup.picked_up_by(body)`, only deactivate
   sleeping ones and move the object to another zone when it is dropped there.
4. **`GXDKSnapZone`:** skip objects with `GXDKSnapZone.captured_by(body)`, or the object falls off
   the receiver or stays frozen when released.
5. **Falls:** an object badly placed in the editor jumps or falls every time the zone is activated,
   because frozen it never settles. B1, B2 and the C variants wake the whole zone for 0.5 s.
6. **D changes the node's identity:** references, signals, groups and metadata break. **C3**
   triggers `_exit_tree` and `_enter_tree`. Do not use them.
7. **Staging:** activating a whole scene at once is the worst spike. Create the objects already in
   their state and spread the changes over several frames (with B1s, about 50 objects per frame ≈
   0.1 ms on the PC).

If it were ever needed, the variant is **B1s with a layer change**: inactive, static `freeze` on a
layer outside the pickup's mask; on entering, the layer is restored, `freeze = false` and
`sleeping = true`. If what is expensive are the objects' **scripts**, C1 also turns off their
`_process`; measure it with those scripts before deciding.

## Repeating the measurements

```powershell
python tests/bench/measure_physics_zones.py --output "<scratchpad>/physics" main
python tests/bench/measure_physics_zones.py --output "<scratchpad>/physics" --no-setup rest
python tests/bench/measure_physics_zones.py --output "<scratchpad>/physics" summary
```

- The script sets up a disposable host in `<output>/host/`: the kit in `addons/` and `tests/bench/`
  in `res://tests/bench/`. It configures it with 90 ticks, one step per frame and
  `low_processor_mode_sleep_usec = 0` so there are no waits between frames, and picks the engine
  with an `override.cfg`.
- Plans: `main` (400 runs, about 15 min), `stacks`, `rest`, `areas` or a single run such as
  `jolt:B1s:1000`. The runs go **one after another**. Close the editor and other heavy processes,
  because the noise is ±30-50 µs.
- `bench_physics_zones.tscn` measures the variants (`variant=`, `n=`, `zones=`,
  `layout=loose|stacks`, `seed=`, `rest_frames=`, `cycles=`, `out=`) and
  `bench_zone_detection.tscn` measures the detection (`m=`, `mode=area|distance|none`). They do
  not start with `test_`, so `check.py --tests` does not run them.
- Its own stopwatch: the full frame goes from the first `_physics_process` of one frame to the
  next one's. `Performance.TIME_PHYSICS_PROCESS` is useless because it is a per-second maximum.
- The figures on this page come from the first version of these scripts, the same day and with
  Spanish names. They were checked again with the repository's scripts in four single runs (Jolt:
  A, B1s and D with 1,000; Godot Physics: A with 200) and in the `areas` plan, and they come out the
  same within the noise.
