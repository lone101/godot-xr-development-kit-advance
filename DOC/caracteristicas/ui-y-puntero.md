# UI y puntero

> **Cuándo leer:** haces menús o pantallas en el mundo, o botones de mantener.
> **Fuentes:** `player/interaction_functions/gxdk_pointer.gd`, `components/ui/`,
> `components/gxdk_frame_limited_sub_viewport.gd`, `ui/buttons/`.

## `GXDKPointer` (`GXDKHandAttachment`)

`enabled`, `press_action` (`"trigger"`), `color`, `cast_distance` (3 m), `collision_mask`,
`collide_with_areas` (true), `collide_with_bodies` (false), `show_laser`, `show_target`.
Al ser un `GXDKHandAttachment`, se ancla a un hueso de la mano con `bone_name`,
`position_offset` y `rotation_offset`.

## UI 2D en 3D

- `GXDKUI2Din3D` (`Node3D`): `display_size` (m), `display_viewport`, `display_subrect`,
  `unshaded`, `linear_filtering`, `custom_material`. Crea la superficie y su área.
- `gxdk_ui_2d_in_3d_area.gd` (`Area3D`, sin `class_name`): traduce el impacto del puntero a
  coordenadas del viewport.
- `GXDKFrameLimitedSubViewport` (`SubViewport`): `target_fps` (30; −1 sin límite) para que la UI
  no se redibuje cada frame.
- **Parche P2** (aplicado en este repo): `_set_shader_parameters()` comprueba
  `_material != null`. Con `custom_material` no se crea el material interno y fallaba en cada
  frame. Ver [parches](../modificaciones/parches-al-nucleo.md#p2--gxdkui2din3d-material-nulo).

## `GXDKHoldButton` (`Node3D`)

Botón que emite `pressed` tras mantener `activate_action` (`"trigger"`) durante `hold_time`
(2 s). `enabled`, `color`, `size`. Lo usa la pantalla de carga para continuar.
