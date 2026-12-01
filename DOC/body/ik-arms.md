# IK arms: `GXDKArmsModifier3D` and `GXDKTwoBoneIK`

> **When to read:** the avatar's elbows, shoulders, wrists or fingers come out misplaced.
> **Sources:** `body/gxdk_arms_modifier3d.gd` (884 lines), `body/gxdk_two_bone_ik.gd` (120).

`GXDKArmsModifier3D` is a `SkeletonModifier3D` that `GXDKPlayerAvatar` creates as a child of the
avatar's skeleton. **It is not in the inspector**: reach it with
`avatar.get_skeleton().get_node("GXDKArmsModifier3D")`. In full body it goes after
`GXDKFullBodyModifier3D`, which has already placed the shoulders.

## The 8 steps per side and frame

1. **Hand:** the hand bone goes to the pose of its `GXDKCollisionHand`, with the palm aligned with
   the GXDK one. That is why collision, grabbing and pointer still work.
2. **Elbow:** `GXDKTwoBoneIK`. If the controller is out of reach, the shoulder slides up to
   `shoulder_slide` (5 cm) and the arm stretches up to `arm_stretch` (×1.25); if it still does not
   reach, the hand stays short. The forearm takes `twist_share` (0.6) of the hand's twist, like
   the radius over the ulna, so the wrist does not twist. The elbow points to `elbow_direction`.
3. **Fingers:** see [fingers-and-grab.md](fingers-and-grab.md).
4. **Gestures** requested with `gesture()`: `recoil` (the palm opens and moves back `recoil`) and
   `press` (it opens and moves forward `press_advance`).
5. **Collision shapes:** gives the hand the palm and phalanges as they ended up
   (`GXDKAvatarCollisionHand.set_avatar_shapes`), with `finger_thickness`, `min_finger_radius`,
   `min_palm_thickness` and `tip_length`. Enabled with `avatar_shapes`.
6. **Covered hand:** shrinks the hand bone to `covered_hand_scale`.
7. **Forearm guide:** instead of step 2, puts the wrist on the guide and the forearm along its
   axis; the arm reaches the elbow by sliding the shoulder and shrinking or stretching
   (`guided_stretch`, 0.6–1.4).
8. **Thickness:** with `forearm_thickness` < 1, narrows the forearm around its axis.

At the end it stores the forearm, palm and elbow frames and the fingertips (`get_forearm_frame`,
`get_hand_frame`, `get_elbow`, `get_fingertip`, in skeleton space) and emits
`modification_processed`.

## Settings

| Property | Default | Note |
|---|---|---|
| `elbow_direction` | (0.6, −1, −0.4) | x out, y up, z forwards (mirrored per side). |
| `shoulder_slide` | 0.05 m | Lower it if the chest deforms. |
| `arm_stretch` | 1.25 | Raise it if the shoulder moves a lot. |
| `twist_share` | 0.6 | 0 = all the twist in the wrist. Only the forearm turns: it does not change the arm next to the shoulder (a "flattened" arm there is usually the model's open cut, see [models](models-and-bones.md#model-requirements)). |
| `lengthen` | 1.0 | Set by `GXDKPlayerAvatar`, before `configure()`. |
| `trigger_curl`, `grip_curl`, `thumb_curl`, `rest_curl` | 55°, 75°, 30°, 13° | Only for its own curl (without a GXDK hand). |
| `trigger_action`, `grip_action` | `trigger`, `grip` | |

## `GXDKTwoBoneIK`

Analytic two-bone IK (arm-forearm or thigh-leg) in skeleton space. **It does not assume which
local axis each bone points along**: it turns each one with the minimal rotation so that its child
at rest lands where it should. That is why it works the same for Blender, Mixamo or a Godot
retarget.

- `lengths(skel, root, mid, tip) -> Vector2`.
- `solve(skel, root, mid, tip, length, target, pole, …)`: slides the root, stretches and, if it
  does not reach, leaves the tip short. Returns where the tip ends. `lengthen` says the bones are
  already lengthened.
- `aim_bone(skel, bone, child, from, to, stretch)`.

## Non-uniform scale and fingers

With the arm lengthened (non-uniform scale), a finger's global pose carries a numeric error and
`set_bone_global_pose` fails with "must be normalized" (the finger jumps and the log fills up).
That is why fingers are turned with `_rotate_bone_global`, which only sets the local rotation.
