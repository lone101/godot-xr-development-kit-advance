# UI and pointer

> **When to read:** you make menus or screens in the world, or hold buttons.
> **Sources:** `player/interaction_functions/gxdk_pointer.gd`, `components/ui/`,
> `components/gxdk_frame_limited_sub_viewport.gd`, `ui/buttons/`.

## `GXDKPointer` (`GXDKHandAttachment`)

`enabled`, `press_action` (`"trigger"`), `color`, `cast_distance` (3 m), `collision_mask`,
`collide_with_areas` (true), `collide_with_bodies` (false), `show_laser`, `show_target`.
As a `GXDKHandAttachment`, it is anchored to a bone of the hand with `bone_name`,
`position_offset` and `rotation_offset`.

## 2D UI in 3D

- `GXDKUI2Din3D` (`Node3D`): `display_size` (m), `display_viewport`, `display_subrect`,
  `unshaded`, `linear_filtering`, `custom_material`. It creates the surface and its area.
- `gxdk_ui_2d_in_3d_area.gd` (`Area3D`, no `class_name`): turns the pointer hit into viewport
  coordinates.
- `GXDKFrameLimitedSubViewport` (`SubViewport`): `target_fps` (30; −1 without a limit) so the UI is
  not redrawn every frame.
- **Patch P2**: `_set_shader_parameters()` checks `_material != null`. With `custom_material` the
  internal material is not created and it failed every frame. **Patch P11**: with
  `custom_material`, `_process()` does nothing (it used to recompute every frame). See
  [patches](../changes/core-patches.md#p2--gxdkui2din3d-null-material).

## `GXDKHoldButton` (`Node3D`)

A button that emits `pressed` after holding `activate_action` (`"trigger"`) for `hold_time`
(2 s). `enabled`, `color`, `size`. The loading screen uses it to continue.
