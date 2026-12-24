# IK arms: `GXDKArmsModifier3D` and `GXDKTwoBoneIK`

> **When to read:** the avatar's elbows, shoulders, wrists or fingers come out misplaced.
> **Sources:** `body/gxdk_arms_modifier3d.gd` (983 lines), `body/gxdk_arm_pose.gd` (146),
> `body/gxdk_two_bone_ik.gd` (128), `body/gxdk_bone_stretch.gd` (318); KIT-42 and KIT-50 in
> [decisions.md](../changes/decisions.md#the-forks-own-decisions-kit-n).

`GXDKArmsModifier3D` is a `SkeletonModifier3D` that `GXDKPlayerAvatar` creates as a child of the
avatar's skeleton. **It is not in the inspector**: reach it with
`avatar.get_skeleton().get_node("GXDKArmsModifier3D")`. In full body it goes after
`GXDKFullBodyModifier3D`, which has already placed the shoulders.

## The 8 steps per side and frame

1. **Hand:** the hand bone goes to the pose of its `GXDKCollisionHand`, with the palm aligned with
   the GXDK one. That is why collision, grabbing and pointer still work. The hand bone's offset
   from the palm is measured in skeleton units and turned into metres with the skeleton's scale
   every frame: up to RC13 it was taken as metres, so with a scaled model (`IK_ARMS` scales it by
   the arms' size, `FULL_BODY` by the eye height) the avatar's palm landed off the GXDK palm by
   that offset times the scale's error (measured with the mannequin: 10.4 mm in `IK_ARMS`,
   1.4 mm in `FULL_BODY`; now under 0.1 mm, checked in `tests/test_hand_scale`). `hand_scale` (fork issue #70) scales that offset and the bone.
2. **Elbow:** `GXDKTwoBoneIK`, with the arm's pose from `GXDKArmPose` ([below](#elbow-shoulder-and-forearm-twist-kit-42)).
   The shoulder (the model's clavicle if the upper arm hangs from it) rises up to
   `shoulder_raise` (4 cm) with the hand overhead and goes up to `shoulder_reach` (3 cm) towards
   the hand as the arm nears full extension. The elbow points where an arm's would for where the
   hand is (`elbow_follow`). From `reach_softness` (5 %) short of full extension the arm
   straightens softly and stretches by what is missing. If the controller is out of reach, the
   shoulder slides up to `shoulder_slide` (5 cm) and the arm stretches up to `arm_stretch`
   (×1.25); if it still does not reach, the hand stays short. The forearm takes `twist_share`
   (0.6) of the hand's twist, like the radius over the ulna, up to `forearm_twist_limit` (110°),
   so the wrist does not twist.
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
8. **Thickness:** with `forearm_thickness` < 1, narrows the forearm's mesh around its axis
   (through the skin, [below](#lengthening-without-shear-gxdkbonestretch)).

At the end it stores the forearm, palm and elbow frames and the fingertips (`get_forearm_frame`,
`get_hand_frame`, `get_elbow`, `get_fingertip`, in skeleton space) and emits
`modification_processed`.

### What it keeps between frames (KIT-49)

Since fork issue #85 the frame does no work whose result is known beforehand, and outputs the same
bits as before (`tests/test_body_caches` compares it with the code before the issue, frame by
frame):

- The arm bones are indices resolved in `configure()`, which also computes the palm at rest.
- The palm now (wrist, middle, index and little, and its frame) is computed once per side, right
  after the hand bone is placed, and read by the finger copy, the straightening, the contact and
  the collision shapes (moving the fingers does not move it).
- The copy from rest keeps its constant part (`GXDKFingerCopy.rest_table()`: per phalanx the GXDK
  bone it follows and both rest turns, and both palms at rest), built again when the GXDK hand
  skeleton is another one or its `get_version()` changes. `copy_fingers()` on another skeleton
  builds its own each call.
- The fingers' open and closed poses, the fingertips and the phalanges given to the hand
  (`GXDKAvatarCollisionHand.phalanges_into()`) live in arrays reused every frame.

A model's rest changed at runtime is seen when the avatar is built again (`configure()`).

## Settings

| Property | Default | Note |
|---|---|---|
| `elbow_direction` | (0.6, −1, −0.4) | x out, y up, z forwards (mirrored per side). With `elbow_follow` 0, where the elbow always points; with 1, the base the elbow bends from. |
| `elbow_follow` | 1.0 | 0 = the elbow always points to `elbow_direction` (as before #76). |
| `shoulder_raise` | 0.04 m | How far the shoulder rises with the hand overhead. 0 = it does not. |
| `shoulder_reach` | 0.03 m | How far the shoulder goes towards the hand with the arm extended. 0 = it does not. |
| `reach_softness` | 0.05 | Fraction of the arm short of full extension where it starts straightening softly. 0 = it snaps straight. |
| `shoulder_slide` | 0.05 m | Lower it if the chest deforms. |
| `arm_stretch` | 1.25 | Raise it if the shoulder moves a lot. |
| `forearm_twist_limit` | 110° | Most the forearm turns about its axis; past it the wrist takes the rest. |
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
  already lengthened. `softness` (last, default 0 = as before #76): from that fraction of the
  reach short of it, the chain is solved for a distance that only approaches full extension
  (exponentially) and the bones stretch by what is missing, so the joint never snaps straight.
  The arms use `reach_softness` and the legs `leg_softness`.
- `aim_bone(skel, bone, child, from, to, stretch)`: turns `bone` so `child` points at `to`. With
  `stretch` ≠ 1 it moves `child` to `to` and lengthens the bone's **mesh** with
  `GXDKBoneStretch`; the bone itself keeps an orthonormal pose (fork issue #69).

## Elbow, shoulder and forearm twist (KIT-42)

`GXDKArmPose` (static, no allocations) holds step 2's arm pose (fork issue #76):

- **`elbow_pole()`:** any direction that turns continuously with the hand around the
  shoulder has to vanish somewhere (hairy ball theorem). Wherever it vanishes, the elbow flips. A
  hand-tuned rule (hanging: back; overhead: out; across the chest: forwards, out of the torso;
  behind the back: up and back) vanishes somewhere the hand reaches. So the elbow direction is that
  rule (at most 1 long) plus a field 1.05 long that turns smoothly around the shoulder and only
  vanishes at `ELBOW_SINGULAR`: straight behind the shoulder, a little inwards and up, where an
  arm does not reach. The sum never vanishes where the hand can be.
- **`follow_shoulder()`:** turns the clavicle (`GXDKTwoBoneIK.aim_bone`) or, without one, moves
  the upper arm's root.
- **`share_twist()`:** the hand's twist over the forearm is followed from the previous frame (it
  may pass half a turn without the forearm flipping), folded back past three quarters of a turn
  and limited to `forearm_twist_limit`.

Measured in `tests/test_arm_ik` with the mannequin, before → after: elbow inside the torso with the
hand across the chest 8.1 → 0.7 cm; elbow swivel per centimetre of hand going behind the back
15.1° → 3.9°; the forearm jumped 145° in one 2° step of hand roll → 1.5° at most; elbow sideways
per 5 mm of reach at full extension 1.8 → 0.7 cm; the shoulder starts following at 1.01 → 0.84 of
the arm. Cost with two arms on the desktop: 288 µs arm only against 307 µs without the
additions, within the run's noise.

## Lengthening without shear: `GXDKBoneStretch`

A `Skeleton3D` bone pose holds position, rotation and scale, but **no shear**. Until #69 the
upper arm and the forearm were lengthened with a non-uniform scale on the bone: a child turned
against it (a bent wrist or elbow) inherited a shear that `set_bone_global_pose` can't undo, and
the hand and fingers came out skewed (|cos| between two hand axes up to 0.18, the hand up to 4 %
off its size).

`GXDKBoneStretch` (`RefCounted`, one per skeleton, created on the first stretch) puts that scale
into the bone's **skinning** instead, and into that of the descendants that hang from it outside
the chain (twist bones, whose positions are scaled too). The mesh looks as it did, and the next
bone of the chain and everything under it keep their shape. It is used for `lengthen`,
`arm_stretch` and `guided_stretch` (through `aim_bone`) and for the step 8 narrowing.

Where the scale goes (KIT-50, fork issue #86), bone by bone and frame by frame:

- **The bone's skin scale** (`Skeleton3D.set_bone_skin_scale()`, Godot 4.8) when the direction
  of the stretch is one of the bone's own axes, within 1° (`AXIS_ALIGNED`): a bone that points at
  the next one along +Y gets `Vector3(across, along, across)`. It is one engine call when the
  scale changes, and no skin is touched or duplicated. A twist bone turned about its parent's
  direction gets the same scale along its own axis.
- **The bind poses** otherwise, as before Godot 4.8 (KIT-38): the first time a bone needs it, the
  skins of the meshes deformed by the skeleton are **duplicated**, so two instances of a model do
  not share them, and the bone's binds are written again whenever its scale changes.
  `rest_skin(skin)` gives the original skin, with the bind poses as they came (the skin itself if
  it was not duplicated): use it to measure the mesh at rest (`GXDKPlayerAvatar` does for the
  forearm's radius). `GXDKBoneStretch.use_skin_scale = false` (static) sends every bone this way.

The API:

- `set_stretch(skel, bone, child, along)` and `set_thickness(skel, bone, child, across)`: the
  mesh's scale along the direction of `child` and around it; `reset(skel, bone)`;
  `get_stretch(skel, bone) -> Vector2(along, across)`.
- A bone that is no longer stretched gets its skin scale (or its bind poses) back the same frame,
  and from then on a call for it costs nothing.
- Not in the editor (`Engine.is_editor_hint()`): there it does nothing.

Limits:

- A bone up to 1° off its axis is scaled along the axis: the far end of its mesh ends up to
  `length × (along − across) × sin 1°` to the side of the next joint (1.3 mm for a 30 cm forearm
  at ×1.25). The mannequin's and the usual humanoid rigs' arm bones point exactly along +Y.
- It owns the skin scale of the bones it stretches. A game that writes its own on the avatar's
  arm or twist bones is overwritten while the arm is stretched (`use_skin_scale = false` avoids
  it).
- In the bind poses only the meshes the skeleton had when the skins were read are stretched; in
  the skin scale, every mesh of the skeleton, also one added later.

Options discarded: a uniform scale on the bone with the inverse on the hand thickens the arm with
the lengthening (×1.27 by default on the test mannequin, up to ×2); moving the hand without
lengthening the mesh leaves the forearm short and stretches the wrist's skin.
`tests/test_hand_shear` and `tests/test_bone_stretch` check it.

### What Godot 4.8 does with a bone's skin scale

Measured on 4.8-stable on 2026-12-13 with small skeletons built by code (the class reference says
little more than "does not affect bone children"); `tests/test_bone_stretch` keeps the checks the
kit relies on.

- **What it scales:** the renderer skins a bone's vertices with
  `global pose × scale(skin scale) × bind pose`: along the bone's own axes, about its origin. Read
  back with `RenderingServer.skeleton_bone_get_transform()` and measured on the rendered pixels
  with the Mobile, Forward+ and Compatibility renderers on the desktop (the three give the same).
  Headless there is nothing to read back.
- **Not inherited:** no bone moves or is scaled. The bone's and its children's global poses, and
  the children's skinning, stay as they were. So the caller still places the next bone
  (`aim_bone`) and `GXDKBoneStretch` scales the twist bones' positions. The engine's
  `BoneSpaceAdjuster3D` does that repositioning for every child of a bone with a skin scale; the
  kit does not use it (the IK already places the next bone), and one added to the avatar's
  skeleton with `use_bone_skin_scale_for_all_bones` would move those bones a second time.
- **It stays:** it is not part of the pose the skeleton undoes after its modifiers, so a scale
  written in `_process_modification()` is still there the next frame (a pose written there is
  not). `reset_bone_poses()` and `reset_bone_pose()` keep it unless called with `true`.
  `show_rest_only` and a disabled bone still show it, over the rest pose.
- **When it shows:** writing it updates the skeleton by itself; written in a modifier, it is in
  that same update.
- **Per skeleton:** it is not in the `Skin`. Two skeletons that share a skin do not share it.
- **`RetargetModifier3D.copy_bone_skin_scale`** (on by default) copies the source skeleton's skin
  scales to the mapped bones of its child skeletons every frame, over whatever was written there
  from outside; a modifier of the child skeleton runs after it and wins, which is the arms
  modifier's case. Unmapped bones are left alone. The avatar's skeleton is not under one.
  `GXDKBoneStretch` compares with the skeleton's value every frame, not with what it last wrote,
  so a scale someone else reset comes back.
- **On the Quest:** the skinning is the Mobile renderer's, the one read back on the desktop.
  Seeing a stretched arm on the headset is **pending validation in VR**.

Cost on the desktop, two arms whose stretch changes every frame (`test_bone_stretch`, headless,
per frame, bind poses → skin scale): the stretch calls 24-28 → 14-16 µs, and the skeleton's
update after them 15-17 → 6-7 µs (a `Skin` whose binds change makes the skeleton's update dearer).
Within the arms modifier's whole pass (about 400 µs) the difference is inside the run's noise.
The skins are no longer copied per avatar.

## Non-uniform scale and fingers

With the arm lengthened by scaling the bones (before #69), a finger's global pose carried a
numeric error and
`set_bone_global_pose` failed with "must be normalized" (the finger jumped and the log filled up).
That is why fingers are turned with `_rotate_bone_global`, which only sets the local rotation; it
stays as a safeguard.
