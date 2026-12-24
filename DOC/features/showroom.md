# Showroom

> **When to read:** you want to see every component of the kit working together, try them by hand
> on the Quest or on the PC, or copy how a station is wired into a game.
> **Sources:** `samples/showroom/gxdk_showroom.tscn`, `samples/showroom/gxdk_showroom.gd`,
> `tests/showroom/build_showroom.gd`, `tests/test_showroom.gd`; fork issue
> [#33](https://github.com/lone101/godot-xr-development-kit-advance/issues/33) (2026-12-02),
> decision [KIT-28](../changes/decisions.md#the-forks-own-decisions-kit-n).

## What it is

One stage (`GXDKStageBase`) with a complete player and a station per component, built only from
primitives (boxes, cylinders, spheres, `Label3D`s), nothing from a game. Each station has a title,
a short help sign and a `GXDKTeleportSpot` in front of it, facing it. It shows how the pieces fit
together and doubles as the manual test bench on the headset.

It lives in `samples/showroom/`, inside the addon (KIT-28): a game that copies the kit gets it in
`addons/gxdk_advance/samples/showroom/` and can open it with F6, also on the Quest. A
game that does not want it can delete the `samples/` folder; nothing else uses it.

## Running it

- **F6** on `gxdk_showroom.tscn`: without a staging it runs by itself (patch P19). Without a
  headset it adds a `GXDKDesktopSimulator` when the project has none as an autoload
  (`add_desktop_simulator`, on by default) and activates it before the player looks for the head
  tracker; with a headset running it stays off. Controls in
  [desktop simulator](desktop-simulator.md).
- **From a staging:** `load_scene("res://addons/gxdk_advance/samples/showroom/gxdk_showroom.tscn")`
  like any stage; the mixed reality station then uses the staging's `start_in_passthrough`.
- The player uses the kit's default actions (`grip`, `trigger`, `primary`, `primary_click`,
  `haptic`): a project with another action map has to add them
  ([player rig](../architecture/player-rig.md)). Jolt is recommended, as for the whole kit.

## The player

The avatar prefab, `body/gxdk_avatar_character_body_3d.tscn`, in `GXDK_HANDS` mode: set an
`arms_scene` or `body_scene` on its `GXDKPlayerAvatar` to see arms or a full body
([body](../body/index.md)). Added to it, as editable children of the instance:

| Where | Nodes |
|---|---|
| Body | `GXDKWalkMovement`, `GXDKMantleMovement` (after `GXDKRaycastBody`), `GXDKWorldPullMovement` (off until its station's button: a grip in the air would make the player float), `GXDKHeldAction` (serves both hands). |
| `XRCamera3D` | `GXDKComfortVignette`, `GXDKGazePointer` (off until its station's button turns it on). |
| `XROrigin3D` | `GXDKRoom` with `show_planes`; `BodyInventory` (`GXDKBodyInventory`): right hip with tools, back with parts and keys, the kit's 2D view and its 3D view (`GXDKInventoryView3D`) ([inventory](inventory.md)). |
| Each hand | `GXDKPickup` (`collision_mask = PICKUP_MASK`), `GXDKPointer`, `GXDKFingertipTouch`, `GXDKLongReach`, `GXDKTrackedHandInput`, `GXDKHandPoseSignals`, `GXDKInventoryHand`, `GXDKHandFocus` (last). |
| Right hand | `GXDKTeleport` (click the right stick). |
| Left hand | `GXDKWristPanel` with a `GXDKUI2Din3D` menu: reset the showroom, comfort vignette, hand inspector overlay. |

## Stations

The player starts at the centre facing north. Every station is a node under `Stations`; the
nodes the script uses are scene-unique (`%LampButton`, `%LockZone`…).

| Station | Where | What it shows | Pages |
|---|---|---|---|
| `Grab` | North | A box, a bottle and a torch with `GXDKGrabPoint`s whose finger poses were solved with `GXDKFingerPoseSolver`, `GXDKCues` with a held highlight; the trigger on the torch switches its light (`GXDKHeldAction.pressed`). | [grab](grab-and-snap.md), [cues](cues.md), [grab pose tool](grab-pose-tool.md) |
| `Snap` | North | A charger `GXDKSnapZone` (`require_group`, `initial_body`, `recapture_delay`, `show_preview`) with two batteries; a lock that only takes the red key (`require_snap_point_group`) and turns its light green. | [snap](grab-and-snap.md#snap-zone-improvements-fork-issue-26-patch-p21) |
| `ButtonsAndUI` | North | A `GXDKPressButton` (toggle) that lights a lamp; a `GXDKUI2Din3D` form whose name field opens a `GXDKVirtualKeyboard3D` below it; Enter greets the name. | [UI](ui-and-pointer.md) |
| `HandFocus` | North | A press button right next to a grabbable box and a small panel: the fingertip presses without grabbing, grabbing turns the pointer off, the laser only on the panel. | [hand focus](hand-focus.md) |
| `HandZone` | North | A pad with a `GXDKHandZone` (`max_speed` 0.05) and `GXDKCues`: it turns yellow when a hand enters and green when it rests a second. | [hand zone](hand-zone.md) |
| `Throw` | South-west | Three balls with `GXDKGrabBehaviour` throw help towards a basket 3.5 m away (group `showroom_throw_target`); a tray that stays level, a puck that slides on the table and a long box that scales with two hands. | [grab behaviour](grab-and-snap.md#gxdkgrabbehaviour-locks-two-hand-scale-and-throw-fork-issue-27-patch-p24) |
| `Handles` | South | A door (lever handle that turns, trigger next to it toggles it), a drawer with detents, a spring lever and a knob with detents (`GXDKHandle`, `GXDKHandleJoint`). | [handles](handles-and-joints.md) |
| `LongReach` | West | A shelf 3.5 m away with a `PULL` box and a `HOLD_AT_RANGE` box (`GXDKReachable`). | [long reach](grab-and-snap.md#long-reach-gxdklongreach-and-gxdkreachable-fork-issue-21) |
| `LookToSelect` | West | A press button turns the `GXDKGazePointer` on; dwelling on a floating cube (group `gxdk_dwell_select`) changes its colour. | [look to select](ui-and-pointer.md#look-to-select-gxdkgazepointer-gxdkpointer-fork-issue-36) |
| `Teleport` | East | A red no-go floor (an `Area3D` in `gxdk_no_teleport`) and an extra spot; every station's spot is a target. | [teleport targets](locomotion.md#teleport-targets-spots-and-no-go-areas-fork-issue-28-patch-p22) |
| `Mantle` | East | A 1.3 m block on layers `WORLD` and `HANDLE`: grab its edge, climb and get on top. | [mantle](locomotion.md#gxdkmantlemovement-gxdkmovementprovider) |
| `Walking` | South-east | A ramp and three steps. | [walking](locomotion.md#gxdkwalkmovement-gxdkmovementprovider) |
| `WorldPull` | South | A press button turns `GXDKWorldPullMovement` on and off; with it on, grip with an empty hand and pull to move, pull down to float up to a slab 2 m high, turn with two hands. | [world pull](locomotion.md#gxdkworldpullmovement-gxdkmovementprovider) |
| `GravityWall` | North-west | A 4 m wall with a yellow zone in front of it: an `Area3D` (`%GravityZone`, `SPACE_OVERRIDE_REPLACE`, gravity towards the wall, mask `PLAYER_BODY_MASK`) pulls the player onto the wall, where patch P27 makes it stand, walk and turn; stepping off its side, a teleport or the wrist menu's reset bring it back. | [gravity in any direction](locomotion.md#gravity-in-any-direction-fork-issue-35-patch-p27) |
| `PullPanel` | North, behind the snap station | A panel welded to a board (`%PanelZone`: `initial_body`, `grab_locked`, `pull_release_distance` 0.15 m, `pull_direction` outwards, `pull_follow`) with an orange seam: grabbed, it does not move. `%WeldButton` cuts the weld (and welds it again); then the hand pulls the panel 15 cm out to tear it off, with `PULL` pulses, and the label shows the pull. Let go earlier and it stays. On its right, a wide panel (`%WidePanelZone`, `pull_hands_required` 2, not welded) only comes off pulled 15 cm with both hands; with one hand its label says "1 of 2 hands: use both" (`pull_needs_more_hands`) and the hand gets a double pulse (P52). | [pull to release](grab-and-snap.md#pull-to-release-pieces-torn-off-by-hand-fork-issue-95-patch-p51) |
| `ComfortVignette` | South-east wall | A press button **on the wall** that switches the vignette. | [vignette](locomotion.md#comfort-vignette-gxdkcomfortvignette) |
| `HandInspector` | South-east wall | A `GXDKHandInspector` (debugger tab always; the overlay with the wall button). | [debugging](debug-and-spectator.md#what-the-hands-do-gxdkhandinspector) |
| `MixedReality` | South-east wall | A wall button that toggles passthrough (the staging's, or `GXDKPassthrough` with F6) and hides the room's own floor and walls meanwhile; "not supported here" without a headset. | [mixed reality](mixed-reality.md) |
| `PhysicsMonitor` | South-east wall | A `GXDKPhysicsMonitor` and a readout of awake and sleeping bodies. | [debugging](debug-and-spectator.md#awake-bodies-gxdkphysicsmonitor) |
| `Inventory` | South-west | Two wrenches, four bolts and two keys (scenes and definitions in `samples/showroom/inventory/`) to keep at the right hip (tools) and on the back (parts, keys); a lock (`GXDKSnapZone`) that turns green with a key; keys cannot be dropped (`keep_until_placed`); a sign with each section's "n / max"; a button that switches the view between the 2D panel and the 3D tiles. | [inventory](inventory.md) |
| `AlwaysOnTop` | South, behind `Handles` | A `GXDKUI2Din3D` menu (`%OnTopPanel`) behind a wall: the pointer still clicks it (it does not collide with bodies) but nothing shows; a toggle press button calls `set_menu_on_top()`, which sets the panel's `always_on_top` and every pointer's `laser_on_top` (patch P40). | [always on top](ui-and-pointer.md#always-on-top-fork-issue-79) |
| `TrackedHands` | South-east wall | A readout of the poses each hand holds (`GXDKHandPoseSignals`); with controllers down, pinch grabs and presses. | [tracked hands](tracked-hands.md) |

`gxdk_showroom.gd` (no `class_name`) only connects the stations' signals, the way a game would:
read it as an example. Its API: `add_desktop_simulator` (export), `toggle_passthrough() -> bool`,
`is_passthrough_on()` and `set_menu_on_top(on)`.

## Changing it

The scene is **generated** by `tests/showroom/build_showroom.gd`, a `--script` tool (not a test):
it creates every node with the kit's real classes, solves the grab points with
`GXDKFingerPoseSolver.solve_grab_point()`, and saves the scene with its uid and the uids of what it
uses. To add or move a station, change the tool and run it on the host project that `check.py`
leaves set up, then copy the scene back:

```powershell
python .claude/skills/gxdk-check/check.py --output "<scratchpad>/check" --tests showroom
& "C:/GODOT/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe" --headless --path "<scratchpad>/check/host" --script res://tests/showroom/build_showroom.gd
Copy-Item "<scratchpad>/check/host/addons/gxdk_advance/samples/showroom/gxdk_showroom.tscn" samples/showroom/
```

Editing the scene in the editor also works, but the next run of the tool overwrites it. The
committed scene was then opened and saved once in the Godot 4.8 editor (KIT-43), which adds the
values the hand attachments derive in the editor (`bone_name`, `position_offset`, their transform
at the hand's rest pose); do the same after regenerating it, so a game that opens it does not see
changes. When a
component's API changes, update the tool and the station together; `tests/test_showroom` fails if a
station or its wiring is missing.

## Tested without a headset

`tests/test_showroom` (2026-12-02, Godot 4.7.2, headless): the scene loads with a uid, adds an
active simulator with the head tracker in place before the player's `_ready()`, the stations have
their title, sign and spot (23 spots in all; 21 stations since the always-on-top menu, 2026-12-12, 22 since the pull panel, 2026-12-19), both hands have every function and their
`GXDKHandFocus` finds them, nothing placed on the tables moves more than 10 cm while settling, and
each station's wiring works: the torch, the charger's initial battery, the lock refusing the blue
key and taking the red one, the lamp, the name field, the hand focus button, the hand zone with a
hand resting on it, the door opening and closing, the long reach modes, the gaze cube, the no-go
area, the climbable ledge, the button facing out of the wall, the wall, wrist and station switches (world pull included), the
player standing on the gravity wall (P27; added 2026-12-02 with fork issue #35),
passthrough without XR, the physics and pose readouts and the inventory (two slots, three
sections, a wrench stored, the label and the lock with a key, the view button switching to the 3D
view and back), and the always-on-top button
setting the panel and every pointer on and off, with a click on the menu behind the wall, and the
pull panel starting welded in its zone, the button cutting the weld and welding it again, and its
wide panel captured by a zone that needs both hands and whose label answers a lone hand (the
pulls themselves are covered by `tests/test_snap_zone_pull`)
([test bench](../testing/test-bench.md)).
Screenshots of the layout were looked at by hand on the PC.

**Pending validation in VR:** everything by hand on the Quest — the stations' heights and
distances, the readability of the signs, the wrist menu's placement on the left wrist, and each
component's own pending points listed in
[decisions](../changes/decisions.md#pending-validation-on-the-headset).
