# Testing and debugging the body

> **When to read:** something about the avatar looks wrong or you want to validate a change
> without a headset.
> **Sources:** this repository's `tests/` (KIT-05).

## In the kit

The [test bench](../testing/test-bench.md) (`tests/`, since 2026-11-28) mounts
`gxdk_avatar_character_body_3d.tscn` with a sample mannequin and tests without a headset the three
modes, hand, forearm and finger collision, controller fingers and shape grabbing, with `OK` or
`FAIL`:

```powershell
python .claude/skills/gxdk-check/check.py --output "<scratchpad>/check" --tests
```

| Test | What it covers |
|---|---|
| `tests/test_avatar_modes` | The three modes in four head poses. |
| `tests/test_rolled_player` | `IK_ARMS` with the player body rolled 90° and 180° around the gaze (zero g, P50). |
| `tests/test_avatar_representation`, `tests/editor/gxdk_test_avatar_representation` | Only one representation is drawn, in game and in the editor (KIT-41). |
| `tests/measure_hand.gd` | Hand and arm length of a model. |
| `tests/test_full_body` | Hidden head, shadow, seated. |
| `tests/test_arm_shoulder` | The arm next to the shoulder. |
| `tests/test_arm_ik` | Elbow, shoulder, forearm twist and full reach along paths of the hand, and the arms' cost (fork issue #76). |
| `tests/test_full_body_motion` | Feet, knees, hips and head while walking, sidestepping, turning, crouching and leaning (fork issue #76). |
| `tests/test_hand_shear` | Hand and fingers without shear with the arm lengthened or stretched (#69). |
| `tests/test_bone_stretch` | `GXDKBoneStretch` in the bones' skin scale and in the bind poses, next to the code before fork issue #86, and what the engine does with a skin scale (KIT-50). |
| `tests/test_hand_wall` | Physical hand against a wall. |
| `tests/test_forearm_wall` | Forearm collision. |
| `tests/test_finger_wall` | Avatar fingers against a wall. |
| `tests/test_controller_fingers` | Fingers driven by the controllers. |
| `tests/test_body_caches` | The per-frame caches of the arms, full body and fingers give the same bits as the code before them, and the avatar's shapes stay within their write threshold (fork issue #85, KIT-49). |
| `tests/test_finger_grab` | Grabbing generic objects with finger contact. |

Some things can only be validated in VR (palm alignment, how the shoulder feels, steps): they stay
pending validation on the headset.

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
| Giant hands | Arm-based scale with big hands in the model. | `hand_ratio`/`player_hand_length`, or `scale_by_arm_length = false`. |
| Long thin arms | Lengthening at the `max_arm_lengthen` cap. | Same as above. |
| Palm turned against the controller | A different palm frame (`alternative_hand_scene`?), or a hand derived from the controller. | Check `get_palm_frame()` and `is_controller_hand()`. |
| Fingers inside the object | No `fingers_touch` or wrong mask. | Enable `fingers_touch`; check the hand's `collision_mask`. |
| Palm inside the object | A generic `GXDKGrabPoint` at the centre. | Remove it or use `GXDKShapeGrabPoint`. |
| Knees bent while standing | Wrong scale or floor. | `player_target_eye_height`, `player_eye_height`, `floor_mask`. |
| Skewed or slightly resized hand or fingers with a lengthened arm | A bone scaled non-uniformly somewhere above the hand (only before #69, or a game's own modifier scaling arm bones). | Lengthen through the skin with `GXDKBoneStretch` ([IK arms](ik-arms.md#lengthening-without-shear-gxdkbonestretch)); `test_hand_shear` measures it. |
| "must be normalized" in the log | Fingers with a lengthened arm. | Already solved with `_rotate_bone_global`; if it comes back, check the lengthening. |
| No arms on the headset | `[editable path="Player"]` missing in the scene. | Add it. |
| A bone read from game code is at the rest or animation pose, not where the avatar's hand is | Read outside `skeleton_updated`: `get_bone_global_pose()` gives the pose before the IK. | Read it in the skeleton's `skeleton_updated` or use the avatar's frames ([reading the bones](player-body.md#reading-the-avatars-bones)). |
| "Flattened" arm next to the shoulder seen from outside | The arms model's open, ragged cut (not the twist). | Close the cut in the model (`tests/models/cap_arms.py`); check it with `test_arm_shoulder`. |
| Body crouched with the player seated | `posture = STANDING`. | `SEATED`, or `AUTO` with the calibrated standing height (KIT-14). |
| The head is visible or a bit of neck stays in front | `hide_head` off, or low head and neck weights on that model. | Enable `hide_head`/`hide_neck` or lower `head_cut_weight` (KIT-13). |
