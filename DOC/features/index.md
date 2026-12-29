# Features — index

Catalogue by capability: which node to use and its practical API. Checked against the code on
2026-12-08.

| File | Capability |
|---|---|
| [locomotion.md](locomotion.md) | Stick movement, two-stick walking (snap turn, jump, crouch), teleport and custom providers; climbing up over a ledge (`GXDKMantleMovement`); moving by pulling the world with the hands (`GXDKWorldPullMovement`); gravity in any direction (walls, ceilings, planets); one movement at a time (priorities, climbing and teleport take control, stopping all locomotion); resting on the floor; holding the body; seating or placing the player (`GXDKSeatAnchor`); comfort values and the comfort vignette. |
| [grab-and-snap.md](grab-and-snap.md) | Grabbing objects, grab points, finger poses, the trigger on what is held (`GXDKHeldAction`), taking objects from afar (`GXDKLongReach`, `GXDKReachable`), axis locks, two-hand scale, throw tuning and throw help towards targets (`GXDKGrabBehaviour`), snap points and zones. |
| [grab-pose-manual.md](grab-pose-manual.md) | User manual of the "GXDK Grab Pose" dock, step by step with screenshots: the edit mode, Pick point, the pick point and finger handles, Apply and Reset, Mirror, and common problems. |
| [finger-pose-manual.md](finger-pose-manual.md) | The "GXDK Finger Poses" editor dock (user manual and how it works): the controller finger poses of one hand model seen with the game's code, the final poses (rest, fist, trigger, grip, thumb, holding), each with its five fingers (the others set apart per controller state), the proposal, sliders and handles, Apply per pose, Reset, the check; the `GXDKHandProfile` it saves (poses, per-phalanx roll, the thumb's twist, copy from rest for hooked thumbs, thumb up). |
| [grab-pose-tool.md](grab-pose-tool.md) | The "GXDK Grab Pose" editor dock (how it works) and its solver: an edit mode where the object stays still and the hand is edited, the solver fitted to the visible mesh (`GXDKGrabSurface.from_meshes()`), handles for the pick point and the fingers, Apply and Reset; fingers closed on the object by themselves (`GXDKFingerPoseSolver`); stored in the `GXDKGrabPoint`. |
| [handles-and-joints.md](handles-and-joints.md) | Doors, drawers, levers and knobs grabbed and moved within their limits (`GXDKHandle`, `GXDKHandleJoint`), lever turn, toggle with the trigger, climbable when locked. |
| [hand-focus.md](hand-focus.md) | One function per hand at a time: grab wins over the pointer, the fingertip over a button or panel wins over grab, nothing else while holding, the laser only on a target, locking a hand for a menu (`GXDKHandFocus`). |
| [tracked-hands.md](tracked-hands.md) | Hand tracking without controllers: pinch to grab or press, an aim ray for the pointer and the teleport, and signals for hand poses (`GXDKTrackedHandInput`, `GXDKHandPoseSignals`, `GXDKHandShape`). |
| [cues.md](cues.md) | Haptics, sound and highlight on pointing, grabbing, the held action, snapping, handle limits and detents, buttons, hand zones and the game's own named cues (`GXDKCues`, `GXDKCue`). |
| [hand-zone.md](hand-zone.md) | A spot that reacts to a hand coming close, resting or holding there, and leaving (`GXDKHandZone`). |
| [inventory.md](inventory.md) | An inventory on the player's body split into sections: slots on the hips, back, chest or shoulders, the pull gesture, a view to choose with the other hand, the fingertip or the laser, full sections, items that must be placed, saving (`GXDKInventory`, `GXDKBodyInventory`, `GXDKBodySlot`, `GXDKInventoryHand`, `GXDKInventoryView`, the 3D view `GXDKInventoryView3D`). |
| [ui-and-pointer.md](ui-and-pointer.md) | Laser pointer, selecting by looking (dwell, `GXDKGazePointer`), 2D UI in 3D, virtual keyboard and number pad (`GXDKVirtualKeyboard`, `GXDKVirtualKeyboard3D`), hold button, fingertip touch on panels and physical press buttons (`GXDKFingertipTouch`, `GXDKPressButton`), a panel on the wrist (`GXDKWristPanel`), a menu and laser drawn over the geometry (always on top). |
| [staging-and-loading.md](staging-and-loading.md) | Start-up, scene switching, loading screen, fade, pausing when the app loses input focus (`GXDKFocusPause`). |
| [mixed-reality.md](mixed-reality.md) | Passthrough from the staging (`start_in_passthrough`, `GXDKPassthrough`) and the real room: planes, mesh, spatial anchors and colliders (`GXDKRoom`, `GXDKRoomPlane`, `GXDKRoomAnchor`). |
| [debug-and-spectator.md](debug-and-spectator.md) | In-headset log, axes, vectors, bones, awake body counter, what each hand points at, holds and snaps (`GXDKHandInspector`), spectator cameras. |
| [showroom.md](showroom.md) | A stage with every component wired, made of primitives (`samples/showroom/`): a station per capability with its sign and teleport spot, run with F6 or from a staging; how it is generated and tested. |
| [desktop-simulator.md](desktop-simulator.md) | Playing without a headset: head and controllers driven by keyboard and mouse (analog trigger and grip, proximity and capacitive touches), simulated hand tracking with hand shapes and a pinch (`GXDKSimulatedHand`), free camera and screenshots; controls and API. |

## Quick decision map

| I need… | Use |
|---|---|
| To start OpenXR and switch scenes | `GXDKStaging` (+ `GXDKStartXR`) |
| To pause, or open the pause menu, when the player opens the system menu or takes the headset off | `GXDKFocusPause` ([staging](staging-and-loading.md#gxdkfocuspause-node-the-system-menu-or-the-headset-taken-off-fork-issue-116)) |
| A room-scale player with collision | `gxdk_character_body_3d.tscn`, or `gxdk_avatar_character_body_3d.tscn` with an avatar |
| To see arms or a body instead of hands | Body extension: `GXDKPlayerAvatar` ([body](../body/index.md)) |
| To measure the player's height and arms | `GXDKBodyCalibration` and `GXDKBodyMeasurements` ([calibration](../body/calibration.md)) |
| To walk with one stick and turn with the other (snap, jump, crouch) | `GXDKWalkMovement` |
| To walk and turn with a single stick | `GXDKDirectMovement` or a custom `GXDKMovementProvider` |
| A comfort vignette while moving | `GXDKComfortVignette` under the `XRCamera3D` |
| To climb up over a ledge after climbing a wall | `GXDKMantleMovement` ([locomotion](locomotion.md#gxdkmantlemovement-gxdkmovementprovider)) |
| To walk on walls, ceilings or planets (gravity in any direction) | An `Area3D` that changes gravity; `GXDKLocomotionHandler` and the providers follow it ([locomotion](locomotion.md#gravity-in-any-direction-fork-issue-35-patch-p27)) |
| To move (or float, or fly) by pulling the world with the grip, turning or scaling the world with two hands | `GXDKWorldPullMovement` ([locomotion](locomotion.md#gxdkworldpullmovement-gxdkmovementprovider)) |
| To seat the player (a chair, a bed), or place them on a spot facing a direction with a given eye height | `GXDKSeatAnchor` ([locomotion](locomotion.md#seating-or-placing-the-player-gxdkseatanchor-patch-p54)) |
| That the body stays exactly where the game puts it (a seat, a cutscene), with the head still free | `GXDKLocomotionHandler.body_locked` or `hold_body()` ([locomotion](locomotion.md#holding-the-body-patch-p55)) |
| That walking pauses while climbing, teleporting or in a cutscene, or to stop all locomotion for a menu | `GXDKLocomotionHandler`: `request_control()`, priorities, `locomotion_enabled` ([locomotion](locomotion.md#one-movement-at-a-time-patch-p20)) |
| Teleport | `GXDKTeleport` |
| Fixed teleport spots with a facing, no-go areas, a straight line instead of an arc | `GXDKTeleportSpot`, and `GXDKTeleport`'s "Spots and areas" ([locomotion](locomotion.md#teleport-targets-spots-and-no-go-areas-fork-issue-28-patch-p22)) |
| To grab and throw | `GXDKPickup` on the hand (+ `GXDKGrabPoint` or `GXDKShapeGrabPoint`) |
| That a held object only slides or only turns on some axes, scales with two hands, or is thrown harder, smoother or without spin | `GXDKGrabBehaviour` as a child of the body ([grab](grab-and-snap.md#gxdkgrabbehaviour-locks-two-hand-scale-and-throw-fork-issue-27-patch-p24)) |
| To take a grabbable from afar: bring it to the hand or hold it at range | `GXDKLongReach` on the hand + `GXDKReachable` on the object ([grab](grab-and-snap.md#long-reach-gxdklongreach-and-gxdkreachable-fork-issue-21)) |
| The trigger to act on what the hand holds (gun, torch, spray) | `GXDKHeldAction` ([grab](grab-and-snap.md#gxdkheldaction-the-trigger-reaches-what-the-hand-holds)) |
| That an avatar's fingers close well with controllers (a twisted thumb, fingers into the palm), or its own finger poses per model | The "GXDK Finger Poses" editor dock, saved in a `GXDKHandProfile` ([manual](finger-pose-manual.md)) |
| To decide how the hand grabs an object (point and finger pose) | The "GXDK Grab Pose" editor dock on a `GXDKGrabPoint`; from code, `GXDKFingerPoseSolver` |
| Knobs, doors, drawers or levers | `GXDKHandle` (the handle) + `GXDKHandleJoint` (hinge, slider or twist) |
| A custom grab the object solves itself | `_xr_custom_pickup_handler` on the body (+ `GXDKAvatarCollisionHand.attach_palm_to`) |
| A haptic pulse, a sound or a highlight on grab, snap or handle events | `GXDKCues` as a child of the object ([cues](cues.md)) |
| To snap objects into a receiver (with a ghost preview, an initial object, a delay before recapture, or as key and lock) | `GXDKSnapPoint` + `GXDKSnapZone` ([snap](grab-and-snap.md#snap-zone-improvements-fork-issue-26-patch-p21)) |
| A physical button pressed with the finger (also on a wall), or touching a panel with the fingertip | `GXDKPressButton` + `GXDKFingertipTouch` on each hand ([UI](ui-and-pointer.md#fingertip-touch-fork-issue-20)) |
| Something that reacts when a hand comes close, rests or holds there | `GXDKHandZone` ([hand zone](hand-zone.md)) |
| To keep items on the player's body (hips, back) and take them out with the hand, in sections, with a view to choose | `gxdk_body_inventory.tscn` under the `XROrigin3D` + `GXDKInventoryHand` on each hand ([inventory](inventory.md)) |
| A piece fixed in place that the hand grabs and has to tear off (welded panel, nailed plank, stuck cartridge) | `GXDKSnapZone`'s `grab_locked` and `pull_release_distance` ([pull to release](grab-and-snap.md#pull-to-release-pieces-torn-off-by-hand-fork-issue-95-patch-p51)) |
| A big piece that only comes off pulled with both hands (a hatch, a door, a large plate), with a cue when one hand tries alone | `GXDKSnapZone.pull_hands_required = 2` and `pull_needs_more_hands` ([both hands](grab-and-snap.md#both-hands-fork-issue-96-patch-p52)) |
| An item that cannot be dropped: it comes back unless it is placed in its receiver | `GXDKInventorySection.keep_until_placed` + a `GXDKSnapZone` ([inventory](inventory.md#placed-returned-or-dropped)) |
| To press UI in the world | `GXDKPointer` + `GXDKUI2Din3D` |
| To select menus, buttons or objects by looking at them (dwell, eyes or head), for accessibility | `GXDKGazePointer` under the `XRCamera3D` ([UI](ui-and-pointer.md#look-to-select-gxdkgazepointer-gxdkpointer-fork-issue-36)) |
| That throws reach marked targets (a basket, a target) | `GXDKGrabBehaviour`'s `throw_help_group` ([grab](grab-and-snap.md#gxdkgrabbehaviour-locks-two-hand-scale-and-throw-fork-issue-27-patch-p24)) |
| To type text or a code in VR (keyboard, number pad) | `GXDKVirtualKeyboard3D`, or `GXDKVirtualKeyboard` in your own panel ([UI](ui-and-pointer.md#virtual-keyboard-and-number-pad-fork-issue-23)) |
| A menu on the wrist that shows when the player looks at their palm | `GXDKWristPanel` under the hand ([UI](ui-and-pointer.md#gxdkwristpanel-gxdkhandattachment)) |
| A menu (and its laser) that walls and objects in front do not hide | `GXDKUI2Din3D.always_on_top` + `GXDKPointer.laser_on_top` ([UI](ui-and-pointer.md#always-on-top-fork-issue-79)) |
| That one hand does not point, grab and teleport at once, or the laser only on UI; a menu that keeps the hands on the pointer; a game tool in the hand that takes part | `GXDKHandFocus` on each hand ([hand focus](hand-focus.md)) |
| To play with hand tracking: pinch to grab or press, an aim ray for the pointer and the teleport | `GXDKTrackedHandInput` on each hand ([tracked hands](tracked-hands.md)) |
| To react to hand poses (fist, point, thumbs up, palm towards the head), or press an action with a pose | `GXDKHandPoseSignals` + `GXDKHandShape` ([tracked hands](tracked-hands.md#gxdkhandposesignals-node3d)) |
| To show the real world behind the scene (passthrough) | `GXDKStaging.start_in_passthrough`, or `GXDKStartXR.enable_passthrough` ([mixed reality](mixed-reality.md#passthrough)) |
| The real room's floor, walls and tables (and colliders on them), or spatial anchors | `GXDKRoom` under the `XROrigin3D` ([mixed reality](mixed-reality.md#the-real-room-gxdkroom-node3d)) |
| To watch the game on the PC | `GXDKStabilizedCamera` or the spectator scene |
| To see every component working together, try them by hand on the Quest, or copy how one is wired | The showroom, `samples/showroom/gxdk_showroom.tscn` ([showroom](showroom.md)) |
| To play or test without a headset | `GXDKDesktopSimulator` (autoload); free camera `GXDKFreeCamera` |
| To test hand tracking (pinch, poses, fingertip) without a headset | `GXDKDesktopSimulator.hand_tracking` (`H`), or `GXDKSimulatedHand` in a test ([simulator](desktop-simulator.md#simulated-hand-tracking-fork-issue-32)) |
| To watch how many bodies are awake (performance) | `GXDKPhysicsMonitor` ([debugging](debug-and-spectator.md)) |
| To see what each hand points at, would grab, holds and snaps (debugging interactions) | `GXDKHandInspector` ([debugging](debug-and-spectator.md#what-the-hands-do-gxdkhandinspector)) |

## Public classes (`class_name`)

`GXDK`, `GXDKBoneVisualiser`, `GXDKCollisionHand`, `GXDKComfortVignette`, `GXDKCue`, `GXDKCues`,
`GXDKDesktopSimulator`, `GXDKDirectMovement`, `GXDKEffectFade`, `GXDKFingerPoses`,
`GXDKFingerPoseSolver`, `GXDKFingertipTouch`, `GXDKFingerPosesModifier3D`,
`GXDKFocusPause`, `GXDKFrameLimitedSubViewport`, `GXDKFreeCamera`, `GXDKGazePointer`, `GXDKGrabBehaviour`, `GXDKGrabPoint`, `GXDKGrabSurface`,
`GXDKHandAttachment`, `GXDKHandFocus`, `GXDKHandInspector`, `GXDKHandPoseSignals`, `GXDKHandShape`,
`GXDKHandZone`, `GXDKHandle`, `GXDKHandleJoint`, `GXDKHandModifier3D`, `GXDKHandPose`,
`GXDKHeldAction`, `GXDKHighlight`, `GXDKHoldButton`, `GXDKLinearPIDController`, `GXDKLoadingScreen`,
`GXDKLongReach`, `GXDKBodyInventory`, `GXDKBodySlot`, `GXDKInventory`, `GXDKInventoryHand`,
`GXDKInventoryItem`, `GXDKInventorySection`, `GXDKInventoryTab`, `GXDKInventoryTile`,
`GXDKInventoryView`, `GXDKInventoryView3D`, `GXDKInventoryViewStyle`, `GXDKInventoryViewUI`, `GXDKItemDefinition`,
`GXDKLocomotionHandler`, `GXDKLogger`, `GXDKMantleMovement`, `GXDKMovementProvider`, `GXDKPhysicalMovementHandler`,
`GXDKPassthrough`, `GXDKPhysicsLayers`, `GXDKPhysicsMonitor`, `GXDKPickup`, `GXDKPointer`, `GXDKPressButton`,
`GXDKRaycastBody`, `GXDKSimulatedHand`, `GXDKReachable`, `GXDKRigidBodyBehaviour`, `GXDKRoom`,
`GXDKRoomAnchor`, `GXDKRoomPlane`, `GXDKSeatAnchor`, `GXDKSnapPoint`, `GXDKSnapZone`, `GXDKStageBase`,
`GXDKStaging`, `GXDKStartXR`, `GXDKStaticPlayerRig`, `GXDKStabilizedCamera`, `GXDKTeleport`,
`GXDKTeleportSpot`, `GXDKTrackedHandInput`,
`GXDKUI2Din3D`, `GXDKVirtualKeyboard`, `GXDKVirtualKeyboard3D`, `GXDKWalkMovement`, `GXDKWorldPullMovement`,
`GXDKWristPanel`.

From the body extension (`body/`, see [body](../body/index.md)):
`GXDKArmsModifier3D`, `GXDKAvatarCollisionHand`, `GXDKBodyCalibration`, `GXDKBodyMeasurements`,
`GXDKBoneProfile`, `GXDKControllerFingersModifier3D`, `GXDKFingerCopy`, `GXDKForearmCollision`,
`GXDKFullBodyModifier3D`, `GXDKHandProfile`, `GXDKHandSkin`, `GXDKHeadMeshSplitter`, `GXDKPlayerAvatar`, `GXDKShapeGrabPoint`,
`GXDKTwoBoneIK`.

**Without `class_name`** (instanced by path, not used as a type): `debug/gxdk_log.gd`,
`debug/gxdk_axis.gd`, `debug/gxdk_vector.gd`, `spectator/gxdk_spectator_camera.gd`,
`components/ui/gxdk_ui_2d_in_3d_area.gd`, `samples/showroom/gxdk_showroom.gd` (the showroom's root), `editor/grab_pose/gxdk_grab_pose_dock.gd` (editor only,
created by `plugin.gd`), `editor/finger_pose/` (the "GXDK Finger Poses" dock, its session, gizmo,
rig and preview modifier; editor only, created by `plugin.gd`), `editor/hand_inspector/gxdk_hand_inspector_debugger.gd` and
`gxdk_hand_inspector_view.gd` (the debugger's "GXDK Hands" tab, created by `plugin.gd`).
