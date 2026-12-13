# Mixed reality: passthrough, room planes and spatial anchors

> **When to read:** the game shows the real world behind the scene (passthrough), uses the real
> room's floor, walls and tables, or fixes things to the room with spatial anchors.
> **Sources:** `staging/mixed_reality/` (`gxdk_passthrough.gd`, `gxdk_room.gd`,
> `gxdk_room_plane.gd`, `gxdk_room_anchor.gd`), `staging/gxdk_start_xr.gd` and
> `staging/gxdk_staging.gd` (patch P26), KIT-26. Checked against the code on 2026-12-02, only
> without a headset (`tests/test_mixed_reality`): **pending validation on the Quest**.

## Passthrough

Passthrough is an environment blend mode of the `XRInterface`: `ALPHA_BLEND` (or `ADDITIVE` on
see-through displays) instead of `OPAQUE`, with a viewport that draws a transparent background.
The kit does not depend on any vendor plugin for it.

**From the staging** (`main.tscn`'s `gxdk_staging.tscn` instance, **Mixed Reality** inspector
group, patch P26):

| Property | Default | What it does |
|---|---|---|
| `start_in_passthrough` | `false` | XR starts in passthrough on devices that support it. Changed at runtime it turns passthrough on or off. |
| `transparent_environments_in_passthrough` | `true` | While passthrough is on, the loading screen camera and the loaded stage's `WorldEnvironment` and `Camera3D` nodes use a transparent copy of their `Environment`; when it goes off the originals come back. |

`GXDKStaging.is_passthrough_active()` says whether it is on.

**`GXDKStartXR`** (patch P26) does the work and can be used without the staging:

| Member | What it does |
|---|---|
| `enable_passthrough` (export, `false`) | Asks for passthrough. Applied when OpenXR starts and whenever it changes. |
| `is_passthrough_supported()` | The interface offers a passthrough blend mode. |
| `is_passthrough_active()` | Passthrough is on. |
| signal `passthrough_changed(enabled: bool)` | Passthrough turned on or off. |

Asking for it where it is not supported (OpenXR off, the desktop, a headset without the
extension) prints `XR: Passthrough is not supported by the XR interface` and changes nothing.

**`GXDKPassthrough`** (`Object`, static functions):

| Function | What it does |
|---|---|
| `get_passthrough_blend_mode(xr_interface) -> int` | `XR_ENV_BLEND_MODE_ALPHA_BLEND` if offered, else `XR_ENV_BLEND_MODE_ADDITIVE`, else `-1` (also when not initialized). |
| `is_supported(xr_interface) -> bool` | A passthrough blend mode exists. |
| `set_enabled(xr_interface, viewport, enabled) -> bool` | Sets the blend mode and the viewport's `transparent_bg`; returns whether passthrough is on afterwards. Off sets `OPAQUE` and `transparent_bg = false`. |
| `make_transparent_environment(environment) -> Environment` | A copy with `BG_COLOR` and a transparent colour; a sky that lit the scene keeps lighting it (ambient and reflections switch to `SKY`). `null` gives a new transparent `Environment`. |

On the **Meta Quest** the blend mode is only offered with the passthrough extension of the
vendors plugin enabled in the project settings (`godot_openxr_vendors`, Meta). A stage that
draws its own opaque background (a sky dome, a big mesh) covers the real world: hide it in
passthrough with `passthrough_changed`.

When the head goes into a wall, `GXDKPhysicalMovementHandler` can fade to the real world instead
of black (`player_head_collision_mode = FADE_TO_PASSTHROUGH`, patch P49): it turns passthrough on
only while faded, if it was off
([head in a wall](locomotion.md#head-in-a-wall-fork-issue-92-patch-p49)).

## The real room: `GXDKRoom` (`Node3D`)

Collects what the XR runtime knows about the player's room. Put it as a **child of the
`XROrigin3D`, at its origin**: its space is then the tracking space (warning otherwise).

With `use_xr_trackers` it mirrors the trackers that **Godot's own OpenXR spatial entities**
register in the `XRServer` (`OpenXRPlaneTracker`, `OpenXRAnchorTracker`; markers are ignored).
Enable them in the project settings: `xr/openxr/extensions/spatial_entity/enabled`, and
`enable_plane_tracking` + `enable_builtin_plane_detection` for planes, `enable_spatial_anchors` +
`enable_builtin_anchor_detection` (and `enable_persistent_anchors`) for anchors. A game that gets
the room elsewhere (a vendor plugin's scene manager, a saved room, a test) feeds it with
`add_plane()`, `set_room_mesh()` and `add_anchor()`: nothing in the kit depends on that source.

| Export | Default | What it does |
|---|---|---|
| `use_xr_trackers` | `true` | Mirror the `XRServer` plane and anchor trackers (also those registered before the node entered the tree). |
| `create_colliders` | `false` | A static collider per plane (a box `collider_thickness` deep behind its face) and a trimesh one for the room mesh: balls bounce off the real walls, things rest on the real table. |
| `collision_layer` | `GXDKPhysicsLayers.WORLD` | Layers of those colliders (mask 0). |
| `collider_thickness` | `0.05` m | Depth of a plane's collider. |
| `show_planes` | `false` | Draws the planes (and the room mesh) as translucent boxes coloured by label, to debug. |
| `persist_anchors` | `true` | `create_anchor()` asks the runtime to keep new anchors between sessions. |

Signals: `plane_added(plane)`, `plane_updated(plane)`, `plane_removed(plane)`,
`room_mesh_changed(mesh)`, `anchor_added(anchor)`, `anchor_updated(anchor)`,
`anchor_removed(anchor)`.

| Method | What it does |
|---|---|
| `get_planes(label = "")`, `get_plane(id)` | All planes, those with a label, or one. |
| `get_plane_global_transform(plane)` | The plane's global transform. |
| `get_nearest_plane(global_point, label = "")` | The plane whose rectangle is closest to a point. |
| `get_floor_height(default = 0.0)` | The lowest `floor` plane, else the lowest facing up, else `default` (room space). |
| `add_plane(id, transform, size, label = "other", alignment = ARBITRARY, mesh = null)` | Adds or updates a plane from the game. |
| `remove_plane(id)` | Removes a plane. |
| `set_room_mesh(mesh, transform = Transform3D())`, `get_room_mesh()` | The mesh of the whole room (null removes it). |
| `get_anchors()`, `get_anchor(id)`, `get_anchor_global_transform(anchor)` | The anchors. |
| `is_spatial_anchor_supported()` | The runtime can create spatial anchors (`OpenXRSpatialAnchorCapability` running). |
| `create_anchor(global_transform, persist = persist_anchors)` | A real spatial anchor (persisted if asked and supported) or, without runtime support, a **local** one (`gxdk_anchor_n`, a fixed transform that lives while the node does). |
| `add_anchor(id, transform, uuid = "")` | Adds or updates an anchor from the game. |
| `remove_anchor(id)` | Removes it; a real one also from the runtime (and unpersisted if it was persisted). |
| `clear()` | Removes everything with signals (anchors are only forgotten). |

Leaving the tree drops what came from trackers (without signals); entering again finds it.

### `GXDKRoomPlane` (`RefCounted`)

`id`, `label` (lower case: `floor`, `wall`, `ceiling`, `table`, `other`, or another label the
runtime reports; `uncategorized` and empty become `other`), `alignment` (`HORIZONTAL_UP`,
`HORIZONTAL_DOWN`, `VERTICAL`, `ARBITRARY`), `transform` (room space; **the plane is its X-Y plane
and the normal its +Z axis**, as OpenXR's), `size` (`Vector2`, metres), `mesh` and `mesh_offset`
(the exact outline when the runtime gives one), `tracker` (`null` if added by the game).
Methods: `get_normal()`, `distance_to(point)` (signed), `get_closest_point(point)`,
`contains_point(point, margin = 0.0)`, `get_shape(thickness = 0.05)` (`BoxShape3D`),
`get_shape_transform(thickness = 0.05)`, static `normalize_label(raw_label)`.

### `GXDKRoomAnchor` (`RefCounted`)

`id`, `transform` (room space), `uuid` (set by the runtime when persisted), `persistent`,
`tracker` (`null` for a local anchor), `is_local()`.

## Example

```gdscript
# main.tscn: the staging instance with start_in_passthrough = true.
# In the stage, a GXDKRoom child of the XROrigin3D with create_colliders = true.
@onready var room : GXDKRoom = $XROrigin3D/GXDKRoom

func _ready() -> void:
	room.plane_added.connect(_on_plane_added)

func _on_plane_added(plane : GXDKRoomPlane) -> void:
	if plane.label == GXDKRoomPlane.LABEL_TABLE:
		var spot := room.get_plane_global_transform(plane)
		$Board.global_position = spot.origin

func _save_spot(global_spot : Transform3D) -> void:
	var anchor := room.create_anchor(global_spot)  # kept between sessions if supported
	print("anchor ", anchor.id, " local: ", anchor.is_local())
```

## Pending on the Quest

Everything real is pending validation on the headset: that Meta's runtime offers `ALPHA_BLEND`
with the vendors plugin's passthrough setting, that the transparent environments look right, that
Godot's OpenXR spatial entities find the Quest's room planes (labels, alignment, mesh) and create
and persist anchors, and the colliders against the real room. A room the Quest only exposes
through the vendors plugin (its scene manager or global mesh) has to be fed by the game with
`add_plane()` / `set_room_mesh()`.
