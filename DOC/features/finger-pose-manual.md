# "GXDK Finger Poses" user manual

> **When to read:** an avatar's (or the GXDK hand's) fingers look wrong with controllers — a
> twisted, hooked or bent-back thumb, fingers through the palm or through each other — or you want each
> hand model to close its fingers its own way. Step by step, with screenshots, and how it works.
> **Sources:** `editor/finger_pose/` (`gxdk_finger_pose_dock.gd`, `gxdk_finger_pose_session.gd`,
> `gxdk_finger_pose_gizmo.gd`, `gxdk_finger_pose_rig.gd`, `gxdk_finger_pose_preview.gd`),
> `body/gxdk_hand_profile.gd`, `body/gxdk_controller_fingers_modifier3d.gd`,
> `body/gxdk_arms_modifier3d.gd`, `body/gxdk_finger_copy.gd`, `body/gxdk_hand_skin.gd`; KIT-36,
> KIT-37, KIT-39 and KIT-40, fork issues #67, #68, #71, #72 and #73, patches P34 and P35. Checked
> against the code on 2026-12-11.

The screenshots show the test bench's mannequin (`tests/models/gxdk_test_mannequin_arms.glb`) in a
`GXDKPlayerAvatar` with `IK_ARMS`.

## In short

1. Select the `GXDKPlayerAvatar` (or a hand model) and open the **GXDK Finger Poses** tab: the dock
   enters the **edit mode** and, if the model has no profile yet, makes a **proposal** for it.
2. Pick a **final pose** in the list (hand at rest, fist, index on the trigger…): the hand shows it
   as the game will. Adjust its fingers with the sliders or the handles in the viewport.
3. **Apply pose** saves that pose in the model's `GXDKHandProfile` (a `.tres` of the game) and gives
   the profile to the avatar. **Apply all** does every pose and leaves the edit mode.
4. **Reset** drops what is not applied. **Check now** looks for fingers into each other or into the
   palm.
5. If the model's hand mesh pinches or collapses when the fingers bend, **Skin > Recompute** tries
   new skin weights from the finger bones; look at them in each pose and **Save as…** if they
   are better ([skin](#7-skin-the-hand-meshs-weights)).

## 1. Enter the edit mode

Open the scene, select one of these and open the **GXDK Finger Poses** tab (next to the Inspector):

| Selected | Hand edited | Where the profile goes |
|---|---|---|
| A `GXDKPlayerAvatar` with a model | The model's hands (arms or body model, the mode in use) | `arms_hand_profile` (`IK_ARMS`) or `body_hand_profile` (`FULL_BODY`) |
| A `GXDKAvatarCollisionHand` | Its side only | `finger_profile` |
| An imported model with a humanoid skeleton, or a skeleton with the GXDK hand's bones | Its hands | Nowhere: save the profile and assign it yourself |
| Any other 3D node | The GXDK hands, put under it only while editing | Nowhere, as above |
| A node that holds a `GXDKPlayerAvatar` (the player's root, its `XROrigin3D`…) | Nothing: the dock says so and **Edit <avatar>** selects the avatar | — |

- **An avatar with a model but no skeleton** (its model is not built: before RC15 it happened when
  the kit's scripts were reloaded with the editor open) is never edited with the GXDK hands: the
  dock says so and **Rebuild model** builds it again and edits its hands. Since RC15 the avatar
  also builds it again by itself after a script reload, and the dock goes on with the same draft
  (fork issue #107). If it stays without a skeleton, its warnings in the Scene dock say why.
- Before RC15, selecting a parent of the avatar edited the first skeleton found below it (the
  left GXDK hand), with the hand selector disabled (fork issue #108).

![The dock in the edit mode on the mannequin](images/finger-pose-dock.png)

- The top line says **EDIT MODE** and what is edited (avatar model or GXDK hand). The fingers move
  every frame with **the game's own code**: `GXDKControllerFingersModifier3D` blends the profile's
  poses and, on an avatar, `GXDKArmsModifier3D` copies them onto the model. What you see is what
  the game shows with controllers (without the contacts against objects, which need physics).
- Nothing is saved in the scene while editing: the preview is a modifier with no owner and the
  GXDK hands of an empty node are internal children.
- The edit mode ends with **Apply all**, when another tab is brought to the front or when another
  node is selected. **Edit** enters it again after Apply all.
- **Hand:** *Left*, *Right* or *Both (mirrored)*. Poses are mirrored by the kit's code: what you
  set on one side is the other side's too.
- **Focus view** (next to *Hand*) centres the 3D view on the hand shown, or on both with *Both*,
  and comes close to it. On an avatar with arms the editor shows the model at rest, with its
  arms apart: the model's hands are **not** where the controllers' hands are, and it is easy to
  look at the wrong ones and think the sliders do nothing. The selection and the edit mode stay
  as they were.

## 2. The proposal

A model without a profile (or with one never saved) starts from a **proposal** for that hand; the
message under the buttons says what it changed. **Propose** makes it again (with undo).

1. The kit's poses (`body/poses/`).
2. On an avatar, the **copy from rest** of the thumb when its metacarpal rests far from the GXDK
   one's (none below 10°, full from 25°), and of the other fingers (from 20° to 35°): a thumb that
   rests far would otherwise fold into a hook (see [copy from rest](#copy-from-rest)).
3. On an avatar, the **thumb roll** that turns its pad towards the index in the fist — the smallest
   that gets most of the gain (a large roll twists the skin at the thumb's base).
4. In each pose, the fingers that go into the palm or into each other open 3° (or spread 2° apart)
   at a time until the check passes.

The thumb's twist is not proposed (0): set it by eye.

The proposal is a starting point: look at each pose on the model before applying it.

## 3. Final poses

A **final pose** is what the game shows in one controller state. Its own fingers (the ones that
state moves) are a slice of one of the profile's poses: some fingers of `relaxed`, `controller`,
`closed`, `grab` or `thumb_up`. The other fingers can also have values of their own in that state
only (see [the fingers of another pose](#the-fingers-of-another-pose)).

![Some final poses of the mannequin, as the dock shows them](images/finger-pose-final-poses.png)

| Final pose | Controller state | Profile pose · own fingers |
|---|---|---|
| Hand at rest | Nothing touched | `relaxed` · all |
| Hand closed (fist) | Every finger fully closed | `closed` · all |
| Index on the trigger (touching) | Trigger touched, not pressed | `controller` · index |
| Trigger fully pressed | Trigger at 1 | `closed` · index |
| Fingers on the grip (half pressed) | Grip at 0.5 | `controller` · middle, ring, little |
| Grip fully pressed | Grip at 1 | `closed` · middle, ring, little |
| Thumb at rest | Thumb off the controller | `relaxed` · thumb |
| Thumb on the buttons / stick | Thumb touching (or near) | `controller` · thumb |
| Holding something (grab) | An object held without its own finger poses | `grab` · all |
| Thumb up (grip pressed, thumb off) | Grip pressed, the thumb lifted off the controller | `thumb_up` · thumb |

- Final poses that share a pose and a finger share their values: the closed index is that of the
  fist and of the pressed trigger. The line under the list says which ones a pose shares fingers
  with.
- **The grip has no touch sensor** on Quest controllers: "Fingers on the grip" is the grip half
  pressed (the `controller` pose is where a finger rests at 0.5 closure).
- **•** in the list: changed in the draft, not applied yet.
- **Thumb up** is **off in game until it is applied**: a profile without `thumb_up_pose` has no
  thumb up, and the line under the list says so. **Apply all** only applies it if the profile has
  one or you changed it; **Apply pose** on it always does. In game it only lifts on controllers
  with a thumb proximity sensor (`thumb_proximity` in the action map), once that sensor has given
  a signal: without one, the thumb cannot be told to be up or resting on the controller's side.
- **Free preview** shows the game's blend in between: the **Closure** slider (0 relaxed, 0.5 on
  the controller, 1 closed), **Holding** (weight of the grab pose) or a state (thumb near, index
  near, trigger half pressed…). Picking a final pose again leaves it.

## 4. Edit the fingers

Every finger is shown and editable in every final pose. The fingers of the final pose hold its
own values; for the others, see [the fingers of another pose](#the-fingers-of-another-pose).

- **Sliders** (degrees, as in `GXDKFingerPoses`): spread and three curls (base, middle, tip); for
  the thumb, flex, towards the fingers, base, tip and **Twist (opposition)** (see
  [twist](#twist)). On an avatar, three **roll** sliders per finger turn each phalanx about itself
  (see [roll](#roll)), and **Copy from rest** (0 to 1; the index, middle, ring and little share
  one) chooses how the finger is copied (see [copy from rest](#copy-from-rest)).
- **Handles** in the 3D view, on every finger (an inherited one is set apart in this pose first,
  as with its sliders). The
  **Handles** option of the dock chooses how many show (see the table below). Each drag searches
  the values that bring the handle closest to the mouse, within the sliders' limits, and is one
  undo step; Escape cancels it.
- Every edit of the draft has undo and redo (Ctrl+Z).
- **Revert** drops this pose's unapplied changes; **Kit's** puts the kit's values on its fingers.
- **Load…** / **Save as…** under the pose: take the values of a `GXDKFingerPoses` file, or save the
  pose that holds this one as a file of its own, which other profiles can use.

### The fingers of another pose

A finger that is not of the final pose shows, as the game does, the pose its closure is at, and
its title says so: **"Index · inherited from "Hand at rest""** (between two poses, the nearer one
and how much of it is shown).

- **Editing it** (slider or handle) gives it **its own value in this pose only**, starting from
  what it showed: the title says **"its own in this pose"** and "Hand at rest" does not change.
  In game it shows when the controller is in that state (fork issue #105). Example: in *Thumb up*,
  curl the index; *Hand at rest* keeps its index, in the dock and in game.
- **Each slider says it too** (fork issue #110): "Base  ← inherited from Hand at rest" until it is
  edited, "Base  · this pose" after; in *Thumb at rest*, "← edits Hand at rest".
- **Inherit** (next to its title) makes it inherit again. Undo also does.
- It is applied with this final pose (**Apply pose**, **Apply all**), and **Revert** and **Kit's**
  act on it too.
- This works in the final poses that are a controller state of their own: *Index on the trigger*,
  *Trigger fully pressed*, *Fingers on the grip*, *Grip fully pressed*, *Thumb on the buttons* and
  *Thumb up*. *Hand at rest*, *Hand closed* and *Holding* own all five fingers. *Thumb at rest* is
  the same controller state as *Hand at rest*: its other fingers are that pose's ("from "Hand at
  rest", applied with it") and editing them edits it.
- In game, **the finger's own input wins**: a finger set apart in one state goes, without a jump,
  to what its own trigger, grip or thumb asks for as soon as that input moves. The index curled
  in *Thumb up* goes to the trigger when the player touches or presses it, and to the fist when
  the grip and the trigger are pressed. The index straight in *Grip fully pressed* (pointing)
  shows with the grip pressed and the trigger untouched, and goes back to *Hand at rest*'s when
  the grip is released. A thumb set apart goes to the controller when it rests on it.
- **Holding something** does not change: *Holding something*, and the finger poses of what is
  held, stay above the fingers set apart.
- What is set apart in *Thumb up* shows only on controllers whose thumb proximity sensor has
  given a signal, as the thumb up itself.
- The **roll** and **Copy from rest** of a finger are the same in every pose.
- Before RC15 editing a finger of another pose changed the pose it came from: curling the index in
  *Thumb up* also curled it in *Hand at rest*.

### Handles

| *Handles* option | Handle (mark) | Where | What a drag does |
|---|---|---|---|
| Fingers, and the next two | Finger (dot) | The fingertip | Closes or opens the whole finger, keeping its shape. |
| | Finger (dot) | The middle joint | Spreads the finger; on the thumb (its base joint), flex and towards the fingers. |
| | Finger (dot) | Beside the thumb's base phalanx, avatar only | The roll of the thumb's metacarpal. |
| Joints (the default), and the next | Phalanx (ring) | The middle of each phalanx | Turns that phalanx alone about its joint: its curl. The base phalanx (the thumb's metacarpal) has two turns, curl and spread. |
| Joints and roll | Phalanx roll (ring) | Beside each phalanx, avatar only | The roll of that phalanx (the same value as its roll slider, shared by every pose). |

- The values are the sliders': a phalanx handle moves one slider (two on the base phalanx), a
  roll handle one roll slider, and they stop at the same limits (curl 0° to 90°, the base
  -10° to 90°, spread ±20°, roll ±90°).
- A roll handle sits on a fixed side of its bone, so it goes round the phalanx as the roll
  changes. The GXDK hand has no roll: it shows no roll handles.
- With *Both*, each hand has its handles; dragging either edits the same (mirrored) pose.
- Hovering a handle shows its name ("Right index middle phalanx (curl)").

### Roll

An avatar's fingers copy the GXDK hand's **directions** only: how each phalanx is turned about
itself is left as the model has it, and on some models the thumb ends up twisted, its pad facing
away. The roll (`GXDKHandProfile.thumb_roll`…`little_roll`, one angle per phalanx, mirrored on the
left) turns each phalanx about its own axis after it is aimed: it does not change where the finger
points, only which way its pad faces. The GXDK hand has no roll (its poses are its own).

### Twist

`thumb_metacarpal_twist` (patch P35) turns the thumb's metacarpal about itself **in each pose**:
positive turns its pad towards the fingers, as the thumb does when it opposes them. Unlike the
roll, it changes with the pose (none at rest, some in the fist) and the GXDK hand shows it too; on
an avatar it is carried over by either copy.

### Copy from rest

An avatar copies each phalanx's **direction** from the GXDK hand. A thumb whose rest is far from
the GXDK one's must then turn a lot to point the same way: it drags the skin of its base and folds
into a **hook**. With **Copy from rest** at 1 the thumb turns instead from its own rest as much as
the GXDK one turns from its rest (twist included), so its base moves no more than the GXDK one's;
in between, both are blended. On the test bench's mannequin with its thumb rest turned 38°, the
metacarpal turns 71° by direction and 29° from rest, the same as the GXDK hand's. The other fingers
have their own value, shared by the four. A thumb copied from rest does not land exactly where the
GXDK one does: aim it with the poses, the roll and the twist. Like the roll, it is the same in
every pose.

## 5. Check

The check runs by itself a moment after each change, on the selected final pose, the fist and
holding, and shows the result at the bottom; **Check now** runs it at once. The phalanges it flags
are drawn in red in the view.

It uses the game's collision shapes of the hand (`GXDKAvatarCollisionHand.shapes_from_points()`, the
same as `GXDKAvatarCollisionHand` gets), fuller than the skin, so it allows some contact:

- **into the palm:** a phalanx deeper than 1.75 finger radii into the palm's box (in the kit's fist
  the GXDK hand's tips reach 1.4);
- **thumb into a finger:** more than 1.25 radii (in the fist the thumb lies on the index: 1.1);
- **two fingers into each other:** more than 0.5 radii (side by side they only touch).

## 6. Apply and save

- **Apply pose** moves the selected final pose (its fingers, their roll and copy from rest) from
  the draft to the profile and saves it. A profile without a file asks where to save it first (never inside
  `addons/gxdk_advance/`). The profile is given to the avatar or hand it came from, and the scene
  is saved.
- **Applying into an existing profile file:** if the file chosen is already a `GXDKHandProfile`
  (for example the one of another model), it is not overwritten: that profile becomes the one
  edited and only what is applied changes in it, its other poses stay. **Apply all** lists in the
  status line the final poses it replaced there. Before writing it, the file is copied as
  `<file>.<date>.bak` (Godot does not import it; rename it back to `.tres` to recover it). A file
  that is another kind of resource is refused. **Save as…** of the profile also keeps that copy
  when it writes over another profile (fork issue #106; before RC15 the file was replaced by a
  profile with only the applied pose).
- **Apply all** applies every final pose and leaves the edit mode.
- Applying saves files: it has **no undo**. To change what is applied, edit and apply again.
- A pose the profile does not have, or one of the kit's files, becomes the profile's own copy when
  it is applied: the kit's `.tres` files are never written.
- **Profile:** **New** starts a new profile from a proposal; **Load…** edits another
  `GXDKHandProfile`; **Save as…** saves the applied profile as a new file.
- **Reset** drops every unapplied change: the draft is the applied profile again (one undo step).

## 7. Skin: the hand mesh's weights

Only on an avatar model (the GXDK hand has its own skin). A model's hand often comes weighted for
the poses its author tried: a vertex of one finger also follows the next finger's bone, or a joint
shares its weights along the whole phalanx. Posed by the kit, such a hand pinches between the
fingers, gets thinner where it bends or drags the palm. The **Skin** section computes the hand's
weights again from its finger bones, as a `GXDKHandSkin`:

1. Set **Joint blend** (how much of each phalanx, from the joint, shares its weights with the next
   bone: 0.05 folds sharply, 0.5 bends the whole phalanx; 0.3 by default) and **Amount** (0 = the
   model's own weights, 1 = only the computed ones).
2. **Recompute** computes them and turns **Preview** on: the model shows them at once. Go through
   the final poses (and the free preview) and compare with Preview off, which shows what the game
   uses now. Nothing is saved yet, and it has no undo: recompute with other values instead.
3. **Save as…** saves the result as a `.tres` of the game (never in the kit's folder) and the
   profile uses it from then on (`GXDKHandProfile.hand_skin`); the profile is saved too, and a
   profile without a file asks for one first. **Remove** makes the profile forget it (the file
   stays).

In game, `GXDKPlayerAvatar` gives each mesh of its model a copy with those weights when it builds
the model. **The imported model is never changed**: its file and its mesh resource stay as they
are, and removing the hand skin brings them back.

What it does to each vertex of the hand:

- What the vertex had on the finger bones goes to **one** finger: the one it was weighted to most
  (of two that had it alike, the nearest). Only the skin between two fingers (the web, or joined
  fingers) keeps what the model gave the second one, along that finger's bones; never a finger
  the vertex did not follow.
- Along that finger, the weight goes to the bone of the phalanx the vertex is on at rest, shared
  with the next bone only around the joint (*Joint blend*): half at the joint, falling fast and
  then slowly. The middle of a phalanx follows one bone: it keeps its thickness when the finger
  bends.
- On the palm, behind the finger's first joint, the finger's first bone keeps what it had and the
  rest goes to the hand.
- What it had on the hand's own bones (the hand, the metacarpals) stays theirs, as the model
  shared it: the palm, the knuckles and the skin at the base of the thumb. What it had on other
  bones (the forearm, at the wrist) stays as it was.

**Limits** (it is a helper, not a replacement for weighting the model in a 3D program):

- Which finger a vertex belongs to comes from the model's own weights. A vertex the model gave to
  the wrong finger stays wrong.
- On a mesh whose fingers are joined (no gap between them), only the skin nearest both fingers
  keeps following both: where the fingers bend differently the skin a little further can crease.
  Lower **Amount**, or keep the model's weights.
- Where a vertex is along its finger is read at rest: the rest pose needs fairly straight fingers.
- It is still linear skinning: a joint bent far loses some volume on its inner side, and there are
  no creases, nails or knuckles beyond the bones.
- The copy of the mesh has no levels of detail of its own.
- It is tied to the mesh it was computed on: after importing the model again with another
  topology (another vertex count), it is skipped; compute it again.
- Bones that hang from the hand and are not fingers (metacarpals, a twist or prop bone) are taken
  as the hand's: they keep what they had, but none of what the fingers had.

Measured on the test bench (`tests/test_hand_skin`, Godot 4.7.2):

- **The kit's GXDK right hand** (separate fingers, weighted by hand), posed in a fist by the tool:
  computed from its own weights, its vertices end 0.38 mm on average from where the artist's put
  them (0.41 mm holding). With its weights spoiled on purpose (a third of each finger bone's on
  the next finger, a quarter on the bone before), the hand is 3.7 mm off; computed from the
  spoiled weights, 0.9 mm.
- **The mannequin** (a generated model with joined, lumpy fingers): vertices on two fingers go
  from 1356 to 698 of 3825 (the skin between them), and the middle of each phalanx keeps its
  thickness in a fist within 0.6 % (up to 21 % off with the model's weights).

**Pending validation in VR**.

## How it works

- **`GXDKHandProfile`** (`body/gxdk_hand_profile.gd`, a `Resource`): the four poses
  (`relaxed_pose`, `controller_pose`, `closed_pose`, `grab_pose`; empty = the kit's), the optional
  `thumb_up_pose` (empty = no thumb up), the roll of each finger's three phalanges (`Vector3`,
  radians, right hand), the copy from rest (`thumb_rest_relative`, `fingers_rest_relative`) and
  `state_poses` (state name -> `GXDKFingerPoses`: the fingers set apart in one controller state,
  the enabled ones; empty in a profile from before RC15, which is not saved, so old files do not
  change).
- **The fingers set apart** are blended in by `GXDKControllerFingersModifier3D` after the closure
  poses and the thumb up and before the grab. Each state of its `STATES` table weighs from the
  controller's inputs (trigger, grip, index on the trigger, thumb on the controller, thumb away),
  smoothed as the closures are: 1 at that state's inputs, 0 at every other final pose's, falling
  linearly in each input it depends on (those that tell the state apart and those that move the
  finger), so it never jumps. Several states at once are averaged. The values are read once into
  arrays (nothing is allocated per frame) and posed by the same code as the poses, so both hands
  are mirrored the same way. `get_finger_values()` gives a finger's blended values (the dock
  starts a finger set apart from them).
  See [avatar fingers](../body/fingers-and-grab.md#6--a-profile-per-hand-model-gxdkhandprofile).
- **The copy** onto an avatar is `GXDKFingerCopy` (`body/gxdk_finger_copy.gd`), which
  `GXDKArmsModifier3D` calls; `GXDKArmsModifier3D.get_rest_offset()` measures how far a finger's
  base rests from the GXDK one's (the proposal's input).
- **The rig** (`gxdk_finger_pose_rig.gd`, no `class_name`) poses a hand with the runtime code:
  `GXDKControllerFingersModifier3D.pose_fingers()` on a GXDK hand skeleton and, on an avatar,
  `GXDKArmsModifier3D.copy_fingers()` from a GXDK hand onto the model. It keeps hidden copies of
  the skeletons for the handles and the check (inside the tree: a skeleton out of it does not
  update its global poses). Its `FINAL_POSES` table maps each final pose to its controller inputs
  (`compute_closures()`), pose and fingers.
- **The preview** (`gxdk_finger_pose_preview.gd`) is a `SkeletonModifier3D` on the shown skeleton:
  modifiers' poses are not stored, so nothing reaches the scene. It evaluates the rig only after a
  change (the session counts every change of the draft, final pose, free preview or side, and the
  dock works the preview out again only then) and keeps the rotations it wrote. While nothing
  changes it writes nothing, so the skeleton does not update its skin and the 3D viewport has
  nothing to redraw; when the skeleton's own pose changes (`pose_updated`, before the modifiers)
  it writes the kept rotations again, and on a skeleton whose skin other modifiers update every
  frame it writes them every frame (fork issue #90). Before, every editor frame built the
  preview and evaluated each side: about 380 µs on the mannequin's arms and 130 µs on the GXDK
  hands, plus a skin update and a redraw every frame.
- **The session** (`gxdk_finger_pose_session.gd`) holds the edit mode, the draft and the applied
  profile, the files and the check; **the dock** (`gxdk_finger_pose_dock.gd`) extends it with the
  panel, and **the gizmo** (`gxdk_finger_pose_gizmo.gd`) draws the handles and the problems.
  `plugin.gd` creates the dock (patch P34).
- **The handles** have an id (`handle_id(side, kind, finger)`; kinds `TIP`, `SPREAD`,
  `THUMB_ROLL`, `BEND + phalanx` and `ROLL + phalanx`). A drag tries values of the handle's
  sliders on a hidden copy of the hand, posed by the game's code, and keeps the one that leaves
  the handle closest to the mouse on screen; it never turns a bone directly, so what a handle can
  reach is exactly what the sliders can (KIT-39).
- **The hand skin** is `GXDKHandSkin` (`body/gxdk_hand_skin.gd`, a `Resource`): `compute()` reads
  the meshes at rest and keeps, per mesh surface, only the vertices that change, with their bones
  by name; `apply()` gives each `MeshInstance3D` a copy of its mesh with them and `remove()` gives
  the original back. See [avatar fingers](../body/fingers-and-grab.md#the-hands-skin-gxdkhandskin).
- **Focus view** has no editor function to call: the dock selects for a moment an invisible box
  around the hands, triggers the 3D viewport's own "Focus Selection" entry (found by its
  shortcut's name) and then sets the view's distance with a pinch gesture on the viewport. If a
  future editor changes those, the button reports that it could not centre the view.

## Common problems

- **"has no hand to pose":** the node is not a `GXDKPlayerAvatar` with a model, a humanoid model or
  a 3D node. A `GXDKPlayerAvatar` in `GXDK_HANDS` has no model: switch it to `IK_ARMS` or
  `FULL_BODY`.
- **"has a model but has not built it":** press **Rebuild model**. If it still has no skeleton,
  the model scene has no `Skeleton3D` (see the avatar's warnings).
- **A finger changes in another pose too:** it is a finger of that pose too (the closed index is
  the fist's and the pressed trigger's), or the pose is *Thumb at rest* (the same state as *Hand
  at rest*). In the other controller states it is set apart only there.
- **The avatar does not use the profile in game:** it is in the mode whose property was not set
  (`arms_hand_profile` for `IK_ARMS`, `body_hand_profile` for `FULL_BODY`). In `GXDK_HANDS` the kit's
  poses are used.
- **The sliders and handles seem to do nothing (avatar with arms):** you are probably looking at
  the controllers' hands; the model's are at the end of its arms. Press **Focus view**.
- **Too many handles on the hand:** choose *Fingers* in **Handles**, or one side in **Hand**.
- **The thumb still looks twisted:** try its roll slider or handle in "Hand closed" and "Thumb on
  the buttons": the roll is shared by every pose. If it should twist more in one pose only, use
  that pose's **Twist (opposition)**.
- **The avatar's thumb folds into a hook (its base drags the skin):** its rest is far from the GXDK
  thumb's. Raise its **Copy from rest** (the proposal does it from a 10° rest offset), then aim it
  with the poses and the twist.
- **The thumb does not lift in "Thumb up" in game:** apply that pose (it is off until then) and
  check that the action map has `thumb_proximity`.
- **The check flags the kit's poses on a model:** that model's fingers are longer for its palm
  than the GXDK hand's; open the flagged fingers a little (or press Propose).

## Tests

- `tests/test_finger_pose_tool`: the rig on the GXDK hand and the mannequin (closing, the thumb
  roll mirrored, the thumb twist on both modifiers and on the avatar, the copy from rest on a
  mannequin with a hooked thumb, the thumb up, the check, the final poses, the proposal, saving a
  profile) and in game with the simulator (the profile reaches the hands and the arms; the GXDK hand is posed exactly as the rig
  poses it; the avatar's fingertips within 4 mm of the rig's, a known gap of about 4° on the base
  phalanges whose cause is not found yet; without a profile, the kit's poses).
- `tests/test_finger_state_poses`: the fingers set apart in a controller state (fork issue #105):
  in *Thumb up* an index curled shows exactly its values, posed and mirrored on both hands as a
  pose's; in every other final pose and at rest nothing changes; sweeping the grip, the thumb
  away, the index on the trigger and the thumb on the controller in 1 % steps it never jumps
  (under 0.05 rad a step); a state cannot set the fingers it moves, nor the thumb up without a
  thumb up pose; a profile without states saves nothing new; and in game with the simulator the
  index curls with the thumb up and goes to the trigger when it touches it. It also checks that
  the finger's own input wins (the thumb up's index on the trigger and in the fist; *Grip fully
  pressed* pointing, and *Hand at rest*'s index with the grip released), that holding is the
  grab pose as before, and that the thumb up's index waits for the thumb sensor's first signal.
- `tests/editor/gxdk_test_finger_pose`: the dock inside the headless editor on a
  `GXDKPlayerAvatar` and on an empty node: the edit mode, the proposal, the final poses, a slider
  with undo, a handle drag, the handles of each *Handles* option on both hands, a phalanx drag
  (that phalanx alone, undo, redo, cancel, the slider's limits), the base phalanx's curl and
  spread, a phalanx's roll, a phalanx of a borrowed finger, Focus view on each side and on both
  (the view centred and close, the avatar still selected and edited), the thumb's twist and
  copy-from-rest sliders, Apply pose (file, avatar property, kit files untouched), "Thumb up" off
  until applied, the Skin section (Recompute, Preview on and off, the kit's folder refused, Save
  as, the profile's file pointing at it, Remove), Reset, the check, the GXDK hands only while
  editing (with phalanx handles, no roll ones and no skin) and nothing of the preview in the
  saved scene; a finger of another pose set apart in it (undo, Inherit, Revert, Apply pose and the
  saved file: the acceptance case of fork issue #105), *Thumb at rest* sharing *Hand at rest*'s,
  applying into an existing profile file (only that pose changes, the other poses stay, a `.bak`
  copy, another kind of file refused), an avatar that forgets its model building it again with
  the same draft, one without a skeleton never edited with the GXDK hands (**Rebuild model**),
  and a parent of the avatar proposing it. On the avatar and on the GXDK hands, the preview evaluates the rig once per side
  after a change, not at all in 20 still frames, writes nothing then (no skin update), and after
  a change of the skeleton's own pose shows the same fingers without evaluating (fork issue #90).
- `tests/test_hand_skin`: `GXDKHandSkin` on the mannequin (one finger per vertex but the skin
  between two, the rest of the mesh untouched, a phalanx's thickness in a fist, apply and remove
  without changing the model's mesh, saved and loaded), on the GXDK hand against its artist's
  weights (computed from them and from spoiled ones, in a fist and holding) and
  `GXDKPlayerAvatar` applying its profile's hand skin in game. With a folder and a window it
  saves pictures of the hand with both weights.

All pass with `check.py --tests` ([test bench](../testing/test-bench.md)).

**Re-taking the screenshots:** run `check.py --tests finger_pose --output <folder>`, copy
`tests/editor/gxdk_test_finger_pose` to `<folder>/host/addons/`, enable it in `project.godot`
and open the host project with a window and `GXDK_CAPTURE=<folder for the pictures>`. It saves
`dock.png` and `hand_<final pose>.png`.

**Pending validation:** the hand skin on a model with separate fingers; with a window and the mouse (the handles and Focus view were only driven
by the test, in the headless editor of Godot 4.7.2), and in VR on the Quest with controllers.
