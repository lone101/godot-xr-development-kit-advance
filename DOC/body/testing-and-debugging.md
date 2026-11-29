# Testing and debugging the body

> **When to read:** something about the avatar looks wrong or you want to validate a change
> without a headset.
> **Sources:** this repository's `tests/` (KIT-05), which comes from the consumer project's
> `poc/cuerpo_xr/` and `poc/colision_manos/`.

## In the kit

The [test bench](../testing/test-bench.md) (`tests/`, since 2026-11-28) mounts
`gxdk_avatar_character_body_3d.tscn` with a sample mannequin and tests without a headset the three
modes, hand, forearm and finger collision, controller fingers and shape grabbing, with `OK` or
`FAIL`:

```powershell
python .claude/skills/gxdk-check/check.py --output "<scratchpad>/check" --tests
```

| Game test | In the kit |
|---|---|
| `poc/cuerpo_xr/prueba_cuerpo` | `tests/test_avatar_modes` |
| `poc/cuerpo_xr/medir_mano.gd` | `tests/measure_hand.gd` |
| (new in the kit) | `tests/test_full_body` (hidden head, shadow, seated) and `tests/test_arm_shoulder` (arm next to the shoulder) |
| `poc/colision_manos/prueba_colision_manos` | `tests/test_hand_wall` |
| `poc/colision_manos/prueba_antebrazo` | `tests/test_forearm_wall` |
| `poc/colision_manos/prueba_dedos_avatar` | `tests/test_finger_wall` |
| `poc/colision_manos/prueba_dedos_mando` | `tests/test_controller_fingers` |
| `poc/colision_manos/prueba_dedos_agarre` | `tests/test_finger_grab` (generic objects, without the capsule) |

The ones that depend on the game's stages or objects are not brought; see
[differences](../testing/test-bench.md#differences-with-the-games-tests).

## Headless tests (consumer project)

Always with `--xr-mode off` and **without** `--headless` (they take screenshots):

```powershell
& "C:\GODOT\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --path . --xr-mode off --resolution 960x720 res://poc/cuerpo_xr/prueba_cuerpo.tscn -- 1 <folder> traje
```

| Scene | What it tests | Arguments |
|---|---|---|
| `poc/cuerpo_xr/prueba_cuerpo.tscn` | The three modes in four poses (standing, crouched, head turned, walking), from outside and from the eyes. | `<mode 0\|1\|2> <folder> [traje\|calle] [calibrated arm]` |
| `poc/colision_manos/prueba_dedos_agarre.tscn` | Objects on a table with finger contact. | `<mode 1\|2> <traje\|calle> <con\|sin_contacto\|sin_gxdk> [folder]` |
| `poc/colision_manos/prueba_dedos_mando.tscn` | Each controller state; `DOS_MANOS=1`, `DEPURA_DEDOS=1`, `MANO_DEL_MANDO=1`. | `<mode 0\|1\|2> <traje\|calle> [folder]` |
| `poc/colision_manos/prueba_antebrazo.tscn`, `prueba_manos_stage.tscn` | Forearm and hand collision with simulated controllers. | |
| `poc/colision_manos/prueba_agarre_hub.tscn` | Pulls and plush toys. | |
| `poc/colision_manos/auditar_agarres.gd` | Inventory of grabbables and their points. | |
| `poc/cuerpo_xr/medir_mano.gd` | Hand and arm length of a model. | |

What can only be seen in VR (palm alignment, how the shoulder feels, steps) is pending validation
on the headset.

## Notes

- Without a headset, the GXDK body sinks about 19 cm: place the camera in world coordinates and
  take the floor with a ray.
- `GXDKArmsModifier3D` and `GXDKFullBodyModifier3D` are not in the inspector; look for them under
  the skeleton.
- The editor caches `@tool` scripts, `.glb` files and scenes: restart it after changes made
  outside.
- After changing a `.glb`'s `.import` (external material), `reimport` may not redo it: delete its
  `.md5` in `.godot/imported/` and rescan.

## Symptoms and causes

| Symptom | Likely cause | Fix |
|---|---|---|
| Deformed chest or displaced shoulder | The controller is further than the arm reaches. | Lower `shoulder_slide` or raise `arm_stretch`. |
| Arms that stretch when extended | Avatar shorter than the uncalibrated player. | Calibrate (`player_arm_length`) or raise `arms_scale`. |
| Giant hands | Arm-based scale with big hands in the model. | `hand_ratio`/`player_hand_length`, or `scale_by_arm_length = false` (DEC-213). |
| Long thin arms | Lengthening at the `max_arm_lengthen` cap. | Same as above. |
| Palm turned against the controller | A different palm frame (`alternative_hand_scene`?), or a hand derived from the controller. | Check `get_palm_frame()` and `is_controller_hand()`. |
| Fingers inside the object | No `fingers_touch` or wrong mask. | Enable `fingers_touch`; check the hand's `collision_mask`. |
| Palm inside the object | A generic `GXDKGrabPoint` at the centre. | Remove it or use `GXDKShapeGrabPoint`. |
| Knees bent while standing | Wrong scale or floor. | `player_target_eye_height`, `player_eye_height`, `floor_mask`. |
| "must be normalized" in the log | Fingers with a lengthened arm. | Already solved with `_rotate_bone_global`; if it comes back, check the lengthening. |
| No arms on the headset | `[editable path="Player"]` missing in the scene. | Add it. |
| "Flattened" arm next to the shoulder seen from outside | The arms model's open, ragged cut (not the twist). | Close the cut in the model (`tests/models/cap_arms.py`); check it with `test_arm_shoulder`. |
| Body crouched with the player seated | `posture = STANDING`. | `SEATED`, or `AUTO` with the calibrated standing height (KIT-14). |
| The head is visible or a bit of neck stays in front | `hide_head` off, or low head and neck weights on that model. | Enable `hide_head`/`hide_neck` or lower `head_cut_weight` (KIT-13). |
