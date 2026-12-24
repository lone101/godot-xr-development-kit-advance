---
name: gxdk-avatar
description: Give the player arms or a body in a game with GXDK Advance (the kit's body/ folder) — GXDKPlayerAvatar with the GXDK_HANDS, IK_ARMS and FULL_BODY modes, full body standing, seated or automatic, hidden head and shadow, arm scale, controller fingers (GXDKControllerFingersModifier3D) and per-model finger profiles (GXDKHandProfile), shape grab (GXDKShapeGrabPoint), forearm collision and height and arm calibration (GXDKBodyCalibration, GXDKBodyMeasurements). Use it when setting up the player with an avatar, changing the arms or body model, making the calibration screen, or if the avatar's elbows, shoulders, fingers, head or scale look wrong.
---

# Player avatar and body (`body/`)

Paths from the game's root: the kit is in `addons/gxdk_advance/` (below, `<kit>`). The
body extension is in `<kit>/body/` and comes with the GXDK plugin, without a plugin of its own.
Start with `<kit>/DOC/body/index.md`; from there, only the page you need.

## Set-up in a stage

1. Instance `res://addons/gxdk_advance/body/gxdk_avatar_character_body_3d.tscn` (one
   per stage, named `Player`) instead of `gxdk_character_body_3d.tscn`.
2. In `Player/XROrigin3D/GXDKPlayerAvatar`, set `mode` (`GXDK_HANDS`, `IK_ARMS` or `FULL_BODY`) and
   `arms_scene` and/or `body_scene`. `mode` is the one choice of what is drawn (KIT-41): with arms
   or a body the GXDK hands hide their mesh and ghost hand, in the editor too, and keep collision,
   grabbing and pointers. Do not write the hands' `show_hand_mesh` or `enable_ghost_hand` to hide
   them, and keep one `GXDKPlayerAvatar` per player. If the model of the requested mode is missing
   (or has no `Skeleton3D`), the GXDK hands are drawn and the node shows a configuration warning.
3. **Essential:** if you change properties inside the instance, the stage's `.tscn` must end with
   `[editable path="Player"]`. Without that line the editor works, but **exporting drops the
   changes** and there are no arms on the headset.
4. The game's code that looks for hands must check `is GXDKCollisionHand`: that already includes
   `GXDKAvatarCollisionHand`.

Properties, scale and API: `<kit>/DOC/body/player-body.md`. Model requirements (humanoid in metres,
facing +Z, shoulder cut closed): `<kit>/DOC/body/models-and-bones.md`.

## Most asked

| I want… | How | Where to read |
|---|---|---|
| A seated body | `posture = SEATED` if the game knows it, or `AUTO` (eyes between 0.55 and 0.85 of the standing height for 1.5 s); signal `seated_changed` | `full-body.md#seated-kit-14` |
| Not to see my own head | `hide_head` / `hide_neck` (on by default); with `cast_shadows` the shadow keeps the head | `full-body.md#hidden-head-kit-13` |
| Arms sized to the player | `player_arm_length` or calibration; with stylised models, `scale_by_arm_length = false` | `player-body.md` |
| Hands too big or too small for the model (full body) | `body_hand_scale` (1 = the model's; in `IK_ARMS`, `arms_hand_scale`): the hand is scaled uniformly about the palm's centre, which stays on the grab; fingertip, finger contact, hand shapes and grab clearances follow. Changes live | `full-body.md#hand-size-fork-issue-70` |
| To measure height and arms | A `GXDKBodyCalibration` node: `start()`, signals `step_started`, `countdown`, `finished(measurements)`, `cancelled(reason)`; save the `GXDKBodyMeasurements` with `ResourceSaver` and apply it with `apply_to()` or `apply_targets` | `calibration.md` |
| Fingers that follow the controller | `GXDKControllerFingersModifier3D` does it by itself with trigger, grip, touches and proximity | `fingers-and-grab.md` |
| Fingers that close well on this model (twisted or hooked thumb, fingers into the palm) | In the editor, the **GXDK Finger Poses** dock: press **Focus view** to look at the model's hands (not the controllers'), edit the final poses on this hand with the sliders or the handles on each phalanx (the thumb also has a twist and "Copy from rest"), check, apply and save a `GXDKHandProfile`; reference it in `arms_hand_profile` / `body_hand_profile` | `fingers-and-grab.md#6--a-profile-per-hand-model-gxdkhandprofile`, `<kit>/DOC/features/finger-pose-manual.md` |
| The model's hand mesh pinches between the fingers or gets thinner where they bend | In the same dock, **Skin > Recompute**: new skin weights for the hand from its finger bones (`GXDKHandSkin`), previewed on the poses; **Save as…** puts them in a file of the game used by the profile (`GXDKHandProfile.hand_skin`). The imported model is not changed. A helper with limits (joined fingers can crease between them): compare with Preview off before saving. | `fingers-and-grab.md#the-hands-skin-gxdkhandskin`, `<kit>/DOC/features/finger-pose-manual.md` |
| The hand to fit an object's shape | `GXDKShapeGrabPoint` (box, cylinder or sphere) instead of `GXDKGrabPoint` | `fingers-and-grab.md` |
| The forearm not to go through tables | `GXDKForearmCollision` (already in the scene) | `forearm-collision.md` |
| A weapon or tool on the arm | `forearm_guide`, `hand_covered` | `arm-attachments.md` |
| To touch panels and buttons with the visible finger | A `GXDKFingertipTouch` on each hand follows the avatar's index tip by itself; raise the `GXDKPressButton`s' `stop_margin` to about 0.016 (the avatar's finger is thicker) | skill `gxdk-player` |
| Elbows, shoulders or knees that look wrong | The arms modifier's `elbow_follow` (1 = from where the hand is; 0 = fixed `elbow_direction`), `shoulder_raise`, `shoulder_reach`, `reach_softness`, `forearm_twist_limit`; the full body's `leg_reach`, `max_hip_drop`, `leg_softness`, `step_lead`, `knee_direction`. Both are children of the avatar's skeleton, not in the inspector | `ik-arms.md`, `full-body.md` |
| To read a hand or finger bone in code | Read it in the skeleton's `skeleton_updated`: elsewhere `get_bone_global_pose()` gives the pose before the IK | `player-body.md` |

All the pages in the table are in `<kit>/DOC/body/`.

## Usual mistakes

- **No arms on the headset but there are in the editor:** `[editable path="Player"]` is missing.
- **"Flattened" arm next to the shoulder:** it is the model's open cut, not the IK. Close it.
- **Shoulders beside the head with the player rolled or upside down (zero g):** update the kit;
  since P50 (fork issue #94) `IK_ARMS` works in the player's frame, the `CharacterBody3D`, as
  `FULL_BODY` already did. Rotate that body, not the `XROrigin3D` or the avatar, and turn
  `GXDKLocomotionHandler` off while flying so it does not upright it again.
- **Black blotches in one eye with shadows:** the kit no longer scales the head bone (KIT-13); if
  the game does, remove it.
- **A bone read from code is at the rest pose, not where the hand is:** outside the avatar
  skeleton's `skeleton_updated`, `get_bone_global_pose()` gives the pose before the IK. Read bones
  in that signal (reconnect on `mode_changed`, the skeleton changes) or use
  `get_hand_frame()`, `get_forearm_frame()`, `get_elbow()` and `get_fingertip()`, which can be read
  any time. Example: `<kit>/DOC/body/player-body.md#reading-the-avatars-bones`.

  ```gdscript
  func _read_bones() -> void:  # connected to avatar.get_skeleton().skeleton_updated
  	var skel := avatar.get_skeleton()
  	var hand := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("RightHand"))
  ```
- **`GXDKFingerPoses` poses were made for the GXDK hand:** on the avatar they may end slightly
  apart or sunk. For the avatar, `GXDKShapeGrabPoint`.
- **The avatar's thumb pad faces the wrong way or the fingers sink into the palm:** the model's
  bones are rolled differently. Make a `GXDKHandProfile` for it with the GXDK Finger Poses dock
  (thumb roll and poses) instead of editing the kit's `GXDKFingerPoses`.
- **The avatar's thumb folds into a hook, dragging the skin of its base:** its rest is far from the
  GXDK thumb's, so copying the direction turns it too much. In the dock, raise the thumb's **Copy
  from rest** (`GXDKHandProfile.thumb_rest_relative`; the proposal does it when the thumb rests more
  than 10° off) and fine-tune with the poses' **Twist (opposition)**
  (`thumb_metacarpal_twist`). Example: `<kit>/DOC/body/fingers-and-grab.md#the-hooked-thumb-copy-from-rest`.
- **A thumbs up with the grip pressed:** give the profile a `thumb_up_pose` (the dock's "Thumb up"
  final pose, applied). It only lifts on controllers with a thumb proximity sensor
  (`thumb_proximity` in the action map).
- **A finger different in one controller state only** (the index curled with the thumb up, the
  middle lifted with the index on the trigger): edit that finger in that final pose of the dock;
  it is set apart there (`GXDKHandProfile.state_poses`, since RC15) and the pose it inherited
  from does not change. **Inherit** puts it back. Before RC15 it edited the pose it came from.
- **The dock edits the GXDK hands instead of the model, or "has a model but has not built it":**
  press **Rebuild model** (or `avatar.rebuild()`); selecting the player's root proposes
  **Edit <avatar>**. When applying into an existing profile file, only the applied pose changes
  in it and a `<file>.<date>.bak` copy is kept.
- Symptoms and causes: `<kit>/DOC/body/testing-and-debugging.md`. What has only been tested without
  a headset is in `<kit>/DOC/changes/decisions.md#pending-validation-on-the-headset`.
