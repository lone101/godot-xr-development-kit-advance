# Full body: `GXDKFullBodyModifier3D`

> **When to read:** you touch `FULL_BODY` (head, torso, legs, steps).
> **Sources:** `body/gxdk_full_body_modifier3d.gd` (457 lines), `body/gxdk_head_mesh_splitter.gd`
> and `GXDKPlayerAvatar._hide_head()`; KIT-13; `GXDKPlayerAvatar.body_hand_scale` and
> `GXDKArmsModifier3D.hand_scale` (fork issue #70).

`GXDKPlayerAvatar` creates it in `FULL_BODY`, before `GXDKArmsModifier3D`. `GXDKPlayerAvatar` puts
the model's root on the real floor under the head (ray with `floor_mask`), with the torso's yaw
and scaled to the eye height. Reach it with
`avatar.get_skeleton().get_node("GXDKFullBodyModifier3D")`.

## Every frame

1. **Torso:** the head goes to the camera (the eyes, `eye_offset`, relative to the head bone); the
   hips, below it (they go down when crouching); spine and neck bend to reach. `tilt_share` (0.6)
   is the part of the lean the spine absorbs and `spine_twist` (0.4), the part of the head's turn
   spread along it.
2. **Legs:** `GXDKTwoBoneIK` towards planted feet (ray to the floor). A foot steps if it gets
   further than `step_threshold` (22 cm), turns more than `foot_turn_threshold` (35°) or stays
   still in a bad place. Both never step at once (`step_duration` 0.22 s, `step_height` 7 cm,
   `stance_width` 22 cm, `knee_direction`). Without a floor (flying, falling) they hang at rest.
   Since fork issue #76:
   - The hips go down as much as the planted feet need to stay within `leg_reach` (0.97) of the
     legs' length, up to `max_hip_drop` (6 cm), eased at `hip_drop_speed` (0.6 m/s). Before, a
     foot away from under the hip did not reach the floor and dragged with the body.
   - The knee straightens softly near full extension (`leg_softness`, 4 %,
     [`GXDKTwoBoneIK.solve`](ik-arms.md#gxdktwoboneik)) and points over its own foot
     (`knee_direction` turned with the foot), which turns along its step.
   - Walking, a step lands `step_lead` (0.3 s) of the body's velocity ahead, so the feet keep up
     with it.
3. **Seated** (`seated`, set by `GXDKPlayerAvatar` from `posture`): hips on the seat and legs bent
   in front ([seated](#seated-kit-14)).

Steps, the hip drop and the body's velocity advance with the engine's delta
(`_process_modification_with_delta()`, capped at 0.1 s; fork issue #81), not the wall clock: they
follow `Engine.time_scale` and give the same result on the test bench's simulated time.

The bones (hips, head, spine and each leg's) are indices resolved in `configure()`, together with
the rests the frame reads (hips, head, hip joints and feet, global, and the spine's local
rotations), and each foot's state is a small `Foot` object instead of a dictionary (fork issue
#85, KIT-49; the same output bit for bit, `tests/test_body_caches`). A model's rest changed at
runtime is seen when the avatar is built again.

The modifier does not touch the head's scale: `GXDKPlayerAvatar` hides it when mounting the model.

Measured in `tests/test_full_body_motion` with the mannequin (walking, sidestepping, turning,
crouching, leaning), before → after #76:

- **Walking forwards:** no step landed, and both feet were in the air for 178 frames → 12 steps.
- **Walking sideways:** a planted foot slid up to 2.8 cm per frame → 0.01 cm.
- **Turning on the spot:** the knee was 36° from its foot → 7°.
- **Crouching:** the feet went 1.6 cm under the floor → 0.1 cm.
- **Knee jumps:** up to 5.3 cm per frame more than its ankle → 2 cm.

The chest does not follow the hands: reaching 0.5 m further in front stretches the arms to about
twice their length. Pending.

## Hand size (fork issue #70)

In `FULL_BODY` the whole body is one model, scaled to the eye height: a model with oversized (or
undersized) hands could not be corrected from the game. `GXDKPlayerAvatar.body_hand_scale`
(default 1.0, range 0.5-2.0) scales the hands of the full body, palm and fingers, on top of the
model's scale. `get_hand_scale()` gives the one that applies to the active mode.

How it works (`GXDKArmsModifier3D.hand_scale`, set by the avatar):

- The **hand bone gets a uniform scale**. A uniform scale passes on to the fingers without
  shearing them, whatever the wrist's bend: the shear of fork issue #69 came from a non-uniform
  scale (an arm lengthened) inherited by a turned child, and nothing here is non-uniform.
- The hand is scaled **about the palm's centre**, which stays on the GXDK hand's palm: the wrist
  moves back (or forward) along the palm, the grab does not. The bone's frame in its palm frame
  is scaled once, when the value changes; nothing is computed again per frame.
- What reads the hand's pose follows by itself: the fingertip (`get_fingertip()`, so
  `GXDKFingertipTouch`), the finger contact rays and the palm and phalanx shapes given to the
  physical hand (`set_avatar_shapes()`), the copy of the GXDK fingers (it copies directions, not
  lengths) and the `GXDKHandProfile` poses and rolls (rotations).
- The physical hand gets `GXDKAvatarCollisionHand.palm_scale` with the same value: the distances
  from the palm's centre to a surface (`palm_clearance`, `get_palm_pose_on()`'s `clearance`, so
  `GXDKShapeGrabPoint` and `GXDKHandle`) grow with it, because a bigger palm is thicker and would
  sink into what it holds.
- It changes live, without building the model again.
- Since RC14 the avatar's palm lands on the GXDK palm whatever the model's scale (before, the
  hand bone's offset from the palm was taken in skeleton units as if they were metres: 1.4 mm off
  in `FULL_BODY` and 10.4 mm in `IK_ARMS` with the mannequin; [IK arms](ik-arms.md#the-8-steps-per-side-and-frame),
  step 1). Without that, scaling the hand would have scaled the error too.

In `IK_ARMS` the same thing is `arms_hand_scale` ([player body](player-body.md#arm-scale)), on top
of `hand_ratio` / `player_hand_length`, which already size the arms model's hand.

Not covered: the editor's preview of the model (it shows the rest pose, without the arms modifier)
and `hand_covered` (the covered hand shrinks to `covered_hand_scale` whatever the hand scale).

Tested without a headset in `tests/test_hand_scale` with the mannequin, in `FULL_BODY` and
`IK_ARMS`, at 1, 1.4 and 0.7: the hand bone's scale within 1 % on its three axes, no shear in the
hand or the fingers (|cos| < 0.005), the avatar's palm on the GXDK palm (within 1 mm; measured
0.0 mm) and within 3 mm of where it was at scale 1, the
fingertip node on the index tip, and the palm→tip distance, the palm's length and the phalanges'
radius scaling with it (3 %; the phalanges stop at the 6 mm `min_finger_radius`); a box grabbed with a `GXDKShapeGrabPoint` is held and follows the
hand, with the palm `clearance × scale` from its face. **Pending on the Quest:** how big hands look
and feel while grabbing.

## Seated (KIT-14)

Without a posture, lowering the head made the standing body lower its hips and bend its knees:
with the player on a chair it came out crouched. `GXDKPlayerAvatar.posture` decides:

| `posture` | What it does |
|---|---|
| `STANDING` (0, default) | As before: standing, crouches when the head goes down. |
| `SEATED` (1) | Always seated: the game knows it ("play seated" menu). |
| `AUTO` (2) | Sits down when the eyes stay for `seated_detect_time` (1.5 s) between `seated_min_ratio` (0.55) and `seated_eye_ratio` (0.85) of the standing height, and stands up when leaving that band (with a 0.05 margin). |

- **Standing height** for `AUTO`: `player_eye_height` (the calibrated one, set by
  `GXDKBodyMeasurements.apply_to()`, [calibration](calibration.md)), otherwise the one forced by
  `GXDKPhysicalMovementHandler.player_target_eye_height`, otherwise the highest measured standing.
  If GXDK lifts the player to that height when recentring seated, the camera ends up standing and
  so does the body.
- **Crouching for a moment** does not sit (it takes the time); crouching fully (below 0.55) does
  not either. A kneeling person for more than 1.5 s comes out seated: it can't be told apart with
  the head alone.
- **Seat:** the hips go to the height of the upright torso under the head (the highest since
  sitting down, so leaning does not lower them), between 0.7 and 1.6 times the knee height at
  rest; or to `seat_height` (m) if it is > 0. They slide up to `seat_slide` (12 cm) so the head
  reaches the camera and only go up (half standing), never below the seat. The spine does the
  rest: leaning bends the torso.
- **Fixed chair:** the avatar keeps the seat in the `XROrigin3D`'s space (GXDK moves the player's
  body under the head) and only moves it if the head goes further than `seat_recenter_distance`
  (45 cm).
- **Legs:** thigh forwards from the hip, knees `seated_knee_width` (24 cm) apart and foot on the
  floor (ray) `seated_foot_forward` (6 cm) in front of the knee. When standing up, the feet are
  planted again.
- Signal `seated_changed(seated)` and `is_seated()` on the avatar.

Tested without a headset in `tests/test_full_body` with the mannequin and 1.6 m standing: with the
eyes at 1.18 m, `STANDING` gives thighs at 30° (crouched) and `AUTO` sits down after 1.5 s with
hips at 0.56 m, thighs 7° from horizontal, knees 35 cm in front and ankles on the floor; leaning
25 cm forwards the seat does not move; standing again it gets up. **Pending on the Quest:** the
proportions with real people and chairs, and whether 0.85 and 1.5 s tell sitting from crouching
well.

## Hidden head (KIT-13)

With `GXDKPlayerAvatar.hide_head` (default), when mounting `FULL_BODY`, `GXDKHeadMeshSplitter`
splits each skinned mesh of the model:

1. Hidden bones: the head and everything hanging from it (eyes, jaw, hair) and, with `hide_neck`
   (default), the neck: a cut flush with the shoulders.
2. A triangle belongs to the head if its three vertices weigh on average at least
   `head_cut_weight` (0.5) on those bones. Lowering it takes more neck skin.
3. The head goes to a sibling `MeshInstance3D` (`<mesh>Head`) with the same skin and skeleton, and
   the body keeps the rest. Meshes that are all head (hair, eyes) and whatever hangs from a
   `BoneAttachment3D` of a hidden bone (glasses, hats) are hidden whole, without splitting.
4. Without shadows (`cast_shadows = false`, default) the head geometries are turned off
   (`visible = false`). With shadows they stay **shadow-only**
   (`SHADOW_CASTING_SETTING_SHADOWS_ONLY`): no camera draws them, but the avatar's shadow has a
   head. `get_head_meshes()` returns them.

The head bone follows the camera without scaling, so no squashed mesh is left next to the eyes.
The split is done once per mesh and cached: 30 ms on the PC with the 11,000-vertex mannequin
(about 100 ms estimated on the Quest, when mounting the avatar). A cached split goes when its
source mesh or skin is freed, so loading levels or avatars does not pile up copies
(`GXDKHeadMeshSplitter.get_cache_size()` counts what is kept). Off, the head is not drawn. If
the model has no mesh weighted on the head, it warns and hides nothing.

Tested without a headset in `tests/test_full_body`: a separate 4,197-triangle head, none in the
body, the bone at scale 1 and 13 cm from the camera; with `cast_shadows`, the head in
`SHADOWS_ONLY` and the body with a shadow, and the shadow on the floor with a head (screenshots
with the Mobile renderer). **Pending on the Quest:** that the black blotches in one eye with
shadows go away, now with the head in the shadow pass right over the camera.

## Known problems

- **Squashed head (solved, KIT-13):** scaling the head to 0.001 left the head and hair mesh at a
  point stuck to the camera; on the Quest it gave black blotches in one eye with shadows. The game
  solved it with a model without head or neck; the kit no longer scales the bone, it
  splits the mesh. A model with the head already trimmed still works: there is no head to split and it
  only warns.
- **Mirrors:** the hidden head is not seen in a mirror or the spectator camera either (the neck
  hole is visible from above). If a game needs it, the same split mesh can go to a render layer
  the `XRCamera3D` does not see (a variant discarded for now in KIT-13).
- **Seated mode (solved, KIT-14):** with `posture = STANDING` the body still comes out crouched on
  a chair; use `SEATED` or `AUTO` ([seated](#seated-kit-14)).
- **Shadow without a head (solved, KIT-13):** with `cast_shadows` the split head casts a shadow
  without being seen (`SHADOWS_ONLY`). `cast_shadows` is still off by default because of the cost
  of the shadow pass on the Quest; it can be changed in game.
- Knees bent while standing: wrong scale or floor. Check
  `GXDKPhysicalMovementHandler.player_target_eye_height`, `player_eye_height` and `floor_mask`.
- Feet wide apart: `stance_width`.
