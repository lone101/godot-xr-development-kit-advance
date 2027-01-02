---
name: gxdk-grab
description: Make objects that are grabbed with the hands in a game with GXDK Advance — GXDKPickup on the hand, the trigger on what is held (GXDKHeldAction), taking objects from afar (GXDKLongReach + GXDKReachable), one function per hand at a time so grabbing, pointing and teleporting do not mix (GXDKHandFocus), haptics, sound and highlight (GXDKCues), grabbable bodies (RigidBody3D, StaticBody3D), axis locks, two-hand scale, throw tuning and throw help towards targets (GXDKGrabBehaviour), GXDKGrabPoint grab points with GXDKFingerPoses finger poses, the "GXDK Grab Pose" editor dock that places the hand and closes the fingers by itself, GXDKShapeGrabPoint for the avatar, snap (GXDKSnapZone), pieces torn off by hand (grab_locked, pull_release_distance, pull_hands_required for both hands) and handles, doors, drawers, levers and knobs (GXDKHandle + GXDKHandleJoint, with lever turn, trigger toggle and climbing when locked). Use it when creating or fixing something grabbable or a handle, when the hand grabs an object in a bad posture or with the fingers going through it, when an object is not grabbed, or to optimise the physics of many objects.
---

# Grabbables and handles with GXDK Advance

Paths from the game's root: the kit is in `addons/gxdk_advance/` (below, `<kit>`).
Read `<kit>/DOC/features/grab-and-snap.md` and, depending on the case,
`<kit>/DOC/features/grab-pose-tool.md` or `<kit>/DOC/features/handles-and-joints.md`.

## An object you grab

1. **The hand:** a `GXDKPickup` child of each `GXDKCollisionHand` of the player
   (`LeftCollisionHand`, `RightCollisionHand`), with
   `collision_mask = GXDKPhysicsLayers.PICKUP_MASK`. Other options: `grab_action` (`"grip"`),
   `grab_toggle`, `detection_radius` (0.3 m), `late_grab_time` (0.2 s: a hand closed a moment
   before it gets there, on a body or a handle, still grabs; 0 = only on closing). If your game
   uses the grip for something else while the pickup is on, call `cancel_late_grab()`.
2. **The object:** a `RigidBody3D` on layer 2 (`GXDKPhysicsLayers.PICKABLE`) with its
   `CollisionShape3D`. A `RigidBody3D` with `freeze` or a `StaticBody3D` are grabbed "as static":
   the object does not move, the player does (climbing). A `GXDKRigidBodyBehaviour` child tunes
   `pivot_on_primary` and `grab_as_static_body`.
   For more, use a `GXDKGrabBehaviour` child instead (it is a `GXDKRigidBodyBehaviour`):
   `lock_position` / `lock_rotation` (flags X, Y, Z, in `constraint_space` `GRAB`, `WORLD` or
   `PARENT`) keep those axes while held, for a tray that stays level or a piece that slides on a
   table; `two_hand_scale` with `min_scale`/`max_scale` scales it with both hands; and the throw:
   `throw_velocity_scale` (1.0), `throw_smoothing_frames` (5), `throw_angular_scale` (1.0),
   `max_throw_speed` (0, no limit), or `tune_throw = false` to keep the plain physics velocity.
   Throw help: put the targets (a basket, a target) in a group and set `throw_help_group` to it;
   a throw within `throw_help_angle` (15°) of one is bent to reach it with the same speed
   (`throw_help_strength` 0 to 1).
   Signals `scale_changed(scale)`, `thrown(linear_velocity, angular_velocity)` and
   `throw_helped(target)`. Details:
   `DOC/features/grab-and-snap.md` of the kit.
3. **Where the hand goes** (optional): one or more `GXDKGrabPoint` children of the body.
   `GXDKPickup` uses the closest to the hand whose `left_hand`/`right_hand` allows it. Without a
   point, the hand goes on the surface it touches.
4. Signals: `GXDKPickup.picked_up(by, what)` and `dropped(by, what)`. The object receives
   `picked_up(pickup)` and `dropped(pickup)` if it has those methods.
5. **Using it while held** (a gun, a torch, a spray): a `GXDKHeldAction` child of each
   `GXDKPickup` (or one anywhere for all hands) calls `_xr_held_action(pickup, pressed)` on the
   held body when the trigger (`action`) is pressed and released, and
   `_xr_held_action_value(pickup, value)` every frame with the analog value. It also emits
   `pressed(pickup, what)` and `released(pickup, what)`.
6. **One function per hand** (recommended with a pointer or a teleport): a `GXDKHandFocus` child
   of each `GXDKCollisionHand`. While the hand holds something the pointer, the fingertip and the
   teleport of that hand are off (the trigger only reaches the held object); reaching for a
   grabbable hides the laser; the laser only shows on UI (`laser_on_target_only`). The default
   `order` is `[TELEPORT, TOUCH, GRAB, CUSTOM, POINTER]`: a grabbable nearby does not turn the
   fingertip off, and with the fingertip over a panel or a `GXDKPressButton` the pickup is off (a
   switch next to a door handle). For a menu,
   `lock_to(GXDKHandFocus.Function.POINTER)` on each `GXDKHandFocus.get_all()` and `unlock()` when
   it closes (a held object is dropped). The game can still switch the functions' `enabled`.
   A game tool or hand menu under the hand joins with the group `gxdk_hand_function`, an
   `enabled` property and the optional `_xr_focus_busy()` / `_xr_focus_ready()` (`CUSTOM` in
   `order`). Details: `DOC/features/hand-focus.md` of the kit.
7. **From afar** (optional): a `GXDKLongReach` child of each `GXDKCollisionHand`, next to its
   `GXDKPickup`, and a `GXDKReachable` child of each `RigidBody3D` that may be taken from afar
   (opt-in). Aiming at it highlights it and shows a thin ray; the grip then pulls it to the hand,
   where the pickup grabs it with its `GXDKGrabPoint` (`mode = PULL`), or holds it where it is,
   following the ray (`mode = HOLD_AT_RANGE`, `range_action` such as `"primary"` moves it closer or
   further). Options: `max_distance` (5 m, or per object), `aim_radius`, `pull_speed`. Signals
   `candidate_changed`, `reach_started(body, mode)`, `reach_ended(body, grabbed)`. With a
   `GXDKHandFocus` it is `LONG_REACH` and turns the pointer off while it aims at something.
   Details: `DOC/features/grab-and-snap.md` of the kit.

## Feedback: haptics, sound and highlight

A `GXDKCues` child of the grabbable (or of a `GXDKSnapZone`, a `GXDKHandle` or a
`GXDKHandleJoint`) pulses the hand, plays a sound and changes the highlight on `POINTED`,
`GRABBED`, `RELEASED`, `HELD_ACTION`, `SNAPPED`, `UNSNAPPED`, `LIMIT` and `DETENT`
(`detent_step`), without wiring signals. One amplitude and one `AudioStream` per event,
`pointed_highlight` and `held_highlight` materials. For `POINTED`, the `GXDKPointer` needs
`collide_with_bodies`. Under a `GXDKPressButton` or a `GXDKHandZone` it plays the named cues
`button_pressed`/`button_released` and `hand_entered`/`hand_held`/`hand_exited`; for the game's own
moments, `play_named(&"name", hand)` with a `GXDKCue` (amplitude, duration, sound) per name in
`custom_cues`. Details: `DOC/features/cues.md` of the kit. A highlight of the game's own goes
through `GXDKHighlight.add(self, mesh, material)` and `GXDKHighlight.remove_all(self)`, never by
writing `material_overlay`, so it does not wipe or restore the kit's highlights.

A spot that reacts to a hand coming close, resting or holding there (a palm reader, a scanner):
`GXDKHandZone` (`radius`, `hold_time`, `max_speed`, `min_speed` for a stroke or a rub; signals
`hand_entered`, `hand_held`, `hand_exited`). Details: `DOC/features/hand-zone.md` of the kit.

## Snap zones (receivers, sockets, key and lock)

A `GXDKSnapZone` (with `radius` and `detection_mask` on the object's layer) pulls and snaps a
released body; a `GXDKSnapPoint` child of the body decides which point goes to the zone. Options of
the fork: `initial_body` (snapped at the start, silently: `is_initial_capture()`),
`recapture_delay` (0.5–1 s so the player can take it out without the magnet pulling it back),
`show_preview` (a ghost where it will snap while it is held in range) and `preview_material`. Key and lock: the key's `GXDKSnapPoint` in a group and
`require_snap_point_group` with that group on the lock's zone. Signals `captured(body)`,
`released(body)`. Details: `DOC/features/grab-and-snap.md` of the kit.

**A piece the player has to tear off by hand** (a welded panel, a nailed plank, a stuck cartridge):
capture it in a `GXDKSnapZone` (`initial_body`) and make the zone keep it when grabbed.
`grab_locked = true` while it is fixed: the hand holds it, it does not move and the player does not
climb it. `pull_release_distance` (for example 0.15 m) once it can come out: the hand has to pull
that far before the zone releases it into the same hand, which goes on holding it as a normal
dynamic body; letting go earlier leaves it in place. `pull_direction` (the outward normal, in the
zone's space) counts only the pull outwards, `pull_follow` (0.02 m) lets it give way. Signals
`pull_started(body, pickup)`, `pull_progress(body, fraction)`, `pull_stopped(body)` and
`released(body)` when it comes free; a `GXDKCues` plays rising `PULL` pulses and `UNSNAPPED`. All
defaults keep the normal snap behaviour. `GXDKLongReach` cannot take it from afar. Once free it is
a real body that collides with the player: to keep the zone from snapping it back, turn the
zone's `enabled` off on `released` or give it a `recapture_delay`. Details: "Pull to release" in
`DOC/features/grab-and-snap.md` of the kit (since `1.0.0-RC11-advance.8`).

**A big piece that needs both hands** (a hatch, a door, a large plate): the same zone with
`pull_hands_required = 2` (1 by default). The pull only counts while both hands hold it, from the
moment the second grabs, and it is the smaller of the two hands' pulls; letting go with one hand
puts it back to 0. A lone hand gets `pull_needs_more_hands(body, held, required)` (when it grabs,
when the other lets go and each time it pulls the whole distance): play a voice line there; a
`GXDKCues` plays a `PULL_NEEDS_HANDS` double pulse. Once free both hands hold it, without grabbing
again. `grab_locked` still wins (no signal while welded). Without a headset: grab with each hand
(`Tab`, `G`), press `L` (linked hands) and pull with the wheel. Details: "Both hands" in
`DOC/features/grab-and-snap.md` of the kit (patch P52, since `1.0.0-RC12-advance.8`).

Items kept **on the player's body** (hips, back) and taken out with the hand, in sections, or an
item that cannot be dropped until it is placed in its snap zone: skill
[gxdk-inventory](../gxdk-inventory/SKILL.md).

## Deciding how it is grabbed: the "GXDK Grab Pose" dock

In the editor, open the object's scene, select the object and open the **GXDK Grab Pose** tab
(next to the Inspector): it enters the **edit mode**, where the object stays still and the hand is
edited, and the solver is fitted to the object's **visible meshes** (the collision shapes do not
change). Pick the hand, press **Pick point** and click the object: the palm rests there and the
fingers close until they touch it. Fine-tune with the handles (orange: the pick point, slides the
hand over the surface; blue: fingertips, close or open a finger; pink: middle joints, spread it),
Godot's gizmo (W/E), the buttons and the sliders. **Apply** saves the scene and leaves the edit
mode; **Reset** goes back to how it was when it started. It is stored in the `GXDKGrabPoint`
(transform + `finger_poses`), which works in game without the tool. One point per hand is needed
(**Mirror** creates the other hand's). User manual with screenshots:
`<kit>/DOC/features/grab-pose-manual.md`; how it works and limits:
`<kit>/DOC/features/grab-pose-tool.md`. **Without the mouse** (an `EditorScript`, a generator, an
agent): `GXDKFingerPoseSolver.solve_grab_point(body, point, normal, hand)` places the hand at that
point and normal, closes the fingers and adds the `GXDKGrabPoint` to the body, ready to save. Lower
level: `GXDKFingerPoseSolver` (`create(hand)`, `place_on_surface()`, `solve()`,
`solve_grab_pose()`) with `GXDKGrabSurface.from_body(body)` (collision shapes) or
`GXDKGrabSurface.from_meshes(body)` (visible meshes, what the dock uses; pass it as
`solve_grab_pose()`'s `surface`).

## Handles, doors, drawers, levers and knobs

`GXDKHandle` (`StaticBody3D`, layer 19) on the piece that is grabbed and `GXDKHandleJoint` on the
axis of the piece that moves, with `motion` = `HINGE`, `SLIDER` or `TWIST`, `axis`,
`min_value`/`max_value`, `value`, `locked`, `return_value` and `return_speed`. It moves without
physics and never drags or throws the player. Signals: `value_changed`, `limit_reached`,
`grabbed`, `released`. A `GXDKGrabPoint` child of the handle rules where the hand goes (the hand goes onto it even if a wall held it back when grabbing). Extras on
`GXDKHandle`: `turn_node`/`turn_degrees` (the lever turns while held), `press_action` (for example
`"trigger"`: the hand next to the handle toggles it open or closed) and `climb_when_locked` (a
locked piece becomes a handhold to climb).

## Performance (KIT-09)

**Do not enable or freeze physics by zones.** With Jolt, a sleeping body costs almost nothing and
activating a zone gives spikes of several milliseconds on the Quest. What you need is grabbables
that **fall asleep**: well placed, without `can_sleep = false` and not moved from a script every
frame. `GXDKGrabPoint` and `GXDKRigidBodyBehaviour` warn in the editor if the body has `can_sleep`
off. To watch it on the headset, add a `GXDKPhysicsMonitor` and look at the GXDK group of the
debugger's *Monitors* tab (`rigid_bodies_*`, and `physical_bones_*` for simulated ragdolls). Measurements: `<kit>/DOC/testing/physics-zones-measurements.md`.

The kit's own nodes cost little while idle (KIT-51): a `GXDKGrabBehaviour` only runs while a hand
or a `GXDKLongReach` holds its body (they wake it; nothing to call from the game), a `GXDKCues`
on an idle body returns after a quick check, and a `GXDKSnapZone` rewrites the body it holds only
when the zone moves. A body of the game's own that something holds outside the pickup or the long
reach does not wake the behaviour (it never counted as held).

## Seeing what each hand does

Add a `GXDKHandInspector` (to the scene or as an autoload) and run the game from the editor: the
debugger's **GXDK Hands** tab shows, per hand, what the pointer aims at, what the grip would grab,
what it holds and by which `GXDKGrabPoint`, and its target overrides; and what each snap zone holds.
`show_overlay = true` puts the same text in front of the camera, on the headset. Details:
`<kit>/DOC/features/debug-and-spectator.md#what-the-hands-do-gxdkhandinspector`.

## Usual mistakes

- **It is not grabbed:** the `GXDKPickup`'s mask does not include the object's layer, or the
  object has no collision shape.
- **One hand grabs in a bad posture:** the `GXDKGrabPoint` works for both hands, but the pose is
  for one. Make one point per hand.
- **The fingers go through the object or do not touch it:** solve again in the dock. If the
  visible mesh is smaller than the collision, use a negative **Finger gap**.
- **The object moves a little just after the grab:** the controller was inside the object (or
  the physical hand was held back) and the hand goes onto its grab point anyway: the object eases
  in 0.1 s to where the controller puts it (patch P66). Up to `1.0.0-RC18-advance.8` the hand
  kept that gap instead, with the fingers into the object or above it.
- **With the `body/` avatar:** for the hand to fit the shape, `GXDKShapeGrabPoint` is better
  (skill `gxdk-avatar`).
