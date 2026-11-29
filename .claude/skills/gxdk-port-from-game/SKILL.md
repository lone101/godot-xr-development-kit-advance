---
name: gxdk-port-from-game
description: Bring into GXDK Advance a piece that the game the game built on top of GXDK — the gxdk_cuerpo_xr module (IK arms, full body), StagingJuego, LocomocionPie, TiradorAgarrable, ModoSinCasco, calibration or the test scenes — removing everything game-specific and without breaking the game. Use it when the user says "bring X from the game into the kit".
---

# Porting a piece of the game to the kit

The game is in `C:\GODOT\Projects\the-game` and is **read-only** from here: do not
change it unless the user asks. Inventory and priorities:
[project extensions](../../../DOC/changes/project-extensions.md) and
[backlog](../../../DOC/roadmap/backlog.md). **Never copy the game's assets** (models, textures,
scenes); sample assets are generated ([models and licenses](../../../DOC/testing/models-and-licenses.md)).

## 1. Prior decisions

Check [decisions.md](../../../DOC/changes/decisions.md#the-forks-own-decisions-kit-n) for the
existing ones: the body module lives in `body/` (KIT-03), the API is English with the `GXDK`
prefix (KIT-04), everything written to the repository is English (KIT-21). If the piece raises a
new real choice, ask the user and record it with [gxdk-docs](../gxdk-docs/SKILL.md).

## 2. Reading the whole piece

- The game's source code, not only its documentation.
- Its documentation here: [body extension](../../../DOC/body/index.md) or the inventory row.
- Its dependencies on the game. Find them with:
  ```powershell
  Select-String -Path <files> -Pattern 'res://(?!addons/(godot-xr-development-kit|gxdk_cuerpo_xr))|ConfigManager|TrajeEspacial|ModoSinCasco|/root/'
  ```

## 3. Making it generic

| In the game | In the kit |
|---|---|
| A `res://assets/...` path, a character's model | An empty `@export`, or a royalty-free sample resource |
| A game autoload (`ConfigManager.largo_brazo_calibrado`) | An `@export` or signal; the game fills it in |
| A game class (`TrajeEspacial`) | A signal or virtual method the game connects |
| A value tuned for a character or for the Quest 3 | A reasonable, documented default |
| `res://addons/gxdk_cuerpo_xr/` paths | `res://addons/godot-xr-development-kit/...` |

- Keep inheritance and composition: if the game inherits from `GXDKCollisionHand`, so does the
  kit. If the piece overrode something of upstream (`StagingJuego.load_scene()`), consider opening
  a gap in the core ([gxdk-core-change](../gxdk-core-change/SKILL.md)) instead of copying the
  method.
- Bring the **why** too: the game's DECs that justify each decision go on the module's page,
  summarised.
- Keep the history in `git log` with one commit per piece, in English, quoting the game's source
  commit.

## 4. Conventions and checking

Those of [gxdk-new-component](../gxdk-new-component/SKILL.md): MIT header, `class_name`, `.uid`
generated with `--copy-uid`, no geometry created in `_ready()` except what already was so in the
game (the body model, documented). Then [gxdk-check](../gxdk-check/SKILL.md) with `--tests`: the
[test bench](../../../DOC/testing/test-bench.md) already repeats `poc/cuerpo_xr` and
`poc/colision_manos` with the sample mannequin; if the piece brings its own test, add it there.

What came up when bringing `gxdk_cuerpo_xr` (2026-11-28):
- **New UIDs, never the game's:** do not copy its `.uid` files or the `uid=` of its `.tscn`/`.tres`;
  if the game ever loads both copies, they would clash. Remove the header's `uid=` and let Godot
  set it when saving.
- **`.tres` and `.tscn` with a UID:** only the editor sets it. With `--script` there is no UID and an
  inherited scene comes out flattened. Use a temporary `EditorPlugin` in the host, launched with
  `--headless --editor`: `EditorInterface.open_scene_from_path(prefab, true)` (new inherited scene),
  change nodes and `EditorInterface.save_scene_as(path)`; then copy the file to the repository.
- **`set_script()` on an already created node loses its script variables** (the right hand ended
  with `hand = 0`). Save the properties with `PROPERTY_USAGE_SCRIPT_VARIABLE` first and set them
  again.
- gdlint wants gdtoolkit's definition order (signals, enums, constants, `@export`, public
  variables, private ones) and lines of at most 100 columns.

## 5. Not breaking the game

The game keeps its copy until it is decided how it consumes the kit (submodule or copy, backlog
P0). Do not change its paths or its copy. Write on the module's page what the game would have to
change to switch to the kit's version: paths, class names and renamed properties.

## 6. Documenting

- The module's page up to date (for `gxdk_cuerpo_xr`, `DOC/body/`) with the new paths.
- `project-extensions.md`: the row becomes "ported (YYYY-MM-DD)".
- Backlog and issue: tick the task and close the issue.
- What the game only tested without a headset stays **pending validation in VR**.
