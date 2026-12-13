# Architecture of the body extension

> **When to read:** first time with the extension or before changing it.
> **Sources:** `body/*.gd`, `body/gxdk_avatar_character_body_3d.tscn`.

## Key idea

**The GXDK hand still rules; the avatar dresses it.** The `GXDKCollisionHand`s are still the
`RigidBody3D`s that collide, grab and point. The extension:

1. hides their mesh (but not their skeleton, which still computes the fingers);
2. puts the avatar's hand exactly on the GXDK hand's palm;
3. solves the arm (IK) from the avatar's shoulder to that hand;
4. copies the fingers of the GXDK hand to the avatar and rests them on what they touch;
5. gives the physical hand the shape of the avatar's fingers back, so it collides with what is
   seen;
6. brakes the hand when the avatar's forearm collides.

So GXDK does not need to be touched: grabbing, the grab points' poses and hand tracking keep
working, and the avatar inherits them.

## Classes

| Class | Base | Role |
|---|---|---|
| `GXDKPlayerAvatar` | `Node3D` (`@tool`) | Picks the mode, instances the model, creates the modifiers, places the torso or the body. |
| `GXDKAvatarCollisionHand` | `GXDKCollisionHand` (`@tool`) | A GXDK hand that gives up its look and accepts shapes, attachments and guides. |
| `GXDKArmsModifier3D` | `SkeletonModifier3D` | The avatar's hand, elbow, shoulder, fingers and collision shapes. |
| `GXDKFullBodyModifier3D` | `SkeletonModifier3D` | Head, hips, spine and legs in full body. |
| `GXDKControllerFingersModifier3D` | `SkeletonModifier3D` | Fingers of the GXDK hand with controllers (thumb, capacitive touch, wrapping what is held). |
| `GXDKBodyCalibration` | `Node` | Measures eye height, arms and arm span with the trackers ([calibration](calibration.md)). |
| `GXDKBodyMeasurements` | `Resource` | The measurements; saved wherever the game wants and passed to the avatar with `apply_to()`. |
| `GXDKForearmCollision` | `ShapeCast3D` | Forearm collision (a capsule that turns on the elbow). |
| `GXDKShapeGrabPoint` | `GXDKGrabPoint` (`@tool`) | A grab point that computes the palm pose from the object's shape. |
| `GXDKBoneProfile` | `Resource` (`@tool`) | Role → bone; detects Godot humanoid, VRM and Mixamo. |
| `GXDKTwoBoneIK` | `RefCounted` | Analytic two-bone IK that assumes no local axes. |
| `GXDKBoneStretch` | `RefCounted` | Lengthens or narrows a bone's mesh through its skinning (the bone's skin scale, or the bind poses when the bone does not point along one of its axes), without scaling the bone, so the hand and fingers do not shear (#69, #86). |
| `GXDKHeadMeshSplitter` | `RefCounted` | Splits head and neck into separate meshes to hide them without scaling the bone (KIT-13). |

## Tree of `gxdk_avatar_character_body_3d.tscn`

A scene **inherited** from `gxdk_character_body_3d.tscn`:

```
GXDKAvatarCharacterBody3D (inherits prefabs/gxdk_character_body_3d.tscn)
├── GXDKLocomotionHandler, GXDKRaycastBody          (unchanged)
└── XROrigin3D
    ├── GXDKPhysicalMovementHandler, XRCamera3D      (unchanged)
    ├── LeftCollisionHand    script → GXDKAvatarCollisionHand
    ├── RightCollisionHand   script → GXDKAvatarCollisionHand
    ├── GXDKPlayerAvatar     (mode, arms_scene, body_scene…)
    │   └── <model>          created in game, without owner (not saved)
    │       └── Skeleton3D
    │           ├── GXDKFullBodyModifier3D   (FULL_BODY only)
    │           └── GXDKArmsModifier3D
    ├── LeftForearmCollision   ShapeCast3D + GXDKForearmCollision (capsule r 3.5 cm, h 20 cm)
    └── RightForearmCollision  ShapeCast3D + GXDKForearmCollision (side = 1)
```

The hidden skeleton of each GXDK hand also carries a `GXDKControllerFingersModifier3D` after the
GXDK modifiers.

## Order every frame

```mermaid
sequenceDiagram
    participant Ph as Physics (GXDK)
    participant Fa as GXDKForearmCollision
    participant H as GXDKAvatarCollisionHand
    participant GH as GXDK hand skeleton<br/>(GXDKHandModifier3D + GXDKControllerFingersModifier3D)
    participant PA as GXDKPlayerAvatar
    participant FB as GXDKFullBodyModifier3D
    participant AM as GXDKArmsModifier3D
    Fa->>Fa: _physics_process: sweeps the elbow→wrist capsule, computes the offset
    Ph->>H: get_tracked_transform() = controller + forearm offset (or attachment)
    H->>H: forces towards the target (GXDK physics)
    GH->>GH: GXDK fingers (tracking, trigger/grip, finger_poses) + controller blend
    PA->>PA: _process: virtual torso under the camera (arms) or body on the floor
    FB->>FB: head, hips, spine, legs (full body only)
    AM->>AM: hand to the GXDK palm, elbow IK, fingers copied and rested
    AM->>H: set_avatar_shapes(palm, phalanges)
    AM-->>PA: modification_processed → forearms_placed
    PA-->>Fa: elbow and wrist for the next physics step
```

## Contracts with GXDK to watch when updating

- `GXDKCollisionHand.get_tracked_transform()`, `get_is_hand_tracking()`, `get_hand_tracker()` and
  `get_pose()` are **overridden** in `GXDKAvatarCollisionHand`. If upstream changes their
  signatures or stops calling them, the extension breaks.
- Bone names of the GXDK glTF hands (`LeftHand`, `LeftIndexProximal`…).
- `add_target_override` / `remove_target_override` (attachments).
- The `picked_up` signal of the hand's `GXDKPickup` child, and the walk over `Node3D` children.
- `GXDKFingerPoses` and the same rotation maths as `GXDKFingerPosesModifier3D`.
- `GXDKPhysicalMovementHandler.player_target_eye_height` (scale in full body).
