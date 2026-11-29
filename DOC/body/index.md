# Body extension (`body/`) — index

A module that replaces GXDK's loose hands with **full arms with IK** or a **full body** of any
humanoid, without editing GXDK. It keeps the physics, grabbing, pointer and signals of the GXDK
hands: the avatar only changes what is seen, and the physical hand adapts to it.

- **Code:** `body/` of this repository, which in a project ends up in
  `res://addons/godot-xr-development-kit/body/` (KIT-03): 12 scripts (about 4,000 lines with
  headers), `gxdk_avatar_character_body_3d.tscn` and 4 finger poses in `body/poses/`. No
  `plugin.cfg` of its own: it comes with the GXDK plugin and nothing else has to be enabled.
- **Origin:** `addons/gxdk_cuerpo_xr/` of *the game*, brought on 2026-11-28 with an
  English API (KIT-04). The game still has its own copy: the old names and what changes when
  migrating are in [game-migration.md](game-migration.md).
- **Source decisions:** DEC-108 (design), DEC-132 (calibration), DEC-143 (calibrated scale),
  DEC-149 (forearm), DEC-199, DEC-204 and DEC-206 (fingers and grab), DEC-208 (pieces on the arm)
  and DEC-213 (arms without calibration). Summary in [decisions.md](../changes/decisions.md).

| File | Contents | Read it if… |
|---|---|---|
| [architecture.md](architecture.md) | Classes, tree of `gxdk_avatar_character_body_3d.tscn`, what happens every frame and why it works without touching GXDK. | It is your first time with the extension. |
| [player-body.md](player-body.md) | `GXDKPlayerAvatar`: modes, set-up in a stage, scale, calibration, public frames. | You put the avatar in a scene or scale it. |
| [calibration.md](calibration.md) | `GXDKBodyCalibration` and `GXDKBodyMeasurements`: measuring eye height, arm and arm span, step-by-step signals, saving and applying to the avatar (KIT-11). | You make a game's calibration screen or scale the avatar to the real player. |
| [collision-hand.md](collision-hand.md) | `GXDKAvatarCollisionHand`: external representation, palm frame, avatar shapes, attachments, controller hand. | You touch the physical hand or a custom grab. |
| [ik-arms.md](ik-arms.md) | `GXDKArmsModifier3D` (the 8 steps) and `GXDKTwoBoneIK`. | The avatar's elbows, shoulders, wrists or fingers come out wrong. |
| [full-body.md](full-body.md) | `GXDKFullBodyModifier3D`: head, torso, legs and steps; the head hidden by splitting its mesh (`GXDKHeadMeshSplitter`, KIT-13); seated (KIT-14). | You touch the full body mode. |
| [forearm-collision.md](forearm-collision.md) | `GXDKForearmCollision`: the kinematic lever on the elbow. | The forearm goes through things or brakes oddly. |
| [fingers-and-grab.md](fingers-and-grab.md) | Fingers copied from GXDK, `GXDKControllerFingersModifier3D` (each finger's curl with trigger, grip, touches and proximity; OpenXR actions), contact, `GXDKShapeGrabPoint`, handles and knobs. | The fingers or the grab do not look natural. |
| [models-and-bones.md](models-and-bones.md) | `GXDKBoneProfile`, model requirements and how to add a new one. | You add an avatar or bone detection fails. |
| [arm-attachments.md](arm-attachments.md) | Mounting weapons or tools on the forearm and hand: `forearm_guide`, `hand_covered`, thickness. | You make an arm cannon, a glove or a bracer. |
| [testing-and-debugging.md](testing-and-debugging.md) | Headless tests (the kit's in `tests/` and the game's), symptoms and causes. | Something looks wrong and you do not know why. |
| [game-migration.md](game-migration.md) | Rename table (game → kit), defaults that change and steps for the game to use `body/`. | You move the game (or another project with `gxdk_cuerpo_xr`) to the kit's version. |
