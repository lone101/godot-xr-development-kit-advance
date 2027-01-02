# "GXDK Grab Pose" user manual

> **When to read:** you are going to decide, in the editor, how the hand holds an object: where
> the palm rests and how each finger ends up. Step by step, with screenshots.
> **Sources:** `editor/grab_pose/gxdk_grab_pose_dock.gd`, `editor/grab_pose/gxdk_grab_pose_gizmo.gd`,
> `hands/poses/gxdk_grab_surface.gd`; KIT-17, KIT-35, fork issue #64. Reference (solver, API,
> limits): [grab pose tool](grab-pose-tool.md). Checked against the code on 2026-12-08.

The screenshots show a mug (a cylinder and a torus) whose collision is a rough 12 cm box, the
light-blue wireframe: the hand rests on the mug, not on the box.

## In short

1. Open the object's scene, select the object and open the **GXDK Grab Pose** tab: the dock enters
   the **edit mode**.
2. **Pick point** + click on the object: the palm rests there and the fingers close.
3. Adjust: drag the **orange** handle (where the palm rests), the **blue** ones (close or open a
   finger) and the **pink** ones (spread a finger); move or turn the hand with Godot's gizmo.
4. **Apply** saves the scene and leaves the edit mode. **Reset** goes back to how it was.

## 1. Enter the edit mode

Open the scene of the object (a `RigidBody3D`, a `StaticBody3D`, a `GXDKHandle`… any
`PhysicsBody3D`), select it (or one of its `GXDKGrabPoint`s) and open the **GXDK Grab Pose** tab,
next to the Inspector.

![The edit mode as soon as the tab is opened: the mug and its rough collision box](images/grab-pose-manual-1-edit-mode.png)

- The top line says **EDIT MODE**: from now on **the object stays still and what is edited is the
  hand**. If you select the object (or its mesh) in the view or in the scene tree, the selection
  goes back to the hand.
- **Solver surface:** on entering, the dock measures the object's **visible meshes** and fits the
  solver to them (the first time takes a second per mesh). The game's collision shapes are not
  used or changed: the object can keep a simple collision and the hand still rests on what is
  seen.
- The edit mode ends with **Apply**, when another tab is brought to the front (the Inspector, for
  example) or when something that is not this object is selected. With the tab closed the dock
  does nothing: the object is moved and edited as usual.

## 2. Place the hand: Pick point

Choose the hand in **Hand** (*Left*, *Right*, or *Both*, which uses the left hand's pose), press
**Pick point** and click the object where the palm should rest. Escape cancels.

![The hand placed with one click, its handles and the result of the solver](images/grab-pose-manual-2-pick.png)

- If the object has no point yet, `GrabPoint1` is created and selected.
- The palm rests on the clicked surface at **Palm gap** (4 mm), the knuckles along the object's
  longest side, and each finger closes until it is at **Finger gap** (1 mm) from the surface.
- The message under **Apply / Reset** says which phalanx of each finger touches; **Contacts**, at
  the bottom, keeps the gap of each finger and of the palm up to date (red: it goes through).
- The hand you see is a preview that only exists in the edit mode. It is not saved and does not
  touch the point's `show_hand`.

## 3. Move the hand

![The orange handle dragged up the mug: the hand slid with it](images/grab-pose-manual-3-pick-handle.png)

- **Orange handle (pick point):** drag it over the object and the hand slides along the surface,
  always resting on it. When you release it the fingers close again where the hand ended.
- **Godot's gizmo** (it appears on the hand's point, at the knuckles): **W** moves it and **E**
  turns it freely, like any node.
- **Buttons:** **↺ / ↻ 15°** turn the hand around the palm's normal; **Closer / Away** move the
  palm 1 mm. After moving the hand with the gizmo or the buttons, **Solve fingers** closes the
  fingers again from where it is.

## 4. Pose the fingers

![The index tip dragged away: that finger opens while the others keep the grip](images/grab-pose-manual-4-fingers.png)

- **Blue handles (fingertips):** drag one and the finger closes or opens following the mouse
  (its three joints together; the thumb's two phalanges).
- **Pink handles (middle joints):** drag one sideways to spread the finger.
- **Sliders** (Fingers section): each joint in degrees, for the fine adjustments; the checkbox
  turns a finger off so it follows the controller.
- Every drag is one step of **Ctrl+Z**. If the poses were a shared `.tres`, the first change
  copies them into the scene, so the shared file does not change.

## 5. Apply or Reset

- **Apply:** keeps everything as it is, **saves the scene** and leaves the edit mode. The dock then
  shows an **Edit** button to change the grab again.
- **Reset:** brings every point back to how it was when the edit mode started (place, hand and
  finger poses) and removes the points created since then. It is one step of Ctrl+Z, so a Reset
  can be undone.

![After Apply: the scene is saved and the dock waits for "Edit"](images/grab-pose-manual-5-applied.png)

## 6. The other hand: Mirror

**Mirror** creates the point of the other hand, mirrored in the object's X = 0 plane, with the same
finger poses, and selects it. For symmetric objects it is a starting point; adjust it like the
first one. **Point** lists the object's points and **New** adds an empty one.

![The mirrored right-hand point](images/grab-pose-manual-6-mirror.png)

## Problems

| What you see | Why, and what to do |
|---|---|
| The tab says "Select a grabbable object" | The selection is not a `PhysicsBody3D` or one of its `GXDKGrabPoint`s. |
| The object cannot be moved | The edit mode is on. Bring the Inspector tab to the front (or press **Apply**) and move it. |
| "Solver surface: the collision shapes" | The object has no visible `MeshInstance3D` under it: the solver uses its collision shapes. |
| The click does nothing | **Pick point** must be pressed (it turns off after each click), and the click must hit the object's visible mesh. |
| The hand ends up far from the mug in game | Up to `1.0.0-RC18-advance.8`, `GXDKPickup` kept the gap between the controller and the physical hand when grabbing; since patch P66 the hand goes onto the pose ([limits](grab-pose-tool.md#limits)). |
| The surface does not follow an edited mesh | The convex pieces of each mesh are measured once. Disable and enable the plugin (or restart the editor) after editing a mesh. |
