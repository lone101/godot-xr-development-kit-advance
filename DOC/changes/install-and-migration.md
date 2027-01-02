# Installing and migrating

> **When to read:** you are going to install the kit in a game, replace the original GXDK with it,
> or move a game from `addons/godot-xr-development-kit/` to `addons/gxdk_advance/`.
> **Sources:** `tools/gxdk_path_migration.gd`, `tools/gxdk_migrate_paths.gd`, `plugin.gd`
> (P29); KIT-29, KIT-30, KIT-31. Reviewed on 2026-12-02.

The steps for a game are in the "GXDK Advance" section of the [README](../../README.md#install);
the game's Claude Code skill is `gxdk-migrate`. This page explains what is behind them.

## Install folder and plugin

Since `1.0.0-dev3-advance.7` the kit installs in **`addons/gxdk_advance/`** and `plugin.cfg` says
"GXDK Advance" with the release's version (KIT-29, patch P28). Up to `advance.6` it used upstream's
folder, `addons/godot-xr-development-kit/`. Games unzip the release zip into their root and commit
the folder (KIT-30); the zip carries `tools/`, `skills/` and `DOC/` and leaves out the files for
maintaining the kit.

GXDK Advance and the original GXDK **cannot share a project**: both declare the same `GXDK*`
classes with `class_name`, so Godot would see every class twice. One replaces the other.

## What breaks when the folder changes

Checked on 2026-12-02 in Godot 4.7.2 with a scene that still names the old folder:

| Reference | With the kit only in `addons/gxdk_advance/` |
|---|---|
| `[ext_resource ... uid="uid://..." path="res://addons/godot-xr-development-kit/..."]` | **Loads**: Godot resolves the UID to the new folder (the kit's UIDs do not change), without a warning. |
| `[ext_resource ... path="res://addons/godot-xr-development-kit/..."]` without `uid=` | Fails: "referenced non-existent resource". |
| `preload()` / `load()` in a script, `#include` in a shader | Fails: they only know paths. |
| `project.godot`: an autoload, `[editor_plugins] enabled` | Fails: the autoload is not instantiated and the plugin is not enabled. |

So the UIDs save most scenes, but not scripts or `project.godot`: the paths have to be rewritten.

## The migration tool (`tools/`)

`tools/gxdk_path_migration.gd` (no `class_name`, so it runs in a game whose class cache still
points to the old folder) scans the game's `.tscn`, `.tres`, `.gd`, `.cs`, `.gdshader`,
`.gdshaderinc`, `.cfg` and `project.godot`, skipping hidden folders (`.godot/`, `.git/`) and both
kit folders, and replaces `res://addons/godot-xr-development-kit/` with `res://addons/gxdk_advance/`.
It keeps each file's line endings and a UTF-8 byte order mark (common in `.cs` files), and writes
each file to `<file>.gxdk_migration_tmp` first and then renames it over the original, so an
interrupted run never leaves a file cut in half. It reports:

- the files that change and how many paths each one has;
- files that still name the old folder without `res://` (export presets, tools): to check by hand
  (`CHECK BY HAND`);
- text files that name the old folder but are not valid UTF-8 (a Latin-1 comment, a stray byte):
  left byte for byte as they are, because decoding and writing them back would corrupt them; change
  their paths by hand (`NOT MIGRATED`, exit code 1 on the command line);
- binary resources (`.scn`, `.res`, `.material`, `.mesh`, `.shape`, `.anim`) that name the old
  folder: they are not rewritten; open each one in the editor after the migration and save it again
  (it finds the kit's file by its UID and writes the new path) (`RE-SAVE IN THE EDITOR`);
- whether `addons/godot-xr-development-kit/` is still in the game (it has to go);
- files it could not write (exit code 1 on the command line).

Two ways to run it:

- **Command line**, with the editor closed (recommended: nothing is loaded from the old paths):

  ```powershell
  godot --headless --path . -s res://addons/gxdk_advance/tools/gxdk_migrate_paths.gd -- --dry-run
  ```

  Without `--dry-run` it writes. Errors after the report about the old folder are the game's own
  `project.godot` loading its old autoload: expected, and gone after the migration.
- **Editor**, Project > Tools > "GXDK Advance: Migrate Paths from GXDK..." (the plugin has to be
  enabled, patch P29): a preview dialog, then the rewrite when confirmed, also of the project
  settings the editor holds in memory (so it does not save the old ones again), and a dialog that
  restarts the editor **without saving the open scenes** (they would write the old paths back).

Then delete the game's `.godot/` (the import and class caches) and reopen the editor.

## Updating a game to `1.0.0-RC19-advance.8` (the hand on its grab point while held, #117)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:**
   - **The hand stays on its grab point while it holds something** (patch P66): the gap between
     the physical hand and the controller when grabbing no longer stays until the release
     ([grab and snap](../features/grab-and-snap.md#gxdkpickup-child-of-the-hand)). Remove any
     workaround the game added for that gap (putting the hand back on the point after the grab,
     re-adding the pickup's target override, nudging grab points to make up for it) and look again
     at grab poses that were tuned with the gap in them.
   - **The object eases in:** right after the grab it goes from where it is to where the controller
     puts it in 0.1 s, instead of in one physics step. A grab point a few centimetres from the hand
     glides onto it instead of snapping. Code of the game that reads the object's pose in the same
     frame as `picked_up` and expects it already in the hand should wait those 0.1 s.
3. **New, optional:** nothing.
4. Coming from an earlier release, also follow the RC18 steps below.

## Updating a game to `1.0.0-RC18-advance.8` (pause without input focus, #116)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:** none.
3. **New, optional:** `GXDKFocusPause`, a node that notices the system menu or the headset taken
   off, hides the hands and lets the game pause
   ([staging and loading](../features/staging-and-loading.md#gxdkfocuspause-node-the-system-menu-or-the-headset-taken-off-fork-issue-116)).
   It replaces a game's own `session_visible` / `session_focussed` code.
   `GXDKStaging.is_loading()` tells whether a stage switch is under way: do not pause the tree then.
4. Coming from an earlier release, also follow the RC17 steps below.

## Updating a game to `1.0.0-RC17-advance.8` (late grab, held body removed, time stopped, #112-#114)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:**
   - **Grabbing is more forgiving, and on by default:** a hand closed up to 0.2 s before it gets
     to a grabbable or a handle now grabs it (`GXDKPickup.late_grab_time`). Set it to 0 on the
     pickups that must keep the old behaviour. A function of the game that uses the grip while
     the pickup is on calls `cancel_late_grab()` while it has it (the long reach and the inventory
     already do; a function behind `GXDKHandFocus` needs nothing, the pickup is off).
   - **A held object that is disabled or removed is let go:** `dropped` and `dropped()` as usual,
     and a disabled body is not grabbed. Remove any `drop_held_object()` or error workaround the
     game added around it. A game that disabled what the hand holds and expected it to stay there
     uses `disable_mode = DISABLE_MODE_KEEP_ACTIVE` on the body.
   - **While `Engine.time_scale` is 0** the locomotion handler does not run its movement providers
     (nor `move_and_slide()`), and the force functions and the PID give nothing. A provider of the
     game that had to act with time stopped (in `_process_locomotion()`) has to do it elsewhere.
3. **New, optional:** `GXDKPickup.late_grab_time` and `GXDKPickup.cancel_late_grab()`.
4. Coming from an earlier release, also follow the RC16 steps below.

## Updating a game to `1.0.0-RC16-advance.8` (fade away from the camera, simulator, dock, #109-#111)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:** a `GXDKEffectFade` that is not under a camera now covers the view
   (before, it was culled when its spot was out of view) and its message faces the current
   camera: remove any workaround the game added for it (a fade moved under the camera, its own
   `extra_cull_margin`). `GXDKDesktopSimulator.activate()` from a scene that keeps it off now
   stays until the next scene change, and `deactivate()` from one that does not stays off: remove
   any deferred or repeated call added to get round it. The simulator's "off in this scene" line
   now names the rule (`gxdk_no_desktop_simulator`, `disabled_path_prefixes: <prefix>` or
   `activation_filter`).
3. **New, optional:** nothing; the finger pose dock shows the source of every slider.
4. Coming from an earlier release, also follow the RC15 steps below.

## Updating a game to `1.0.0-RC15-advance.8` (finger poses per controller state, #105-#108)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:** in game, none for the profiles the game has (a profile without
   `state_poses` poses the fingers as before). In the "GXDK Finger Poses" dock, editing a finger
   that is not of the final pose now sets it apart in that controller state only (before, it
   edited the pose it came from: the index of *Thumb up* was *Hand at rest*'s); applying into an
   existing `GXDKHandProfile` file keeps its other poses and leaves a `<file>.<date>.bak` copy
   next to it (add `*.bak` to the game's `.gitignore` or delete them); selecting the player's root
   proposes its avatar. `GXDKControllerFingersModifier3D.compute_closures()` returns one more key,
   `"inputs"`: a game that walks its keys as fingers must skip it.
3. **New, optional:** `GXDKHandProfile.state_poses` (with `get_state_pose()`,
   `has_state_finger()`, `STATE_NAMES`), `GXDKControllerFingersModifier3D.state_poses`,
   `STATES` and `get_finger_values()`
   ([fingers](../body/fingers-and-grab.md#6--a-profile-per-hand-model-gxdkhandprofile),
   [manual](../features/finger-pose-manual.md#the-fingers-of-another-pose)), and
   `GXDKPlayerAvatar.rebuild()`.
4. **Worth doing:** a hand profile overwritten by the dock before RC15 (it lost its other poses)
   has to be made again or taken from the game's history; then fix the fingers that should differ
   in one state only (in *Thumb up*, the index) in that final pose.
5. Coming from an earlier release, also follow the RC14 steps below.

## Updating a game to `1.0.0-RC14-advance.8` (hand size, 3D inventory view, #70, #62)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

> **Signature change: `GXDKInventoryView.get_tile_position(tile: Node)`** (it was
> `tile: Control`). A game script that extends `GXDKInventoryView` and overrides
> `get_tile_position()` no longer parses until its parameter's type is `Node`. Callers need no
> change (a `Control` is a `Node`).

1. **Renamed or removed API:** none; the one signature change is the one above.
2. **Changed behaviour:** the avatar's palm (IK arms and full body) now lands on the GXDK palm
   with a scaled model; before, it was off by the hand bone's offset times the scale's error
   (10.4 mm in `IK_ARMS` and 1.4 mm in `FULL_BODY` with the mannequin). Review grab poses or
   offsets the game tuned by eye against the old position. Setting `GXDKBodyInventory.view` while
   the game runs now closes the open view and connects the new one (before, the new view's
   `chosen` was not connected).
3. **New, optional:** `GXDKPlayerAvatar.body_hand_scale` and `arms_hand_scale` (a model whose
   hands look too big or too small; replaces scaling the hand bones from the game,
   [hand size](../body/full-body.md#hand-size-fork-issue-70));
   `GXDKInventoryView3D` (`components/inventory/gxdk_inventory_view_3d.tscn`, set on
   `GXDKBodyInventory.view`) and `GXDKItemDefinition.miniature_mesh`
   ([3D view](../features/inventory.md#the-3d-view-gxdkinventoryview3d)).
4. Coming from an earlier release, also follow the RC13 steps below.

## Updating a game to `1.0.0-RC13-advance.8` (resting on the floor, seats, holding the body, #97-#104)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:** the player now rests **on** the floor (P53). Before, `GXDKRaycastBody`
   rested the body 0.192 m below it at 60 Hz, about 0.158 m at 72 Hz, 0.124 m at 90 Hz and
   0.090 m at 120 Hz, so **the eyes are about 16 cm higher at 72 Hz** (calculated; not measured on
   the headset). Review offsets, colliders, triggers and tests placed against the old height;
   `GXDKRaycastBody.compensate_gravity = false` gives the old behaviour back. Without XR running,
   `Couldn't locate head tracker!` is now one warning per run (P60): a test that counted that
   error must count the warning.
3. **New, optional** (defaults keep RC12's behaviour), with what each can replace in a game:
   `GXDKSeatAnchor` (a game's own recentring at a marker,
   [seats](../features/locomotion.md#seating-or-placing-the-player-gxdkseatanchor-patch-p54));
   `GXDKLocomotionHandler.body_locked` / `hold_body()` (turning `GXDKRaycastBody` and
   `GXDKPhysicalMovementHandler` off by name,
   [holding the body](../features/locomotion.md#holding-the-body-patch-p55));
   `GXDKTeleport.follow_locomotion_enabled` (turning the teleports off by hand with locomotion)
   and `get_locomotion_handler()` from any node below the body (walking up the parents);
   `GXDKMantleMovement.get_last_handhold()` (remembering the last grabbed ledge);
   `GXDKHandZone.min_speed` (measuring the hand's speed around a zone,
   [hand zone](../features/hand-zone.md)); `GXDKDesktopSimulator.disabled_path_prefixes` and
   `activation_filter` (turning it off after it already started,
   [desktop simulator](../features/desktop-simulator.md)).
4. Coming from an earlier release, also follow the RC12 steps below.

## Updating a game to `1.0.0-RC12-advance.8` (pull to release with both hands, #96)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:** none for snap zones with `pull_hands_required` at its default (1): the
   first hand pulls, as in RC11. The only difference there: while a second hand also holds a body
   a zone keeps, the `PULL` haptic pulses of `GXDKCues` now reach that hand too. A game that
   compares `GXDKCues.Event` values by number: `PULL_NEEDS_HANDS` is added last, after `PULL`.
3. **New, optional:** `GXDKSnapZone.pull_hands_required` (2 = both hands), the signal
   `pull_needs_more_hands(body, held, required)` and `get_pull_pickups()`
   ([both hands](../features/grab-and-snap.md#both-hands-fork-issue-96-patch-p52));
   `GXDKCues.pull_needs_hands_amplitude`, `pull_needs_hands_gap` and `pull_needs_hands_sound`. The
   desktop simulator links the hands with `L` (`linked_hands`).
4. Coming from an earlier release, also follow the RC11 steps below.

## Updating a game to `1.0.0-RC11-advance.8` (rolled player, #94; pull to release, #95)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:** none for an upright player and for snap zones with their defaults. With
   the player body rolled or upside down (and `GXDKLocomotionHandler` off), the `IK_ARMS`
   shoulders, the inventory view and the fade's message now follow the body's up
   ([rolled player](../features/locomotion.md#a-body-rolled-or-upside-down-in-free-flight-fork-issue-94-patch-p50)).
   A game that compares `GXDKCues.Event` values by number: `PULL` is added last, after `CUSTOM`.
3. **New, optional:** `GXDKSnapZone.grab_locked`, `pull_release_distance`, `pull_direction`,
   `pull_follow` and the signals `pull_started`, `pull_progress`, `pull_stopped`, for pieces the
   player tears off by hand ([pull to release](../features/grab-and-snap.md#pull-to-release-pieces-torn-off-by-hand-fork-issue-95-patch-p51));
   `GXDKCues.pull_amplitude`, `pull_steps`, `pull_sound` and `play()`'s `strength`. The desktop
   simulator rolls the head with `Q` / `E` and levels it with `X`.
4. Coming from an earlier release, also follow the RC10 steps below.

## Updating a game to `1.0.0-RC10-advance.8` (head in a wall, #92)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Renamed or removed API:** none.
2. **Changed behaviour:** when the head goes into a wall, the black fade now shows an arrow under
   its message that points where to move. To keep the old screen, set `fade_show_arrow = false`
   on the player's `XROrigin3D/GXDKPhysicalMovementHandler`.
3. **New, optional:** `player_head_collision_mode` on that node: `FADE` (default), `FADE_TO_PASSTHROUGH`
   (the fade shows the real world; on the Quest it needs the vendors plugin's passthrough
   setting) or `PUSH_BACK` (the player cannot go through, and the stage shifts against the real
   room). `GXDKEffectFade.passthrough` and `arrow_direction`, off, for a game's own fades
   ([head in a wall](../features/locomotion.md#head-in-a-wall-fork-issue-92-patch-p49)).
4. Coming from an earlier release, also follow the RC9 steps below.

## Updating a game to `1.0.0-RC9-advance.8` (stage loading fix, #91)

Same Godot (4.8). **Every game on RC8 should take it:** RC8's `GXDKStaging` loaded stages with
sub-threads, which with a GPU can freeze the game or never finish loading (P47, KIT-54). Unzip the
release over `addons/gxdk_advance/` as usual (delete the old folder first) and commit it alone.

1. **Renamed or removed API:** none.
2. **New, optional:** `GXDKStaging.load_with_sub_threads` (**Loading Screen** group), off. Leave
   it off; turn it on only after loading every stage with it on the target device.
3. **Changed behaviour:** stages load on one thread, as before RC8 (in RC8 about 12 % faster
   headless). The loading screen still does no work while hidden.
4. Coming from an earlier release, also follow the RC8 steps below.

## Updating a game to `1.0.0-RC8-advance.8` (optimizations, #81-#90)

Same Godot (4.8). Unzip the release over `addons/gxdk_advance/` as usual (delete the old folder
first) and commit it alone.

1. **Moved API:** `GXDKArmsModifier3D.shapes_from_points()` is now
   `GXDKAvatarCollisionHand.shapes_from_points()` (same arguments). Nothing else was renamed or
   removed.
2. **New, optional:** `GXDK.update_body_exclude()`; `GXDKGrabBehaviour.wake()`;
   `GXDKFrameLimitedSubViewport.update_on_change` and `request_update()` (P46, off by default);
   `GXDKBoneStretch.use_skin_scale`; `GXDKPhysicsMonitor.get_running_engine()`.
3. **Changed behaviour:**
   - `GXDKFullBodyModifier3D` and `GXDKControllerFingersModifier3D` smooth with the engine's
     delta, and `GXDKStaging.minimum_loading_screen_time` counts engine time (P42): with
     `Engine.time_scale` other than 1 they follow it. At normal speed nothing changes.
   - `GXDKControllerFingersModifier3D` reads its poses once: a `GXDKFingerPoses` whose values a
     game changes at run time is seen after `emit_changed()` on it or after assigning it again.
   - `GXDKAvatarCollisionHand` does not move a shape that moved less than 0.5 mm or turned less
     than 0.5° (`SHAPE_MOVE_THRESHOLD`, `SHAPE_TURN_THRESHOLD`).
   - The arm stretch goes into the bones' skin scale (`Skeleton3D.set_bone_skin_scale()`, KIT-50)
     when the bone points along one of its axes; the skins are duplicated only for bones that do
     not. A game that writes the skin scale of the avatar's arm bones, or uses a
     `RetargetModifier3D` with `copy_bone_skin_scale` onto that skeleton, must leave those bones to
     the arms modifier.
   - `GXDKGrabBehaviour` processes physics frames only while a `GXDKPickup` or `GXDKLongReach` has
     the body; a game that takes a body another way calls `wake()`.
   - `GXDKSnapZone` writes its captured body only when the zone or the body moved, so a snapped
     body can fall asleep.
   - `GXDKVirtualKeyboard3D`'s viewport is a `GXDKFrameLimitedSubViewport` that renders on change;
     the inventory view renders on change too.
   - `GXDKStaging` loads stages with sub-threads; `GXDKLoadingScreen` does not process while
     hidden.
4. **Content that renders on change:** a game that turns `update_on_change` on for its own panel
   calls `request_update()` after changes the viewport cannot see (`modulate`, a moving `Node2D`,
   shader `TIME` or parameters, animated or video textures), or leaves it off (KIT-52).
5. Copy or relink the game skills (`addons/gxdk_advance/skills/`).

## Updating a game to `1.0.0-RC7-advance.8` (Godot 4.8, KIT-43)

This release targets Godot 4.8 and its files are already in 4.8's format, so opening the kit's
scenes in a 4.8 editor no longer changes `addons/gxdk_advance/`. For a game that moves to it:

1. Move the game to Godot 4.8 first, then unzip the release over `addons/gxdk_advance/` (delete
   the old folder before, so removed files go) and commit it alone. Reimport (delete `.godot/`).
2. **Renamed or removed API:** none. New, optional: `GXDKItemDefinition.scene_path`,
   `get_scene()` and `has_scene()`; `GXDKDesktopSimulator.INTERFACE_NAME`;
   `GXDKUI2Din3D.always_on_top` / `render_priority` and `GXDKPointer.laser_on_top` /
   `laser_render_priority` (P40, off by default).
3. **Changed behaviour:**
   - While the desktop simulator is active, `XRServer` has one more initialised interface,
     `GXDKDesktopSimulator` (never primary). Game code that treats "any initialised interface" as
     "XR is running" must look for OpenXR or `XRServer.primary_interface` instead. The simulator's
     view now uses the camera's `fov` again (with 4.8 and the previous kit it did not).
   - `GXDKTeleport`'s ray no longer takes the hand's scale: with a scaled player or hand, it
     reaches `raycast_max_distance` exactly (it was scaled before).
   - `GXDKForearmCollision`, `GXDKFingertipTouch` and the grab surface probe use
     `intersect_shape_into`; with Jolt in 4.8 a concave mesh gives one result per shape (it was
     one per triangle), which only lets other bodies show among the results.
   - A `GXDKCollisionHand` freed in game removes its collision exception from its parent body
     (P41); a hand that is only reparented keeps it, as before.
4. **Scenes to check once:** a game scene that instances `gxdk_loading_screen.tscn` with
   `[editable path]` (often the main scene): remove the logo's saved `transform` override, and
   drop the `[editable path]` if the game does not change anything inside it, because Godot 4.8
   writes copies of the loading screen's local-to-scene materials and meshes into a scene that has
   it (same values, harmless). Scenes that instance `gxdk_inventory_view.tscn` or
   `gxdk_inventory_view_ui.tscn` with editable children: remove saved `theme_override_styles/panel`
   and separation overrides that came from the style (the style applies them at run time).
   Scenes that need an `[editable path]` to the player (`[editable path="Player"]` for the
   avatar's arms) keep it.
5. **Memory:** switch item definitions to `scene_path` (clear `scene`) so the inventory does not
   load every item's models and textures with the player. Prefer `tags` over
   `accept_groups` for those items.
6. Copy or relink the game skills (`addons/gxdk_advance/skills/`): `gxdk-no-headset` names the 4.8
   executable and `gxdk-inventory` recommends `scene_path`.

## Tests

- `tests/test_path_migration`: a fake game in `user://` with the old paths in `project.godot`
  (autoload and plugin), a scene (with and without `uid=`, CRLF), a script, a C# script with a
  byte order mark, a shader and a resource, plus a Latin-1 script and a binary `.scn` with the old
  path; it runs the command line in a second Godot process with `--dry-run` (nothing written)
  and for real (only the `res://` paths change, the byte order mark is kept, the Latin-1 script is
  reported and left byte for byte (before 2026-12-02 it was rewritten with its `é` replaced), the
  binary scene is listed to re-save, warnings for the old folder and a bare mention, no temporary
  file left, a second run changes nothing), and checks the UID resolution of the table above.
- `tests/editor/gxdk_test_path_migration/`: in the headless editor, the Project > Tools entry, the
  preview, the rewrite on confirming and the project settings in memory.
