---
name: gxdk-new-component
description: Add a new class, node, scene or resource to GXDK Advance (a component, a movement provider, a grab decorator, a staging option, a module) without patching the core — where to put it, how to name it, how to extend the GXDK* classes, how to generate its .uid and how to test it without a headset. Use it when creating any new .gd or .tscn in the kit or when implementing a backlog task or fork issue.
---

# Adding a new component

A new file does not clash with upstream: it is the preferred way to evolve the kit. If what you
need requires changing an existing file, start with [gxdk-core-change](../gxdk-core-change/SKILL.md)
to open the gap and come back here.

## 1. Before writing

1. Look in [features](../../../DOC/features/index.md) for a node that already does it (or almost).
2. Read the [architecture](../../../DOC/architecture/index.md) page of the piece you are going to
   extend: GXDK's scripts look for ancestors and siblings by type (`GXDKCollisionHand`,
   `XROrigin3D`, `GXDKLocomotionHandler`, `CharacterBody3D`).
3. **Where it goes.** The body extension already has it decided: folder `body/` (KIT-03). Other
   fork code goes in the core's folders by capability, in English with the `GXDK` prefix (KIT-04,
   KIT-07, KIT-08, KIT-10). Sample scenes go in `samples/` (KIT-28) and tools for games in
   `tools/` (KIT-31). Check [decisions.md](../../../DOC/changes/decisions.md#the-forks-own-decisions-kit-n)
   for a `KIT-n` that settles it; if a real choice is left, record it as a new KIT.
4. **Naming:** use the kit's own vocabulary. Do not borrow the names or the wording of other XR
   frameworks.

## 2. Writing it

- **Name:** a lower-case `gxdk_<thing>.gd` file and `class_name GXDK<Thing>`, in the folder of its
  capability (`player/movement_providers/`, `components/decorators/`, `staging/`, `hands/`,
  `effects/`, `debug/`…).
- **MIT header:** create it with `python misc/workflow_scripts/copyright_headers.py <file>` after
  writing the file (it fills in the name).
- **Class shape:** copy a real sibling's, for example `components/decorators/gxdk_grab_point.gd`:
  - `@tool` if it is seen or configured in the editor;
  - `##` help on the class and on each `@export`;
  - `#region` in the core's order;
  - `_get_configuration_warnings()` if it depends on a parent or a sibling;
  - `update_configuration_warnings()` in the setters that affect it.
- **Extend, do not copy:** inherit from the closest GXDK class (`extends GXDKMovementProvider`,
  `extends GXDKGrabPoint`) and use its hooks (`_xr_custom_pickup_handler`, `GXDKCollisionHand`
  target overrides, `GXDK.add_collision_exception()`…). Call `super()` in the methods you override.
- **Nothing game-specific:** no `res://` paths outside the kit, no game autoloads
  (`SettingsManager`), no character names or brands. Whatever changes per game goes in `@export`.
- **`.tscn` scenes:** create them from Godot (or with the `godot-ai` MCP) rather than by hand. By
  hand: `ext_resource` with real `uid` and `path` and nodes with the right `owner`. Do not create
  in `_ready()` geometry that should be visible in the editor.
- **Per-frame physics queries:** `*_into()` with the query and the result as members, and
  `exclude` and radii set only when they change (KIT-47,
  [queries every frame](../../../DOC/architecture/physics-and-utilities.md#queries-every-frame)).
- **Physics layers:** use the `GXDKPhysicsLayers` constants
  ([physics and utilities](../../../DOC/architecture/physics-and-utilities.md)); if you need a new
  one, record it there.
- **Plugin:** if it adds a gizmo, a custom type or a dock, register it in `plugin.gd`
  (`_enter_tree` / `_exit_tree`), as `snap_zone_gizmo` does (that is a core patch).
- **Comments and strings in English** (KIT-21).

## 3. UID

Every new `.gd`, `.gdshader` and resource carries its `.uid` next to it, versioned. Generate it
with:

```powershell
python .claude/skills/gxdk-check/check.py --copy-uid --output "<scratchpad>/check"
```

## Testing it

1. Run [gxdk-check](../gxdk-check/SKILL.md). It leaves the host set up in `<output>/host/`.
2. Add a test to the [test bench](../../../DOC/testing/test-bench.md#adding-a-test)
   (`tests/test_<thing>.tscn` with its script, ending with `Bench.finish()` and `OK`/`FAIL`). Move
   the controllers with fake trackers (`Bench.add_controller_tracker`) or `GXDKDesktopSimulator`;
   with OpenXR off there is no tracking.
3. Run it with `check.py --tests <thing>`. For screenshots, launch it by hand without `--headless`
   on the host (`Bench.capture()`), and look at them.
4. What can only be seen with the headset stays **pending validation in VR**: say so.

## 4. Documenting it

Use [gxdk-docs](../gxdk-docs/SKILL.md): add the class to the page of its capability in
`DOC/features/` (properties, signals and methods with their real defaults) and to the
`class_name` list of [features/index.md](../../../DOC/features/index.md), the README's component
table, the backlog, and close its issue (`Closes #n`). If a game skill in `skills/` covers that
area, update it in the same commit.
