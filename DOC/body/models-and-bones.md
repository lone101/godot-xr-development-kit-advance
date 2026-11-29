# Models and bones: `GXDKBoneProfile`

> **When to read:** you add a new avatar or bone detection fails.
> **Sources:** `body/gxdk_bone_profile.gd` (159 lines).

## Model requirements

- A humanoid with a `Skeleton3D`, in **metres**, standing on its origin and facing **+Z**. If it
  faces another way, it is detected from the feet (`foot` → `toes`); if that fails, set
  `GXDKPlayerAvatar.model_forward`.
- Arms only: upper arm, forearm and hand (with or without fingers) are enough. **Close the shoulder
  cut** (a cap or a modelled stump): with the arm lowered from the T pose, an open, ragged cut
  looks like a flattened plate stuck to the arm from outside. It is not the twist or the skin
  (`test_arm_shoulder`); `tests/models/cap_arms.py` caps an already exported `.glb`.
- Full body: also legs and feet.
- The skeleton may come rotated or scaled inside the model: it is compensated.

## Automatic detection

Without a profile (or with empty `bone_names`) the known conventions are tried and the one that
finds most bones wins:

- Godot humanoid (retarget);
- VRM (`J_Bip_*`);
- Mixamo, with any prefix (`mixamorig:`, `Armature_`…).

## Roles

- Torso: `hips`, `spine`, `chest`, `upper_chest`, `neck`, `head`.
- Per side, with `_l` / `_r` suffix: `shoulder`, `upper_arm`, `lower_arm`, `hand`, `upper_leg`,
  `lower_leg`, `foot`, `toes`.
- Fingers: chains of 3 bones, `thumb|index|middle|ring|little` + `_l1.._l3` / `_r1.._r3`.

If detection fails, create a `GXDKBoneProfile` with `bone_names` (role → bone) only for the missing
roles and assign it to `GXDKPlayerAvatar.bone_profile`.

API: `resolve(skel)`, `detect(skel, overrides)` (static), `find_bone(skel, bone_name)` (accepts
prefixes).

## The kit's sample model

`tests/models/gxdk_test_mannequin_body.glb` and `..._arms.glb`: a mannequin generated and rigged
with Meshy (Mixamo skeleton with fingers, in T pose), without textures. It is the one the
[test bench](../testing/test-bench.md) uses; origin, prompt and license in
[models and licenses](../testing/models-and-licenses.md). It is also an example of a model that
`GXDKBoneProfile` detects without a profile.

## Adding a model (the consumer project's pipeline)

1. **Rig:** if the model comes from AI with its own skeleton, it is redone with VRM names. The game
   did it with `tools/blender/rig_mari_calle.py`: it measures the joints with cuts of the mesh,
   uses 53 `J_Bip_*` bones and fixes the weights of the ponytail and the fingers (DEC-115).
2. **Export** a `.glb`: mesh and rig, no embedded textures, albedo separate (2048 px at most) and an
   external material in the `.import`.
3. **Arms only:** a separate model, with the arms cut about 13 cm from the axis.
4. **Measure:** hand and arm length (`tests/measure_hand.gd`) to pick `arms_scale` or decide
   whether calibration is worth it (DEC-143 / DEC-213).
5. **Test** without a headset in the three modes: in the kit, by changing `ARMS_MODEL` and
   `BODY_MODEL` in `tests/gxdk_test_bench.gd` ([testing](testing-and-debugging.md)).

Rough budget on Quest 3: about 20,000 triangles for the body with about 3,100 per hand. The hands
are what is seen most, so do not reduce them when decimating.
