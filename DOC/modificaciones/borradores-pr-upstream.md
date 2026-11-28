# Borradores de PR a GodotVR

> **Cuándo leer:** vas a enviar a GodotVR un parche del fork, o quieres saber qué PR están listos.
> **Fuentes:** [parches-al-nucleo.md](parches-al-nucleo.md), skill `gxdk-cambiar-nucleo` (paso 5).

Cada PR está listo para enviarse, pero **no se ha abierto ninguno**: abrirlo es público y lo decide
el usuario. Al abrirlo, apunta su número en el parche y aquí.

| Parche | Rama propuesta | Estado |
|---|---|---|
| [P1](#p1--suelo-csg) | `fix/raycast-body-csg-floor` | Borrador (2026-11-28), sin abrir. |
| [P2](#p2--material-nulo-en-la-ui) | `fix/ui-2d-in-3d-null-material` | Borrador (2026-11-28), sin abrir. |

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

**gdlint** (gdtoolkit 4.5.0, 2026-11-28): ninguno de los dos parches añade problemas. Los dos
ficheros ya los traen de upstream (7 cada uno: líneas de más de 100 caracteres, espacios al final,
un argumento sin usar) y siguen siendo los mismos 7 tras el parche. `gxdk_raycast_body.gd` ni
siquiera se puede analizar por la cadena multilínea de `debug_show_info`; se comparó con esa cadena
puesta en una sola línea. El CI de GodotVR no los detecta porque en `static_checks.yml` la línea
`if [ -f $file]; then` no tiene espacio antes de `]`, la condición siempre falla y gdlint nunca se
ejecuta. Si el revisor pregunta, es eso.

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

## P2 · Material nulo en la UI

- **Fichero:** `components/ui/gxdk_ui_2d_in_3d.gd`.
- **Título:** `Fix GXDKUI2Din3D null material error when using custom_material`

Cuerpo:

```markdown
When `custom_material` is set, `GXDKUI2Din3D._update_material()` never creates the internal
`ShaderMaterial`, so `_material` stays `null`. `_set_shader_parameters()` is still called from the
`display_subrect` and `display_viewport` setters and from `_process()`, and fails:

    SCRIPT ERROR: Cannot call method 'set_shader_parameter' on a null value.
       at: GXDKUI2Din3D._set_shader_parameters (gxdk_ui_2d_in_3d.gd:167)

Because `_viewport_size` is never updated in that case, `_process()` keeps calling it, so the
error repeats every frame (in our project it stalled the start-up).

This PR guards both branches with `_material != null`. Without `custom_material` the behaviour is
unchanged.

How to reproduce: add a `GXDKUI2Din3D` with a `SubViewport` as `display_viewport` and any
`custom_material`, then change `display_subrect` or resize the viewport.

Note: with `custom_material`, `_process()` still calls `_set_shader_parameters()` every frame, now
as a no-op. A follow-up could skip it, but this PR keeps the fix minimal.
```

Diff:

```diff
@@ -163,7 +163,7 @@ func _update_material():
 
 
 func _set_shader_parameters():
-	if display_viewport:
+	if display_viewport and _material != null:
 		_material.set_shader_parameter("albedo_texture", display_viewport.get_texture())
 
 		_viewport_size = display_viewport.size
@@ -173,7 +173,7 @@ func _set_shader_parameters():
 		else:
 			_material.set_shader_parameter("uv_offset", Vector2(display_subrect.position) / Vector2(_viewport_size))
 			_material.set_shader_parameter("uv_scale", Vector2(display_subrect.size) / Vector2(_viewport_size))
-	else:
+	elif _material != null:
 		_material.set_shader_parameter("albedo_texture", null)
 
 
```
