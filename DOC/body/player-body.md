# `GXDKPlayerAvatar`: modes, set-up and scale

> **When to read:** you put the avatar in a scene, change its mode or adjust its size.
> **Sources:** `body/gxdk_player_avatar.gd` (989 lines), `body/gxdk_avatar_measure.gd` (249: arm and
> hand lengths and their split into hand size and lengthening, the palm's references, the
> forearm's radius and the model's skeleton, measured at rest); KIT-41 and patch
> P36 for the one representation; P50 and KIT-56 for a rolled player.

## Modes

| `mode` | Value | What is seen |
|---|---|---|
| `GXDK_HANDS` | 0 | The GXDK hands, as always (default). |
| `IK_ARMS` | 1 | `arms_scene` on a **virtual torso** under the camera: shoulders `shoulder_drop` (0.27 m) below the eyes and `shoulder_back` (0.07 m) behind; the torso follows the head's yaw with `yaw_follow_speed`. All of it in the player's frame (the `CharacterBody3D`), so a body rolled around the gaze or upside down (zero g) keeps the shoulders under the head (P50, KIT-56). |
| `FULL_BODY` | 2 | `body_scene` standing on the player's floor, scaled to their eye height. The torso follows the head when the turn exceeds `torso_turn_threshold` (40°) and recentres slowly (`torso_recenter_speed`). |

- Changing `mode` in game rebuilds the avatar (deferred) and emits `mode_changed(mode)`.
- If the active model's hand profile has a `hand_skin` (`GXDKHandSkin`), the model's hand meshes
  get a copy with those skin weights when the model is built
  ([avatar fingers](fingers-and-grab.md#the-hands-skin-gxdkhandskin)).
- In the editor (`@tool`) the model is shown at rest. The model has no owner: it is not saved
  in the scene.

## One representation (KIT-41)

`mode` is the **one choice** of what is drawn: the GXDK hands, the arms or the body, never two of
them and never none (fork issues #74 and #75). It is one node with a selector, not a node per
representation: the three share the camera, the hands, the bone profile and the scale, a game
switches with one property, and saved scenes keep loading.

- Outside `GXDK_HANDS` the avatar asks the hands at `left_hand_path` and `right_hand_path` to stop
  drawing their own mesh and ghost hand with `GXDKCollisionHand.set_visuals_hidden_by(avatar, true)`
  (patch [P36](../changes/core-patches.md#p36--gxdkcollisionhand-a-hand-drawn-by-another-node)).
  The hand keeps collision, grabbing, grab poses, pointers, teleport, the wrist panel, hand
  tracking and every child node; only what the hand node itself draws goes.
- **Nothing the hand saves is written**: `show_hand_mesh` and `enable_ghost_hand` keep the value
  the scene or the game gave them, so the editor shows what the game shows without changing the
  scene, a hand the game hides stays hidden in `GXDK_HANDS`, and whatever writes those properties
  while the arms are drawn does not bring the GXDK hands back.
- It holds for both kinds of hand. A `GXDKAvatarCollisionHand` is also told in game
  (`external_representation`), which gives it the avatar's finger shapes
  ([collision hand](collision-hand.md)). A plain `GXDKCollisionHand` is hidden just the same, but
  the model only follows it: the avatar warns about what is missing.
- The GXDK hands are drawn again as soon as nothing replaces them: back in `GXDK_HANDS`, when the
  model of the chosen mode is missing or has no `Skeleton3D` (`get_active_mode()` says
  `GXDK_HANDS`, with a warning in the editor and in the log), and when the avatar leaves the tree
  or is freed. An avatar that comes back into the tree is built again.
- A hand that reaches its path after the avatar was built is taken (the avatar looks for it while
  a path finds nothing), and a hand that leaves the tree has the avatar built again. A hand freed
  in game is forgotten at once, before that rebuild (fork issue #77): the avatar, its arms and
  its floor rays no longer use it or its RID.
- **One avatar per pair of hands.** With two `GXDKPlayerAvatar` on the same hands, the first in
  tree order draws them and the other draws nothing and warns.
- In the editor the avatar checks its hands every frame: a hand whose script reloads forgets who
  draws it and builds its mesh again.
- The model the avatar builds carries the metadata `GXDKPlayerAvatar.MODEL_META`
  (`&"_gxdk_avatar_model"`), and each rebuild frees every child with it, not only the model it
  remembers. When the editor reloads the avatar's script (saving `gxdk_player_avatar.gd` or a
  script that extends it), the new script instance has forgotten its model, and the setters the
  editor restores build a new one: before, the old one stayed next to it, orphaned (fork issue
  #78). If nothing builds it (a reload of other kit scripts, or setters that do not run), the
  avatar notices in its next editor frame that its new instance has built nothing and builds
  the model again (fork issue #107): before RC15 it stayed without a skeleton until the scene was
  opened again, and the "GXDK Finger Poses" dock fell back to the GXDK hands.

Configuration warnings of `GXDKPlayerAvatar` (the yellow triangle in the scene dock):

| Warning | When |
|---|---|
| `IK_ARMS needs a model in arms_scene` / `FULL_BODY needs a model in body_scene` | The chosen mode has no model: the GXDK hands are drawn. |
| `arms_scene` / `body_scene` `has no Skeleton3D` | The model cannot follow the hands: the GXDK hands are drawn. |
| `camera_path finds no node` | No XR camera at the path. |
| `left_hand_path` / `right_hand_path` `finds no node`, `must be a GXDKCollisionHand`, `points to a hand set to the other side` | The path is empty or wrong, or the hand's `hand` property is the other side. |
| `left_hand_path and right_hand_path point to the same hand` | |
| `With arms or a body the hands should be GXDKAvatarCollisionHand` | Arms or a body on plain `GXDKCollisionHand`s: no finger collision of the model, controller fingers, hand profile or hand tracking palm. |
| `another GXDKPlayerAvatar (...) already draws these hands` | A second avatar on the same hands. |

## Set-up in a stage

1. Instance `gxdk_avatar_character_body_3d.tscn` (one per stage, named `Player`).
2. In `Player/XROrigin3D/GXDKPlayerAvatar` set `mode` and `arms_scene` and/or `body_scene`.
3. **Required in `.tscn` files with overrides inside the instance:** `[editable path="Player"]` at
   the end of the file. Without that line, the editor and `load()` work, but **exporting repacks
   the scene and drops the overrides** (no arms on the headset).
4. Code that looks for hands must accept `GXDKCollisionHand`; `is GXDKCollisionHand` already
   covers `GXDKAvatarCollisionHand`.

The avatar finds the nodes it reads every frame when it enters the tree: the player's body (the
first `CharacterBody3D` or `RigidBody3D` above it, else its parent), whose frame the full body
stands in, and the first `CollisionObject3D` above it, which its floor ray excludes. The
`GXDKPhysicalMovementHandler` beside it (its eye height) is looked for again when its parent's
children change (fork issue #85, `GXDKAvatarMeasure.player_nodes()` and `movement_handler()`).

## Properties

| Group | Property | Default | What it does |
|---|---|---|---|
| General | `bone_profile` | null | Optional `GXDKBoneProfile`; without it, auto-detection. |
| | `camera_path`, `left_hand_path`, `right_hand_path` | `../XRCamera3D`, `../LeftCollisionHand`, `../RightCollisionHand` | The XR camera and the two hands this avatar draws. Changing one rebuilds the avatar. |
| | `model_forward` | (0, 0, 0) | The model's forward; 0 = deduce it from the feet (or +Z). |
| | `cast_shadows` | false | Avatar shadow; can be changed in game. In `FULL_BODY` the hidden head casts a shadow without being seen (`SHADOWS_ONLY`, KIT-13). Whatever the model brings without a shadow stays without one. |
| Arms | `shoulder_drop`, `shoulder_back` | 0.27 / 0.07 m | Virtual torso. |
| | `arms_scale` | 1.0 | Scale without calibration. |
| | `player_arm_length` | 0 | Real shoulder→wrist (m). With > 0 and `scale_by_arm_length`, it replaces `arms_scale`. |
| | `scale_by_arm_length` | true | Off: calibration does not scale (stylised models). |
| | `player_hand_length` | 0 | Wrist→middle finger tip (m); 0 = `hand_ratio` × arm. |
| | `hand_ratio` | 0.30 | Hand/arm of an adult; less leaves the hand thinner. 0 = scale the whole model. |
| | `max_arm_lengthen` | 1.6 | Cap of the arm and forearm lengthening. |
| | `arms_hand_scale` | 1.0 | Uniform scale of the hands on top of the arms model's (0.5-2.0), about the palm's centre; changes live (fork issue #70). |
| | `yaw_follow_speed` | 6.0 | 1/s. |
| Full body | `body_hand_scale` | 1.0 | Uniform scale of the full body's hands, palm and fingers (0.5-2.0), for models with oversized or undersized hands; the palm stays on the grab, without shear ([hand size](full-body.md#hand-size-fork-issue-70)). |
| | `match_eye_height` | true | The avatar's eyes at the player's (scale 0.8–1.3). |
| | `player_eye_height` | 0 | 0 = the one of `GXDKPhysicalMovementHandler`, or the highest measured. |
| | `torso_turn_threshold`, `torso_recenter_speed` | 40°, 0.6 | |
| | `hide_head` | true | Splits the head into a separate mesh that is not drawn ([KIT-13](full-body.md#hidden-head-kit-13)). |
| | `hide_neck` | true | Also hides the neck (cut flush with the shoulders). |
| | `head_cut_weight` | 0.5 | Average weight on head and neck from which a triangle is hidden. |
| | `floor_mask` | 1 | Ray to the real floor (the GXDK body floats or sinks a few cm). |
| | `posture` | `STANDING` | `STANDING`, `SEATED` or `AUTO` ([seated](full-body.md#seated-kit-14)). |
| | `seated_eye_ratio`, `seated_min_ratio` | 0.85 / 0.55 | `AUTO`: eye height band (fraction of the standing one) that counts as seated. |
| | `seated_detect_time` | 1.5 s | `AUTO`: time in that band before sitting down. |
| | `seat_recenter_distance` | 0.45 m | Seated, the seat only moves if the head goes further. |

## Arm scale

With a long calibrated arm, scaling the whole model gave **giant hands**. That is why, in
`IK_ARMS`, the requested scale is split:

- **model scale** (`get_hands_scale()`): makes the hand measure `player_hand_length` or
  `hand_ratio` × arm;
- **lengthening** (`GXDKArmsModifier3D.lengthen`, up to `max_arm_lengthen`): arm and forearm grow
  lengthwise, without getting thicker, up to the requested length. The mesh is lengthened through
  the bones' skin scale ([`GXDKBoneStretch`](ik-arms.md#lengthening-without-shear-gxdkbonestretch)),
  so the hand keeps its shape.

Example: an avatar with a 60 cm calibrated arm gave scale 1.41 and lengthening
×1.21. A model with big hands and short arms stays at the ×1.6 cap and looks deformed: in that
case, turn off `scale_by_arm_length`, set `arms_scale` by hand and `max_arm_lengthen = 1`
.

The calibrated arm is measured by `GXDKBodyCalibration` and passed here with `apply_targets` or
`GXDKBodyMeasurements.apply_to()` ([calibration](calibration.md)).

`get_arms_scale()` gives the total scale; `get_model_scale()`, the model's in any mode.

On top of that, `arms_hand_scale` (and `body_hand_scale` in `FULL_BODY`) scales only the hands,
uniformly and about the palm's centre: for a model whose hands are out of proportion with its own
arms. `get_hand_scale()` gives the active one ([hand size](full-body.md#hand-size-fork-issue-70)).

## Public API

| Method or signal | Returns |
|---|---|
| `get_model()`, `get_skeleton()` | Active model and skeleton (null in `GXDK_HANDS`). |
| `get_head_meshes()` | Geometries of the hidden head in `FULL_BODY` (empty without `hide_head`). |
| `gesture(side, &"recoil" \| &"press", strength)` | Recoil with the open palm, or palm pressed. |
| `get_forearm_frame(side)` | Forearm frame in the world: origin at the wrist, −Z from the elbow to the wrist, +Y towards the back of the hand. |
| `get_hand_frame(side)` | Frame of the avatar's palm with the gestures (origin at the centre, Y towards the fingers, X towards the index). |
| `get_hand_scale()` | `body_hand_scale` in `FULL_BODY`, `arms_hand_scale` in `IK_ARMS`, 1 with the GXDK hands. |
| `rebuild()` | Builds the model again on the next frame, as a change of `mode` or of its scene does (the finger pose dock's **Rebuild model**). |
| `get_fingertip(side, finger = 1)` | Tip of a finger of the avatar (0 thumb, 1 index … 4 little) in the world, after the IK and the fingers: origin at the tip, basis of the last phalanx. Null without arms or that finger. `GXDKFingertipTouch` follows the index. |
| `get_elbow(side)` | Elbow of the last IK, or null. |
| `get_forearm_radius(side, up_to, percentile)` | Forearm thickness measured on the mesh at rest. |
| signal `forearms_placed` | After each frame's IK: the moment to read the frames. |
| signal `mode_changed(mode)` | |
| `is_seated()`, signal `seated_changed(seated)` | Whether the full body is seated, and when it changes. |

`side`: 0 left, 1 right. To mount pieces use these frames, **never a `BoneAttachment3D`** (the
model is created in game and has no owner).

## Reading the avatar's bones

The arms and body are placed by `SkeletonModifier3D`s (`GXDKArmsModifier3D`,
`GXDKFullBodyModifier3D`), which run when the skeleton updates and leave their pose only until the
next update. **Outside the skeleton's `skeleton_updated` signal, `Skeleton3D.get_bone_global_pose()`
returns the pose before the IK** (the rest or animation pose), not the one the player sees: game
code that reads a hand or finger bone from `_process()` gets the wrong place (#54).

- The frames above (`get_hand_frame()`, `get_forearm_frame()`, `get_elbow()`, `get_fingertip()`)
  are kept by the modifier after its pass and can be read at any time: in `_process()` they are
  the last pass's.
- For any other bone, read it in `skeleton_updated` (after every modifier) or in
  `forearms_placed` (after the arms). The skeleton changes when the mode or the model changes:
  connect again on `mode_changed`.

```gdscript
@export var avatar: GXDKPlayerAvatar
var _skeleton: Skeleton3D
var right_hand_pose := Transform3D()  # world, after the IK


func _ready() -> void:
	avatar.mode_changed.connect(func(_mode: GXDKPlayerAvatar.Mode) -> void: _listen())
	_listen()


func _listen() -> void:
	if _skeleton and is_instance_valid(_skeleton):
		_skeleton.skeleton_updated.disconnect(_read_bones)
	_skeleton = avatar.get_skeleton()  # null in GXDK_HANDS
	if _skeleton:
		_skeleton.skeleton_updated.connect(_read_bones)


func _read_bones() -> void:
	var bone := _skeleton.find_bone("RightHand")  # the model's own bone name
	if bone >= 0:
		right_hand_pose = _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
```

The bone names are the model's ([models and bones](models-and-bones.md)). The test bench reads
bones the same way (`read_bones()` in `tests/gxdk_test_bench.gd`).
