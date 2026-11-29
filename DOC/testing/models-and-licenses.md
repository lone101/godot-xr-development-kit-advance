# Sample models and licenses

> **When to read:** you are going to change or regenerate the tests' mannequin, add another sample
> asset, or redistribute the kit and need to know the license of each thing.
> **Sources:** `tests/models/` (KIT-05), `LICENSE`, `README.md` (*Licensing* section), Meshy tasks
> of 2026-11-28.

## The kit's license

- **Code:** MIT (`LICENSE`), with upstream's header on every `.gd`
  (`Copyright (c) 2026-present Bastiaan Olij, Malcolm A Nixon and contributors`). The fork's own
  code (`body/`, `tests/`…) carries the same header and the same license.
- **Upstream images** (`images/`, icons): CC0 unless stated otherwise (`README.md`).
- **No asset of the game** *the game* is in the repository: no character models,
  textures or scenes. The sample models are generated separately (below).

## Sample mannequin

| File | Contents | Size |
|---|---|---|
| `tests/models/gxdk_test_mannequin_body.glb` | Full body, 15,494 triangles, 66-bone Mixamo skeleton (`mixamorig:*`, with 4-phalanx fingers and `headfront`), plain grey material, no textures or UVs. 1.70 m, facing +Z, in T pose. | 594 KB |
| `tests/models/gxdk_test_mannequin_arms.glb` | Arms only for `IK_ARMS`: the faces whose vertices weigh at least 85 % on upper arm, forearm, hand or fingers (5,034 triangles), same skeleton, with the cut holes capped (40 more triangles). | 222 KB |
| `tests/models/generate_mannequin.py` | Generates the model in Meshy (preview → refine → rigging). | |
| `tests/models/prepare_mannequin.py` | Prepares it in Blender 5.2 (removes the texture, cuts the arms, exports). | |
| `tests/models/cap_arms.py` | Caps the holes of the arms model's cut by editing the `.glb` (Python and numpy, no Blender): it duplicates the vertices of each open edge with their skin and the cap's normal, and triangulates them. Without a cap, the open stump looked like a flattened arm from outside. | |

`GXDKBoneProfile` detects it by the Mixamo convention (Godot turns `:` into `_` when importing).
Measurements (`tests/measure_hand.gd`): arm 0.459 m, hand 0.191 m, palm 0.125 m, hand/arm 0.416.

### Origin

Generated on **2026-11-28** with the **Meshy** API (`api.meshy.ai`), with the fork author's
account, **20 credits** in total:

| Step | Task | Parameters | Credits |
|---|---|---|---|
| Preview (text-to-3d) | `01a2236c-58dc-71dd-91fc-eca279b1d35a` | `model_type: smart-topology`, `ai_model: meshy-t2`, `target_polycount: 15000`, `pose_mode: t-pose` | 5 |
| Refine (texture, required by rigging) | `01a2236c-decd-7609-9d2b-a9bdc4fb6fbe` | `texture_resolution: 2k` | 10 |
| Rigging | `01a2236d-4991-70b6-85f8-ac30a3c08d81` | `height_meters: 1.7`, `skeleton_template: mixamo`, `include_fingers: true` | 5 |

Prompt:

> Full body adult human test mannequin, gender-neutral, wearing a plain tight light grey bodysuit,
> standing in T-pose with arms straight out horizontally, palms facing down, five fingers clearly
> separated and slightly spread, bare hands, bald smooth head, neutral face, realistic human
> proportions, symmetrical, simple shoes

The refine texture (2048 px, almost white) is removed in `prepare_mannequin.py`: it adds nothing
to the tests and would weigh about 2 MB.

### License

According to Meshy's terms, what is generated with a **paid subscription** belongs to whoever
generates it and can be used and redistributed, also commercially; what is generated with the
**free plan** is under **CC BY 4.0** (attribution to Meshy). The author confirmed on 2026-11-29
that the account has a **paid plan**, so the mannequin is theirs and is distributed with the kit
under **MIT**. Attribution is not required, but it is kept as a courtesy: *"Test mannequin
generated with Meshy (meshy.ai)"*.

### Regenerating it

In a temporary folder (never in the repository, and never in the game), with `MESHY_API_KEY` in
the environment:

```powershell
python <repo>/tests/models/generate_mannequin.py all
& "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python <repo>/tests/models/prepare_mannequin.py
```

Then cap the shoulder cut of the arms model:

```powershell
python <repo>/tests/models/cap_arms.py gxdk_test_mannequin_arms.glb
```

Copy both `.glb` files to `tests/models/`, run `check.py --tests` and update this page (ids,
credits, measurements). Check the balance first: each full generation costs about 20 credits.

## Adding another sample asset

- Never from a game. Generated (Meshy, with its prompt and tasks here) or with a CC0/CC BY license
  noted here with its URL.
- In `tests/models/`, light: no textures unless needed, or 512 px at most.
- A row in the table above with its size, and the script that generates it or the source URL.
