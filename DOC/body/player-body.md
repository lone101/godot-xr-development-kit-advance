# `GXDKPlayerAvatar`: modes, set-up and scale

> **When to read:** you put the avatar in a scene, change its mode or adjust its size.
> **Sources:** `body/gxdk_player_avatar.gd` (924 lines).

## Modes

| `mode` | Value | What is seen |
|---|---|---|
| `GXDK_HANDS` | 0 | The GXDK hands, as always (default). |
| `IK_ARMS` | 1 | `arms_scene` on a **virtual torso** under the camera: shoulders `shoulder_drop` (0.27 m) below the eyes and `shoulder_back` (0.07 m) behind; the torso follows the head's yaw with `yaw_follow_speed`. |
| `FULL_BODY` | 2 | `body_scene` standing on the player's floor, scaled to their eye height. The torso follows the head when the turn exceeds `torso_turn_threshold` (40°) and recentres slowly (`torso_recenter_speed`). |

- If the model of the requested mode is missing, it warns and falls back to `GXDK_HANDS`.
- Changing `mode` in game rebuilds the avatar (deferred) and emits `mode_changed(mode)`.
- Outside `GXDK_HANDS`, the GXDK hands are hidden (`external_representation`) but keep collision,
  grabbing and pointer.
- If the active model's hand profile has a `hand_skin` (`GXDKHandSkin`), the model's hand meshes
  get a copy with those skin weights when the model is built
  ([avatar fingers](fingers-and-grab.md#the-hands-skin-gxdkhandskin)).
- In the editor (`@tool`) the model is shown at rest, and the GXDK hands are hidden with
  `preview_external()` without changing saved properties. The avatar checks it every editor frame
  and the hand remembers it, so they stay hidden when a hand builds its mesh again, its script
  reloads or the scene is reopened (fork issue #74). The model has no owner: it is not saved
  in the scene.

## Set-up in a stage

1. Instance `gxdk_avatar_character_body_3d.tscn` (one per stage, named `Player`).
2. In `Player/XROrigin3D/GXDKPlayerAvatar` set `mode` and `arms_scene` and/or `body_scene`.
3. **Required in `.tscn` files with overrides inside the instance:** `[editable path="Player"]` at
   the end of the file. Without that line, the editor and `load()` work, but **exporting repacks
   the scene and drops the overrides** (no arms on the headset).
4. Code that looks for hands must accept `GXDKCollisionHand`; `is GXDKCollisionHand` already
   covers `GXDKAvatarCollisionHand`.

## Properties

| Group | Property | Default | What it does |
|---|---|---|---|
| General | `bone_profile` | null | Optional `GXDKBoneProfile`; without it, auto-detection. |
| | `camera_path`, `left_hand_path`, `right_hand_path` | `../XRCamera3D`, `../LeftCollisionHand`, `../RightCollisionHand` | |
| | `model_forward` | (0, 0, 0) | The model's forward; 0 = deduce it from the feet (or +Z). |
| | `cast_shadows` | false | Avatar shadow; can be changed in game. In `FULL_BODY` the hidden head casts a shadow without being seen (`SHADOWS_ONLY`, KIT-13). Whatever the model brings without a shadow stays without one. |
| Arms | `shoulder_drop`, `shoulder_back` | 0.27 / 0.07 m | Virtual torso. |
| | `arms_scale` | 1.0 | Scale without calibration. |
| | `player_arm_length` | 0 | Real shoulder→wrist (m). With > 0 and `scale_by_arm_length`, it replaces `arms_scale`. |
| | `scale_by_arm_length` | true | Off: calibration does not scale (stylised models). |
| | `player_hand_length` | 0 | Wrist→middle finger tip (m); 0 = `hand_ratio` × arm. |
| | `hand_ratio` | 0.30 | Hand/arm of an adult; less leaves the hand thinner. 0 = scale the whole model. |
| | `max_arm_lengthen` | 1.6 | Cap of the arm and forearm lengthening. |
| | `yaw_follow_speed` | 6.0 | 1/s. |
| Full body | `match_eye_height` | true | The avatar's eyes at the player's (scale 0.8–1.3). |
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
  the skin ([`GXDKBoneStretch`](ik-arms.md#lengthening-without-shear-gxdkbonestretch)), so the hand
  keeps its shape.

Example: an avatar with a 60 cm calibrated arm gave scale 1.41 and lengthening
×1.21. A model with big hands and short arms stays at the ×1.6 cap and looks deformed: in that
case, turn off `scale_by_arm_length`, set `arms_scale` by hand and `max_arm_lengthen = 1`
.

The calibrated arm is measured by `GXDKBodyCalibration` and passed here with `apply_targets` or
`GXDKBodyMeasurements.apply_to()` ([calibration](calibration.md)).

`get_arms_scale()` gives the total scale; `get_model_scale()`, the model's in any mode.

## Public API

| Method or signal | Returns |
|---|---|
| `get_model()`, `get_skeleton()` | Active model and skeleton (null in `GXDK_HANDS`). |
| `get_head_meshes()` | Geometries of the hidden head in `FULL_BODY` (empty without `hide_head`). |
| `gesture(side, &"recoil" \| &"press", strength)` | Recoil with the open palm, or palm pressed. |
| `get_forearm_frame(side)` | Forearm frame in the world: origin at the wrist, −Z from the elbow to the wrist, +Y towards the back of the hand. |
| `get_hand_frame(side)` | Frame of the avatar's palm with the gestures (origin at the centre, Y towards the fingers, X towards the index). |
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
