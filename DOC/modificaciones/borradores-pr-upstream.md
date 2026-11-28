# Borradores de PR a GodotVR

> **Cuándo leer:** vas a enviar a GodotVR un parche del fork, o quieres saber qué PR están listos.
> **Fuentes:** [parches-al-nucleo.md](parches-al-nucleo.md), skill `gxdk-cambiar-nucleo` (paso 5).

Cada PR está listo para enviarse, pero **no se ha abierto ninguno**: abrirlo es público y lo decide
el usuario. Al abrirlo, apunta su número en el parche y aquí.

| Parche | Rama propuesta | Estado |
|---|---|---|
| [P1](#p1--suelo-csg) | `fix/raycast-body-csg-floor` | Borrador (2026-11-28), sin abrir. |

## Cómo enviarlo

El diff de cada PR toca solo un fichero del núcleo, y ese fichero no ha cambiado en
`godotvr/main` desde `605459a`. No hace falta cherry-pick (los commits del fork llevan también
`DOC/`): se saca el diff del fichero y se aplica sobre una rama limpia.

```powershell
git fetch godotvr
git diff godotvr/main main -- <fichero> > $env:TEMP\pr.patch
git switch -c <rama> godotvr/main
git apply $env:TEMP\pr.patch
git commit -am "<título del PR>"
git push origin <rama>
gh pr create --repo GodotVR/godot-xr-development-kit --head lone101:<rama> --base main --title "<título>" --body-file <cuerpo.md>
git switch main
```

La prueba sin casco que reproduce cada fallo (Godot 4.7.2, `--headless`, en el proyecto
anfitrión de `comprobar.py`) está resumida en cada PR. No se ha probado en el casco.

## P1 · Suelo CSG

- **Fichero:** `player/movement_providers/gxdk_raycast_body.gd`.
- **Título:** `Fix GXDKRaycastBody script error when standing on a CSG floor`

Cuerpo:

```markdown
`GXDKRaycastBody._process_locomotion()` stores the floor raycast collider in a variable typed
`CollisionObject3D`. A `CSGShape3D` with `use_collision` enabled is a valid collider for
`intersect_ray()`, but it does not inherit from `CollisionObject3D`, so the assignment fails
every physics frame:

    SCRIPT ERROR: Trying to assign value of type 'CSGBox3D' to a variable of type 'CollisionObject3D'.

On device this broke the OpenXR frame (`XR_ERROR_CALL_ORDER_INVALID`) while walking on a CSG floor.

This PR leaves the variable untyped. The `is StaticBody3D` / `is RigidBody3D` checks that follow
are still safe; a CSG floor falls through to the default friction (1.0).

How to reproduce: a `CSGBox3D` with `use_collision = true` as the floor and a player using
`GXDKRaycastBody`. A minimal headless check is a ray query against the CSG box followed by
`var c : CollisionObject3D = hit.collider`.
```

Diff:

```diff
@@ -251,7 +251,9 @@ func _process_locomotion(delta : float) -> void:
 		# Note: in this setup our move_and_slide won't understand whether we are on the floor or not.
 		# We thus need to mimic the behaviour normally handled by CharacterBody3D
 
-		var collision_object : CollisionObject3D = collision.collider
+		# Untyped on purpose: the collider can be a CSGShape3D (use_collision),
+		# which is not a CollisionObject3D.
+		var collision_object = collision.collider
 		collision_height = (character_transform_inverse * collision.position).y
 		var collision_normal : Vector3 = character_transform_inverse.basis * collision.normal
 		if collision_height < 0.0:
```
