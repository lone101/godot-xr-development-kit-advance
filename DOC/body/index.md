# Body extension (`body/`) — index

A module that replaces GXDK's loose hands with **full arms with IK** or a **full body** of any
humanoid, without editing GXDK. It keeps the physics, grabbing, pointer and signals of the GXDK
hands: the avatar only changes what is seen, and the physical hand adapts to it.

- **Code:** `body/` of this repository, which in a project ends up in
  `res://addons/gxdk_advance/body/` (KIT-03): 18 scripts (about 6,700 lines with
  headers), `gxdk_avatar_character_body_3d.tscn` and 4 finger poses in `body/poses/`. No
  `plugin.cfg` of its own: it comes with the GXDK plugin and nothing else has to be enabled.
- **API** in English with the `GXDK` prefix (KIT-04), since 2026-11-28. Its decisions are in
  [decisions.md](../changes/decisions.md).

| File | Contents | Read it if… |
|---|---|---|
| [architecture.md](architecture.md) | Classes, tree of `gxdk_avatar_character_body_3d.tscn`, what happens every frame and why it works without touching GXDK. | It is your first time with the extension. |
| [player-body.md](player-body.md) | `GXDKPlayerAvatar`: modes, set-up in a stage, scale (arms, hands: `arms_hand_scale`, `body_hand_scale`), calibration, public frames, reading bones after the IK (`skeleton_updated`). | You put the avatar in a scene, scale it or read its bones from code. |
| [calibration.md](calibration.md) | `GXDKBodyCalibration` and `GXDKBodyMeasurements`: measuring eye height, arm and arm span, step-by-step signals, saving and applying to the avatar (KIT-11). | You make a game's calibration screen or scale the avatar to the real player. |
| [collision-hand.md](collision-hand.md) | `GXDKAvatarCollisionHand`: external representation, palm frame, avatar shapes, attachments, controller hand. | You touch the physical hand or a custom grab. |
| [ik-arms.md](ik-arms.md) | `GXDKArmsModifier3D` (the 8 steps), `GXDKArmPose` (where the elbow points, shoulder and forearm twist, KIT-42), `GXDKTwoBoneIK` (soft reach) and `GXDKBoneStretch` (lengthening through the bones' skin scale, without shearing the hand, and what Godot 4.8 does with a skin scale, KIT-50). | The avatar's elbows, shoulders, wrists or fingers come out wrong, or the hand looks skewed. |
| [full-body.md](full-body.md) | `GXDKFullBodyModifier3D`: head, torso, legs and steps (hips that go down for the feet, knees over the feet); the hands' size (`body_hand_scale`, #70); the head hidden by splitting its mesh (`GXDKHeadMeshSplitter`, KIT-13); seated (KIT-14). | You touch the full body mode, or its hands look too big or too small. |
| [forearm-collision.md](forearm-collision.md) | `GXDKForearmCollision`: the kinematic lever on the elbow. | The forearm goes through things or brakes oddly. |
| [fingers-and-grab.md](fingers-and-grab.md) | Fingers copied from GXDK, `GXDKControllerFingersModifier3D` (each finger's curl with trigger, grip, touches and proximity; OpenXR actions), contact, `GXDKShapeGrabPoint`, handles and knobs, a profile per hand model (`GXDKHandProfile`: poses, roll, copy from rest for hooked thumbs, thumb up, fingers set apart per controller state), the hand's skin weights computed again (`GXDKHandSkin`). | The fingers or the grab do not look natural. |
| [models-and-bones.md](models-and-bones.md) | `GXDKBoneProfile`, model requirements and how to add a new one. | You add an avatar or bone detection fails. |
| [arm-attachments.md](arm-attachments.md) | Mounting weapons or tools on the forearm and hand: `forearm_guide`, `hand_covered`, thickness. | You make an arm cannon, a glove or a bracer. |
| [testing-and-debugging.md](testing-and-debugging.md) | Headless tests (the kit's in `tests/`), symptoms and causes. | Something looks wrong and you do not know why. |
