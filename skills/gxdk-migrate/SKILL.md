---
name: gxdk-migrate
description: Move a game to the GXDK Advance kit from GodotVR's original Godot XR Development Kit, from an earlier GXDK Advance in addons/godot-xr-development-kit or from XR Tools — replacing the addon with the release zip in addons/gxdk_advance, rewriting the game's res:// paths with the kit's migration tool (tools/gxdk_migrate_paths.gd), checking scenes with [editable path], and what changes in behaviour (patches P1-P41), including the move to Godot 4.8 (1.0.0-RC7-advance.8). Use it when installing, updating or replacing the kit, or when you see errors about classes or paths that no longer exist after updating it.
---

# Migrating a game to GXDK Advance

Paths from the game's root: the kit is in `addons/gxdk_advance/` (below, `<kit>`). Do
the migration **on a branch of the game**, never on `main`, and run its headless tests at the end
(skill `gxdk-no-headset`).

## Installing or updating the kit

The kit is a copy committed with the game (KIT-30): the release zip
(`gxdk-advance-<tag>.zip`, from the fork's GitHub releases) unzipped into the game's root creates
`addons/gxdk_advance/`. The version shows in Project Settings > Plugins ("GXDK Advance") and in
the zip's name. To update, on a branch: delete `addons/gxdk_advance/`, unzip the new release,
review the diff and check what changed in `<kit>/DOC/changes/releases.md`.

```powershell
Remove-Item -Recurse -Force addons/gxdk_advance -ErrorAction SilentlyContinue
Expand-Archive "$env:USERPROFILE\Downloads\gxdk-advance-<tag>.zip" -DestinationPath .
```

If the game has the kit as a git submodule instead (the alternative), check out the new tag in
`addons/gxdk_advance` and commit the submodule.

## To `1.0.0-RC19-advance.8` (the hand on its grab point while held)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API removed or renamed.

- **The hand stays on its grab point while held** (P66): the gap it had from the controller when
  grabbing no longer stays until the release. Remove the game's workarounds for it (putting the
  hand back on the point after the grab, re-adding the pickup's target override, grab points moved
  to make up for the gap) and check the grab poses again (skill `gxdk-grab`).
- **The object eases into the hand in 0.1 s** instead of one physics step. Code that reads its
  pose right at `picked_up` and expects it already in the hand waits those 0.1 s.

From before RC18, also follow the RC18 section.

## To `1.0.0-RC18-advance.8` (pause without input focus)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API removed or renamed, and nothing
changes until the game adds the new node.

- **New `GXDKFocusPause`:** `focus_lost` when the system menu opens or the headset comes off. If
  the game connects `session_visible` / `session_focussed` itself to pause, replace that code
  (skill `gxdk-player`, "Pausing without input focus").
- **New `GXDKStaging.is_loading()`** (P65): replace any read of the private `_is_loading`.

From before RC17, also follow the RC17 section.

## To `1.0.0-RC17-advance.8` (late grab, held body removed, time stopped)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API removed or renamed.

- **A hand closed a moment early now grabs** (`GXDKPickup.late_grab_time`, 0.2 s by default).
  Search the game for its own uses of the grip while the pickup is on and call
  `cancel_late_grab()` there; set 0 on a pickup that must only grab on closing.
- **A held object that is disabled or removed from the tree is let go**, with `dropped` as usual.
  Remove the game's workarounds; `disable_mode = DISABLE_MODE_KEEP_ACTIVE` keeps it in the hand.
- **With `Engine.time_scale = 0`** the movement providers do not run. Remove workarounds against
  NaN arms (restoring the avatar, a `time_scale` of 0.0001 instead of 0); a provider of the game
  that must act with time stopped does it outside `_process_locomotion()`.

From before RC16, also follow the RC16 section.

## To `1.0.0-RC16-advance.8` (fade away from the camera, simulator, dock)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API removed or renamed.

- **A `GXDKEffectFade` that is not under the camera** (under a stage's root, for example) now
  covers the view and shows its message in front of the camera. Remove the game's workaround (a
  fade moved under the camera, its own `extra_cull_margin` on the quad).
- **`GXDKDesktopSimulator.activate()` from a scene that keeps it off** (also from its
  `_ready()`) now stays on until the next scene change; `deactivate()` likewise stays off.
  Remove deferred or repeated calls added to get round it.
- The "GXDK Finger Poses" dock shows next to every slider where its finger comes from
  ("← inherited from Hand at rest", "· this pose").

From before RC15, also follow the RC15 section.

## To `1.0.0-RC15-advance.8` (finger poses per controller state)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API removed; in game nothing changes
for the game's current hand profiles.

- **A finger that should differ in one controller state only** (the index curled with the thumb
  up): in the "GXDK Finger Poses" dock, edit it in that final pose. Since RC15 it is set apart
  there (`GXDKHandProfile.state_poses`) and the pose it inherited from does not change; before,
  it edited that pose (the index of *Thumb up* was *Hand at rest*'s).
- **A profile file the dock overwrote before RC15** (applying the generic hand into it left only
  that pose): make it again or take it from the game's history. Now the dock keeps the other
  poses and leaves a `<file>.<date>.bak` copy; ignore or delete `*.bak` in the game.
- `GXDKControllerFingersModifier3D.compute_closures()` returns one more key, `"inputs"`: skip it
  if the game walks the keys as fingers.
- `GXDKPlayerAvatar.rebuild()` is new; the avatar also rebuilds its model by itself in the editor
  after a script reload.

From before RC14, also follow the RC14 section.

## To `1.0.0-RC14-advance.8` (hand size, 3D inventory view)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. Nothing new is on by default; no
API removed.

**Signature change: `GXDKInventoryView.get_tile_position(tile: Node)`** (was `tile: Control`).
Search the game for `get_tile_position`: a script that extends `GXDKInventoryView` and overrides
it does not parse until the parameter is `Node`; callers need no change.

**One change in behaviour:** with a scaled model the avatar's palm now lands on the GXDK palm
(it was off by the hand bone's offset times the scale's error: 10.4 mm in `IK_ARMS`, 1.4 mm in
`FULL_BODY` with the mannequin). Hand poses or offsets the game tuned by eye against the old
position may need a look. Setting
`GXDKBodyInventory.view` at run time now closes the open view and connects the new one. What
each new piece can replace in a game:

- **Hands too big or too small** (#70): `GXDKPlayerAvatar.body_hand_scale` (`FULL_BODY`) and
  `arms_hand_scale` (`IK_ARMS`) replace scaling the hand bones from the game (which sheared the
  fingers or moved the grab): the hand scales uniformly about the palm's centre, and the
  fingertip, the hand's shapes and the grab clearances follow.
- **A 3D inventory** (#62): `GXDKInventoryView3D` (instance
  `<kit>/components/inventory/gxdk_inventory_view_3d.tscn` under the body inventory and set it on
  `GXDKBodyInventory.view`) replaces a game's own 3D tiles; `GXDKItemDefinition.miniature_mesh`
  gives an item a light model for its tile. Skill `gxdk-inventory`.

From before RC13, also follow the RC13 section.

## To `1.0.0-RC13-advance.8` (the player rests on the floor, seats, holding the body)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API changed or removed. **One change
in behaviour:** `GXDKRaycastBody` now rests the body on the floor (P53). Before, it rested below
it by `g · delta` over the PID gain: 0.192 m at 60 Hz, about 0.158 m at 72 Hz, 0.124 m at 90 Hz,
0.090 m at 120 Hz and 0.674 m with `Engine.time_scale = 4`. So **the player's eyes are higher than
before, about 16 cm at 72 Hz** (calculated, not measured on the headset), and the same at every
physics rate. Review what the game placed against the old height: an offset added to the floor,
the camera or the `XROrigin3D`, colliders or triggers at head or hand height, eye-level signs, a
test that expected the old height. `GXDKRaycastBody.compensate_gravity = false` gives the old
behaviour back. Everything else keeps today's behaviour with its defaults; what each new piece can
replace in a game:

- **Seating or placing the player at a marker** (P54): `GXDKSeatAnchor` (`seat()`, `release()`,
  `eye_height`, `hold_body`, `stop_locomotion`, signals `seated`/`released`) replaces a game's own
  recentring code (waiting for the head pose, turning the origin, setting the eye height), often
  repeated in every stage.
- **Holding the body still** (P55): `GXDKLocomotionHandler.body_locked`, `hold_body(who)`,
  `release_body(who)`, `is_body_held()`, signal `body_held_changed(held)`. Replaces turning off
  `GXDKRaycastBody`, `GXDKPhysicalMovementHandler` or the handler by node name, and setting the
  velocity to zero every frame. Note that `locomotion_enabled = false` alone still applies gravity,
  drag and `move_and_slide()`, as before.
- **Teleport and `locomotion_enabled`** (P56): `GXDKTeleport.follow_locomotion_enabled = true`
  replaces turning every teleport off by hand when the game stops locomotion; a held body never
  aims. `GXDKLocomotionHandler.get_locomotion_handler(node)` accepts any node below the body,
  replacing a walk up the parents.
- **Which handhold the mantle climbed from** (P57): `GXDKMantleMovement.get_last_handhold()`
  (and `mantle_to(target, handhold)`) replaces remembering the last grabbed ledge in the game.
- **Stroking or rubbing gestures** (P58): `GXDKHandZone.min_speed` and `get_hand_speed()` replace a
  game's own speed measurement around a hand zone.
- **Deciding before the desktop simulator turns on** (P59):
  `GXDKDesktopSimulator.disabled_path_prefixes` or the static `activation_filter` (a
  `Callable(path) -> bool`, set before it enters the tree) replace an autoload that turned the
  simulator off after it had already started.
- **"Couldn't locate head tracker!"** (P60): without XR running it is now one warning per run
  (`GXDK: no head tracker and XR is not running ...`); with XR it stays an error. A log filter or
  test that ignored that error can go; a test that counted it must count the warning.

From before RC12, also follow the RC12 section.

## To `1.0.0-RC12-advance.8` (pull to release with both hands)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API changed or removed; snap zones with
the default `pull_hands_required` (1) behave as in RC11, except that a second hand holding a body a
zone keeps now also gets the `PULL` pulses. New and optional: `GXDKSnapZone.pull_hands_required = 2`
for a big piece that only comes off with both hands, the signal `pull_needs_more_hands` (for a
voice line) and `get_pull_pickups()`: see the `gxdk-grab` skill; `GXDKCues.Event.PULL_NEEDS_HANDS`
is added after `PULL`. The desktop simulator links the hands with `L`. From before RC11, also
follow the RC11 section.

## To `1.0.0-RC11-advance.8` (rolled player, pull to release)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API changed or removed. An upright
player and snap zones with their defaults behave as before. With the body rolled or upside down in
zero g (locomotion handler off), the `IK_ARMS` shoulders, the inventory view and the fade's
message follow the body's up. New and optional: `GXDKSnapZone.grab_locked` and
`pull_release_distance` (with `pull_direction`, `pull_follow` and the signals `pull_started`,
`pull_progress`, `pull_stopped`) for a piece the player has to tear off by hand: see the
`gxdk-grab` skill; `GXDKCues.Event.PULL` is added after `CUSTOM`. From before RC10, also follow
the RC10 section.

## To `1.0.0-RC10-advance.8` (head in a wall)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. No API changed. The one visible change:
when the head goes into a wall, the black fade shows an arrow under its message pointing where to
move; `fade_show_arrow = false` on `XROrigin3D/GXDKPhysicalMovementHandler` hides it. New and
optional on that node, `player_head_collision_mode`: `FADE` (default), `FADE_TO_PASSTHROUGH`
(over the real world; Quest needs the vendors plugin's passthrough setting) or `PUSH_BACK` (the
player cannot go through; the stage shifts against the real room). A game that tests the fade's
nodes should know `GXDKEffectFade` now has an arrow under its message. From before RC9, also
follow the RC9 section.

## To `1.0.0-RC9-advance.8` (stage loading fix)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. **A game on RC8 should update:** RC8's
`GXDKStaging` loaded stages with sub-threads, which with a GPU (D3D12 on the desktop, Vulkan on
the headset) can freeze the game or never finish the load, while headless tests pass. RC9 loads
on one thread again. No API changed; the only addition is `GXDKStaging.load_with_sub_threads`, off:
leave it off unless every stage has been loaded with it on the target device. A game whose
tests waited for the first stage forever with RC8, in a window, needs nothing else. From before
RC8, also follow the RC8 section.

## To `1.0.0-RC8-advance.8` (optimizations)

Same Godot 4.8; replace `addons/gxdk_advance/` as usual. Only one API moved:
`GXDKArmsModifier3D.shapes_from_points()` is now `GXDKAvatarCollisionHand.shapes_from_points()`.
Check once:

- Game code that changes a `GXDKFingerPoses` used by `GXDKControllerFingersModifier3D` at run
  time calls `emit_changed()` on it (the modifier reads poses once).
- Game code that takes a body with a `GXDKGrabBehaviour` without `GXDKPickup` or
  `GXDKLongReach` calls `behaviour.wake()`.
- A game panel with `GXDKFrameLimitedSubViewport.update_on_change` (off by default) calls
  `request_update()` after `modulate`, shader or animated texture changes.
- With `Engine.time_scale` other than 1, finger and full-body smoothing and the minimum loading
  screen time now follow it.

## To `1.0.0-RC7-advance.8` and Godot 4.8

Since this release the kit targets Godot 4.8 and is saved in its format (KIT-43). Move the game to
4.8 first, then update the kit; if the 4.8 editor still changes files inside
`addons/gxdk_advance/`, revert them (games never edit the kit). No API was renamed or removed.
Then, once:

- A scene that instances `gxdk_loading_screen.tscn` with `[editable path]` (often `main.tscn`):
  remove the saved `transform` of `SpinningLogo`, and the `[editable path]` if nothing inside is
  changed (4.8 writes copies of its local-to-scene materials into such a scene).
- Scenes with editable children of `gxdk_inventory_view*.tscn`: remove the
  `theme_override_styles/panel` and separation overrides (the style applies them at run time).
- Item definitions: `scene_path` instead of `scene`, so the player does not load every item.
- Menus hidden by walls: `always_on_top` on the `GXDKUI2Din3D` and `laser_on_top` on the
  pointer (P40) instead of a game-side `custom_material`.
- Code that takes any initialised `XRInterface` for a headset: with the desktop simulator active
  there is one more, `GXDKDesktopSimulator`; look for OpenXR or `XRServer.primary_interface`.

Details: `<kit>/DOC/changes/install-and-migration.md#updating-a-game-to-100-rc7-advance8-godot-48-kit-43`.

## From `addons/godot-xr-development-kit/` (the original GXDK, or GXDK Advance up to advance.6)

Since `1.0.0-dev3-advance.7` the kit installs in `addons/gxdk_advance/` (KIT-29), not in
upstream's `addons/godot-xr-development-kit/`. With the **editor closed**:

GXDK Advance and the original GXDK cannot share a project (the same `GXDK*` classes): one
replaces the other.

1. Delete `addons/godot-xr-development-kit/` (or `git submodule deinit` and `git rm` it if it was a
   submodule) and unzip the new release, which creates `addons/gxdk_advance/`.
2. Preview the path changes with the kit's migration tool (it only needs Godot; `godot` is the
   Godot 4.8 executable, on Windows the `_console.exe` one), from the game's root:

   ```powershell
   godot --headless --path . -s res://addons/gxdk_advance/tools/gxdk_migrate_paths.gd -- --dry-run
   ```

   It lists every file of the game (scenes, resources, `.gd` and `.cs` scripts, shaders, `.cfg`,
   `project.godot` with its autoloads and `editor_plugins/enabled`) that names
   `res://addons/godot-xr-development-kit/`, skipping `.godot/` and the kit folders. Errors after
   the report about the old folder come from the game's `project.godot` itself: expected.
3. Run it again without `--dry-run`: it rewrites them as `res://addons/gxdk_advance/`, keeping
   encodings and line endings. Fix by hand what it lists as `CHECK BY HAND` (mentions without
   `res://`: export presets, tools, `.gitignore`) and `NOT MIGRATED` (text files that are not valid
   UTF-8, left untouched), open and save again in the editor each `RE-SAVE IN THE EDITOR` (binary
   `.scn`/`.res` resources), delete the old folder if it warns about it, and
   update the game's skill junctions (`<kit>/skills/README.md`).
4. Delete the game's `.godot/` folder (the import cache, with the old paths) and reopen the editor:
   it re-imports, rebuilds the UID cache and lists "GXDK Advance" in Project Settings > Plugins.
   Enable it if it is off, restart the editor and run the game's headless tests.

With the editor open and the plugin enabled, the same tool is in Project > Tools > "GXDK Advance:
Migrate Paths from GXDK...": a preview, the rewrite when confirmed and a restart of the editor
without saving the open scenes (save first).

**By hand**, if Godot cannot be run from a terminal (PowerShell, from the game's root; UTF-8
without a BOM, line endings kept):

```powershell
$old = 'res://addons/godot-xr-development-kit/'; $new = 'res://addons/gxdk_advance/'
Get-ChildItem -Recurse -File -Include *.tscn,*.tres,*.gd,*.gdshader,*.cfg,*.godot |
  Where-Object { $_.FullName -notmatch '[\\/](\.godot|addons)[\\/]' } |
  ForEach-Object {
    $text = [IO.File]::ReadAllText($_.FullName)
    if ($text.Contains($old)) { [IO.File]::WriteAllText($_.FullName, $text.Replace($old, $new)); $_.FullName }
  }
```

`ext_resource`s that carry a `uid=` already find the kit's files by UID even with the old path;
`preload()`s, paths without a UID, autoloads and the enabled plugin do not, so everything is
rewritten (`<kit>/DOC/changes/install-and-migration.md`). The `GXDK*` classes and their API are
the same as upstream's.

## What changes in behaviour against the original GXDK

`<kit>/DOC/changes/core-patches.md` (P1-P41). What is most noticeable:

- **P8:** the held object's finger poses are no longer written to
  `GXDKCollisionHand.finger_poses`. If the game read them from there, use
  `get_current_finger_poses()`. The hand's own poses are no longer lost on release.
- **P9:** the editor has a new dock, "GXDK Grab Pose". Nothing changes at runtime.
- **P4/P5:** new loading screen options in `GXDKStaging`. By default, everything stays the same.
- **P13/P14:** new editor warnings if the project does not use Jolt or a grabbable can't sleep.
- **P15:** a body with `_xr_custom_pickup_handler` that returns `false` now gets GXDK's static
  logic (climbing) also with a locomotion handler. If a game returned `false` expecting nothing to
  happen, return `true`.
- **P16:** a plain `Node` under the `XROrigin3D` no longer breaks `GXDKPickup`. Nothing to change.
- **P17:** a disabled `GXDKTeleport` ignores its button, so it no longer starts by itself when
  enabled again.
- **P18:** new `GXDKPickup.get_closest_body()` (what the hand would grab now). Nothing to change.
- **P19:** without a `GXDKStaging`, `load_scene()`, `reset_scene()` and `exit_to_main_menu()` change
  scene by themselves. Remove `if request_load_scene.get_connections().is_empty():
  get_tree().change_scene_to_file(...)` workarounds; `is_staged()` tells whether a staging runs.
- **P21:** `GXDKSnapZone` now finds every `GXDKSnapPoint` child of the body, also those added by
  code (before, `find_children()` skipped nodes without an owner, so those bodies snapped by their
  contact point and `require_snap_point_group` refused them). Check the offset of snap points added
  by code. New options `initial_body` (captured silently: `is_initial_capture()`),
  `recapture_delay` and `show_preview`, off by default.
- **P22:** `GXDKTeleport` refuses surfaces and areas in the group `gxdk_no_teleport` (empty unless
  the game uses it) and goes to `GXDKTeleportSpot`s near the aimed point. New `aim_mode`,
  `spots_only`, `allow_group`, `forbid_mask`, `get_last_spot()`; `teleport_done` keeps no
  arguments. Nothing to change otherwise.
- **P30:** `GXDKPickup`'s highlight goes through `GXDKHighlight`. A game that writes
  `material_overlay` on grabbable meshes for its own highlight should ask `GXDKHighlight` instead,
  or the kit's highlight and its own will overwrite each other.
- **P31:** a press of the teleport button during the teleport's fade is ignored (it used to start an
  aim that the end of the fade broke).
- **P32:** while the teleport aims, it also turns off the movement providers the game added by
  code under its hand (before, only those saved in the scene).
- **P33:** a hand can hold a `Control` (a screen) or a plain `Node`: `GXDKPickup.get_pickup()`
  used to fail on it and leave the hand without its pickup.
- **P34/P35:** new `GXDKHandProfile` (finger poses, phalanx roll and thumb copy from rest per
  hand model, "GXDK Finger Poses" dock) and `GXDKFingerPoses.thumb_metacarpal_twist` (default 0).
  Without a profile the fingers behave as before. Since `RC4-advance.8` the avatar's arms are
  lengthened through the skin (#69): the hand no longer shears.
- **Arm stretch in the bones' skin scale** (fork issue #86, Godot 4.8): a stretched or narrowed
  arm now carries it in `Skeleton3D.set_bone_skin_scale()` of its arm and twist bones, and the arm
  skins are no longer duplicated (only for a rig whose arm bones do not point along one of their
  own axes, as before). A game that writes its own skin scale on those bones, or adds a
  `BoneSpaceAdjuster3D` for all bones to the avatar's skeleton, clashes with it:
  `GXDKBoneStretch.use_skin_scale = false` goes back to the bind poses. A game that reads the
  arm's skin by hand multiplies each bone's pose by its skin scale.
- **P40:** new `GXDKUI2Din3D.always_on_top` / `render_priority` and `GXDKPointer.laser_on_top` /
  `laser_render_priority` (a menu and its laser over the geometry), off by default. A game that
  drew its menu on top with its own `custom_material` can keep it, or drop it for these.
- **P46:** new `GXDKFrameLimitedSubViewport.update_on_change` (off by default) and
  `request_update()`: a panel's viewport renders only when its content changes. Since fork issue
  #88 the viewport of `GXDKVirtualKeyboard3D` and of `gxdk_inventory_view.tscn` render this way:
  a game that animates their look with `modulate`, a shader or an animated item icon sets
  `update_on_change = false` on them (`get_panel().display_viewport`, `view.viewport`).
  `GXDKUI2Din3D` panels with the same settings now share one `Shader`: do not edit
  `material.shader.code` of one panel by hand (it would change the others).
- Upstream's defaults do not change (`collision_mask = 1` included). The recommended layers are in
  `GXDKPhysicsLayers` (skill `gxdk-player`).

If the game comes from **XR Tools**, there is no direct equivalence: look for leftover
`res://addons/godot-xr-tools...` paths and redo it with the nodes of
`<kit>/DOC/features/index.md`.

## Usual mistakes

- **"Could not find type ..." or a `.tscn` that does not open:** an old reference is left. Search for the name in the whole project, `.tscn` files included.
- **`res://addons/godot-xr-development-kit/...` not found after moving to advance.7:** a file of
  the game kept the old folder. Run the migration tool again (step 3), and fix by hand what it
  lists as `CHECK BY HAND`, `NOT MIGRATED` or `RE-SAVE IN THE EDITOR`, or a file type it does not
  read.
- **No arms after exporting:** `[editable path="Player"]` is missing in the stage.
- **Invalid UIDs after copying the addon:** open the project once in the editor so Godot rebuilds
  the cache. Do not edit UIDs by hand.
- **Skills not found after updating the kit:** the skills were renamed to English
  (`gxdk-agarre` → `gxdk-grab`…); recreate the junctions (`skills/README.md`).
