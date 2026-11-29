# Borradores de PR a GodotVR

> **Cuándo leer:** vas a enviar a GodotVR un parche del fork, o quieres saber qué PR están listos.
> **Fuentes:** [parches-al-nucleo.md](parches-al-nucleo.md), skill `gxdk-cambiar-nucleo` (paso 5).

**No se envían más issues ni PR a GodotVR (KIT-20, 2026-11-29):** el seguimiento va en los
[issues del fork](https://github.com/lone101/godot-xr-development-kit-advance/issues). Estos
borradores quedan como referencia de cada parche. **Abierto:** [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136) (2026-11-29) con los tres arreglos, P1, P2 y P6, un
commit cada uno, en la rama `fix/runtime-errors` de este repo. Sigue abierto. P9 se propuso en el issue
[GodotVR#137](https://github.com/GodotVR/godot-xr-development-kit/issues/137) y se cerró al decidir KIT-20; sigue en el fork, [#1](https://github.com/lone101/godot-xr-development-kit-advance/issues/1). El resto no se envía.

| Parche | Rama propuesta | Estado |
|---|---|---|
| [P1](#p1--suelo-csg) | `fix/runtime-errors` | Abierto en [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136) (2026-11-29), junto con P2 y P6. |
| [P2](#p2--material-nulo-en-la-ui) | `fix/runtime-errors` | Abierto en [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136) (2026-11-29), junto con P1 y P6. |
| [P4](#p4--logo-y-textos-de-la-pantalla-de-carga) | `feature/staging-loading-screen-settings` | No se envía (KIT-20). |
| [P5](#p5--carga-siempre-visible) | `feature/staging-always-show-loading-screen` | No se envía (KIT-20). Va después de P4. |
| [P6](#p6--excepción-de-un-cuerpo-liberado) | `fix/runtime-errors` | Abierto en [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136) (2026-11-29), junto con P1 y P2. |
| [P7](#p7--giro-de-un-physicalbone3d) | `feature/pickup-physical-bone-orientation` | No se envía (KIT-20). Toca `gxdk.gd`, como P6, en otra función: se pueden enviar en cualquier orden. |
| [P8](#p8--poses-de-dedos-en-los-overrides) | `feature/finger-poses-in-target-overrides` | No se envía (KIT-20). Toca `gxdk_pickup.gd`, como P7, en otra función. |
| [P9](#p9--herramienta-de-agarre-en-el-editor) | — | No se envía (KIT-20). El issue [GodotVR#137](https://github.com/GodotVR/godot-xr-development-kit/issues/137) se cerró; panel en inglés en el fork, [#1](https://github.com/lone101/godot-xr-development-kit-advance/issues/1). |

## Cómo enviarlo

El diff de cada PR toca solo un fichero del núcleo, y ese fichero no ha cambiado en
`godotvr/main` desde `605459a`. P4 y P5 tocan el mismo, `staging/gxdk_staging.gd`: P5 se aplica
sobre P4 (comparten el grupo `Loading Screen` del inspector), así que su rama sale de la de P4 y
se envía cuando P4 esté aceptado, o se juntan en un solo PR si el revisor lo prefiere. Para P4,
`git diff godotvr/main b4c258d -- staging/gxdk_staging.gd`; para P5,
`git diff b4c258d 26acd20 -- staging/gxdk_staging.gd`. No hace falta cherry-pick (los commits del fork llevan también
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

**gdlint** (gdtoolkit 4.5.0, 2026-11-28): ninguno de los parches añade problemas
(`gxdk_staging.gd` sale limpio antes y después de P4 y P5). Los dos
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

## P4 · Logo y textos de la pantalla de carga

- **Fichero:** `staging/gxdk_staging.gd`.
- **Título:** `Add loading screen settings (logo, splash, continue text, button icon) to GXDKStaging`

Cuerpo:

```markdown
The loading screen is an instance inside `gxdk_staging.tscn`, so a project that wants its own
logo or prompt text has to edit the kit's `gxdk_loading_screen.tscn` (lost on every update) or
enable "Editable Children" on the staging instance.

This PR adds a "Loading Screen" inspector group to `GXDKStaging` with `loading_screen_logo`,
`loading_screen_splash`, `loading_screen_continue_text` and `loading_screen_button_icon`. When set,
each one is passed to the matching `GXDKLoadingScreen` property (`spinning_logo`, `splash_screen`,
`press_to_continue_text`, `button_icon`) on `_ready()` (also in the editor, as a preview) and when
changed. Left empty (the default), the loading screen keeps what its scene sets, so existing
projects are unaffected.

How to test: set `loading_screen_logo` and `loading_screen_continue_text` on the staging instance
in `main.tscn` and run; the loading screen shows them. Checked headless in Godot 4.7.2 (settings
set before entering the tree and at runtime); not yet checked on a headset.
```

Diff:

```diff
@@ -42,6 +42,40 @@ signal showing_loaded_scene
 ## If true, the player is prompted to continue
 @export var prompt_for_continue : bool = false
 
+@export_group("Loading Screen")
+
+## Logo spinning on the loading screen. If empty, the one set in the loading
+## screen scene is kept (the kit icon).
+@export var loading_screen_logo : Texture2D:
+	set(value):
+		loading_screen_logo = value
+		if is_inside_tree():
+			_update_loading_screen()
+
+## Splash screen texture behind the loading screen. If empty, the one set in
+## the loading screen scene is kept (none).
+@export var loading_screen_splash : Texture2D:
+	set(value):
+		loading_screen_splash = value
+		if is_inside_tree():
+			_update_loading_screen()
+
+## Text shown when prompting the player to continue (it is translated if it
+## is a translation key). If empty, the loading screen's text is kept.
+@export var loading_screen_continue_text : String = "":
+	set(value):
+		loading_screen_continue_text = value
+		if is_inside_tree():
+			_update_loading_screen()
+
+## Icon shown before the continue text. If empty, the loading screen's icon
+## is kept (none).
+@export var loading_screen_button_icon : Texture2D:
+	set(value):
+		loading_screen_button_icon = value
+		if is_inside_tree():
+			_update_loading_screen()
+
 ## The current scene
 var _current_scene : GXDKStageBase
 
@@ -65,6 +99,9 @@ var _must_prompt_for_continue = true
 
 # Called when the node enters the scene tree for the first time.
 func _ready() -> void:
+	# Apply the loading screen settings (also in the editor, as a preview)
+	_update_loading_screen()
+
 	# Do not initialise if in the editor
 	if Engine.is_editor_hint():
 		return
@@ -241,6 +278,21 @@ func _set_fade(p_value : float) -> void:
 	_fade.fade = p_value
 
 
+# Passes the loading screen settings that are set on to the loading screen
+func _update_loading_screen() -> void:
+	if not _loading_screen:
+		return
+
+	if loading_screen_logo:
+		_loading_screen.spinning_logo = loading_screen_logo
+	if loading_screen_splash:
+		_loading_screen.splash_screen = loading_screen_splash
+	if not loading_screen_continue_text.is_empty():
+		_loading_screen.press_to_continue_text = loading_screen_continue_text
+	if loading_screen_button_icon:
+		_loading_screen.button_icon = loading_screen_button_icon
+
+
 # Add signals to our scene
 func _add_signals(p_scene : GXDKStageBase):
 	p_scene.request_exit_to_main_menu.connect(_on_exit_to_main_menu)
```

## P5 · Carga siempre visible

- **Fichero:** `staging/gxdk_staging.gd` (sobre P4).
- **Título:** `Add option to always show the loading screen in GXDKStaging`

Cuerpo:

```markdown
`GXDKStaging.load_scene()` only shows the loading screen if the new scene has not finished loading
when the fade to black ends. When the scene is already cached (going back to a stage, resetting
it) the loading screen is skipped and `instantiate()`, which can take seconds for a big scene,
runs while the view is black, so the headset shows a black, stuttering view.

This PR adds two settings to the "Loading Screen" group:

- `always_show_loading_screen` (default `false`): show the loading screen on every scene change
  and instantiate the new scene while it is visible, before fading to black.
- `minimum_loading_screen_time` (default `0.0`): once shown, keep the loading screen visible for
  at least this many seconds (counted from before its fade in).

With the defaults `load_scene()` behaves as before. Projects currently override `load_scene()`
entirely to get this behaviour.

How to test: enable `always_show_loading_screen`, set `minimum_loading_screen_time` to 1.5 and
call `reset_scene()` from a stage. Checked headless in Godot 4.7.2: with the defaults a cached
reload skips the loading screen; with the option it is shown for the minimum time plus the fade
and the stage is instantiated while it is visible. Not yet checked on a headset.
```

Diff (sobre P4):

```diff
@@ -44,6 +44,15 @@ signal showing_loaded_scene
 
 @export_group("Loading Screen")
 
+## If true, the loading screen is shown on every scene change, even when the
+## new scene is already cached, and the scene is instantiated while the loading
+## screen is visible (instead of while the view is black).
+@export var always_show_loading_screen : bool = false
+
+## Minimum time in seconds the loading screen stays visible once it is shown.
+@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:s")
+var minimum_loading_screen_time : float = 0.0
+
 ## Logo spinning on the loading screen. If empty, the one set in the loading
 ## screen scene is kept (the kit icon).
 @export var loading_screen_logo : Texture2D:
@@ -169,9 +178,13 @@ func load_scene(p_scene_path : String, user_data = null) -> void:
 		_current_scene.queue_free()
 		_current_scene = null
 
-	# If a continue-prompt is desired or the new scene has not finished
-	# loading, then switch to the loading screen.
-	if prompt_for_continue or _must_prompt_for_continue or \
+	# The new scene instance, if created while the loading screen is visible
+	var new_scene_instance : Node = null
+	var loading_screen_shown_msec : int = Time.get_ticks_msec()
+
+	# If a continue-prompt is desired, the loading screen must always be shown
+	# or the new scene has not finished loading, then switch to the loading screen.
+	if prompt_for_continue or _must_prompt_for_continue or always_show_loading_screen or \
 		ResourceLoader.load_threaded_get_status(p_scene_path) != ResourceLoader.THREAD_LOAD_LOADED:
 
 		# Make our loading screen visible again and reset some stuff
@@ -224,6 +237,19 @@ func load_scene(p_scene_path : String, user_data = null) -> void:
 			# Terminate with a non-zero error code to indicate failure
 			get_tree().quit(1)
 
+		# Instantiate the new scene (the slow part) while the loading screen is visible
+		if always_show_loading_screen:
+			_loading_screen.progress = 1.0
+			await get_tree().process_frame
+			var loaded_scene : PackedScene = ResourceLoader.load_threaded_get(p_scene_path)
+			new_scene_instance = loaded_scene.instantiate()
+
+		# Keep the loading screen visible for the minimum time
+		var remaining_time : float = minimum_loading_screen_time - \
+			(Time.get_ticks_msec() - loading_screen_shown_msec) / 1000.0
+		if remaining_time > 0.0:
+			await get_tree().create_timer(remaining_time).timeout
+
 		# Wait for user to be ready
 		if prompt_for_continue or _must_prompt_for_continue:
 			_loading_screen.enable_press_to_continue = true
@@ -243,11 +269,13 @@ func load_scene(p_scene_path : String, user_data = null) -> void:
 		_loading_screen.visible = false
 		_loading_screen.follow_camera_enabled = false
 
-	# Get the loaded scene
-	var new_scene : PackedScene = ResourceLoader.load_threaded_get(p_scene_path)
+	# Get the loaded scene, unless already instantiated
+	if not new_scene_instance:
+		var new_scene : PackedScene = ResourceLoader.load_threaded_get(p_scene_path)
+		new_scene_instance = new_scene.instantiate()
 
 	# Setup our new scene
-	_current_scene = new_scene.instantiate()
+	_current_scene = new_scene_instance
 	_current_scene_path = p_scene_path
 	_scene.add_child(_current_scene)
 	_add_signals(_current_scene)
```

## P6 · Excepción de un cuerpo liberado

- **Ficheros:** `gxdk.gd`, `player/components/gxdk_physical_movement_handler.gd`,
  `player/movement_providers/gxdk_raycast_body.gd` (tres ficheros, un solo arreglo).
- **Título:** `Fix null collision exception after freeing a body that is still an exception`
- **gdlint:** no añade problemas (los nombres nuevos van en `snake_case`; `bodyA`/`bodyB` ya
  traían avisos).

Cuerpo:

```markdown
When a picked up body is dropped, `GXDKPickup` releases its collision exception with the player
body, and `GXDK` removes it once the two bodies no longer overlap (after a 1 s delay). If the body
is freed before that happens, the physics server keeps its RID in the exception list of the
player's `CharacterBody3D`. From then on, `get_collision_exceptions()` returns `null` for it and
logs an engine error on every call (Jolt and Godot Physics):

    ERROR: Parameter "body" is null.
       at: body_get_object_instance_id (modules/jolt_physics/jolt_physics_server_3d.cpp:662)

and both `GXDKPhysicalMovementHandler._physics_process()` and
`GXDKRaycastBody._process_locomotion()` fail every physics frame:

    SCRIPT ERROR: Cannot call method 'get_rid' on a null value.

`_on_collision_check_timer()` erases the pair once a body is invalid, but it never removes the
exception from the body that is still alive, so the error never stops.

This PR:
- stores both RIDs in `CollisionExceptionPair`;
- connects to `tree_exiting` of each body in a pair: when the body is queued for deletion its
  exceptions are removed right away; otherwise (freed with `free()`, or just removed from the tree)
  a deferred call removes the exception of the remaining body by RID if the other one is gone;
- does the same RID cleanup in the timer for pairs with an invalid body;
- skips `null` entries in the three loops over `get_collision_exceptions()`
  (`check_body_collision()`, the head fade check and the floor raycast), as a safety net.

How to reproduce: pick up a `RigidBody3D` with a `GXDKCollisionHand`, release it next to the hand
(so it still overlaps) and `queue_free()` it within a second.
Tested headless (Godot 4.7.2): before, the script error every frame; after, no null exception and
no engine error with `queue_free()`. With a direct `free()`, the engine error shows once, for a
single frame, until the deferred cleanup runs.
```

Diff:

```diff
diff --git a/gxdk.gd b/gxdk.gd
index 9558146..5a6871a 100644
--- a/gxdk.gd
+++ b/gxdk.gd
@@ -106,3 +106,5 @@ static func check_body_collision(physics_body: PhysicsBody3D, at: Transform3D) -
 	for exception in physics_body.get_collision_exceptions():
-		exclude.push_back(exception.get_rid())
+		# Null if the other body was freed before its exception was removed.
+		if exception:
+			exclude.push_back(exception.get_rid())
 
@@ -249,2 +251,4 @@ class CollisionExceptionPair:
 	var registered: bool
+	var rid_a: RID
+	var rid_b: RID
 
@@ -282,3 +286,7 @@ static func _find_collision_exception_pair(bodyA: PhysicsBody3D, bodyB: PhysicsB
 		cep.registered = false
+		cep.rid_a = bodyA.get_rid()
+		cep.rid_b = bodyB.get_rid()
 		_collision_exception_pairs.push_back(cep)
+		_watch_body(bodyA)
+		_watch_body(bodyB)
 		return cep
@@ -296,3 +304,4 @@ static func _on_collision_check_timer():
 			# No longer valid, probably because our scene was unloaded.
-			# Collision exceptions are no longer active so just erase.
+			# Remove the exception from the body that is still alive and erase.
+			_remove_freed_collision_exception(cep)
 			_collision_exception_pairs.erase(cep)
@@ -405,2 +414,49 @@ static func remove_collision_exception(bodyA: PhysicsBody3D, bodyB: PhysicsBody3
 
+# Connect to a body so we can remove its collision exceptions when it is freed.
+static func _watch_body(body: PhysicsBody3D) -> void:
+	var callable: Callable = _on_watched_body_tree_exiting.bind(body)
+	if not body.tree_exiting.is_connected(callable):
+		body.tree_exiting.connect(callable)
+
+
+# A body with collision exceptions leaves the tree. If it is being freed,
+# the physics server would keep its RID in the exception list of the other body,
+# and get_collision_exceptions() would return null for it (and log an error).
+static func _on_watched_body_tree_exiting(body: PhysicsBody3D) -> void:
+	if body.is_queued_for_deletion():
+		var removed: bool = false
+		for cep in _collision_exception_pairs.duplicate():
+			if cep.bodyA == body or cep.bodyB == body:
+				if cep.registered and is_instance_valid(cep.bodyA) and is_instance_valid(cep.bodyB):
+					cep.bodyA.remove_collision_exception_with(cep.bodyB)
+					cep.bodyB.remove_collision_exception_with(cep.bodyA)
+				_collision_exception_pairs.erase(cep)
+				removed = true
+
+		if removed:
+			_update_inferred_collision_exceptions()
+	else:
+		# Freed directly or just removed from the tree, check once it is gone.
+		_remove_freed_collision_exceptions.call_deferred()
+
+
+# Remove the collision exceptions of pairs in which a body was freed.
+static func _remove_freed_collision_exceptions() -> void:
+	for cep in _collision_exception_pairs.duplicate():
+		if not is_instance_valid(cep.bodyA) or not is_instance_valid(cep.bodyB):
+			_remove_freed_collision_exception(cep)
+			_collision_exception_pairs.erase(cep)
+
+
+# Remove the exception from the body of this pair that is still alive, by RID.
+static func _remove_freed_collision_exception(cep: CollisionExceptionPair) -> void:
+	if not cep.registered:
+		return
+
+	if is_instance_valid(cep.bodyA):
+		PhysicsServer3D.body_remove_collision_exception(cep.rid_a, cep.rid_b)
+	if is_instance_valid(cep.bodyB):
+		PhysicsServer3D.body_remove_collision_exception(cep.rid_b, cep.rid_a)
+
+
 # Make sure we have additional collisions for chained objects.
diff --git a/player/components/gxdk_physical_movement_handler.gd b/player/components/gxdk_physical_movement_handler.gd
index 1a92a8c..579dbea 100644
--- a/player/components/gxdk_physical_movement_handler.gd
+++ b/player/components/gxdk_physical_movement_handler.gd
@@ -315,3 +315,5 @@ func _physics_process(delta) -> void:
 		for exception in exceptions:
-			exclude.push_back(exception.get_rid())
+			# Null if the other body was freed before its exception was removed.
+			if exception:
+				exclude.push_back(exception.get_rid())
 
diff --git a/player/movement_providers/gxdk_raycast_body.gd b/player/movement_providers/gxdk_raycast_body.gd
index fb31cc9..5f1d2b1 100644
--- a/player/movement_providers/gxdk_raycast_body.gd
+++ b/player/movement_providers/gxdk_raycast_body.gd
@@ -238,3 +238,5 @@ func _process_locomotion(delta : float) -> void:
 	for exception in _character_body.get_collision_exceptions():
-		exclude.push_back(exception.get_rid())
+		# Null if the other body was freed before its exception was removed.
+		if exception:
+			exclude.push_back(exception.get_rid())
 
```

## P7 · Giro de un `PhysicalBone3D`

- **Ficheros:** `gxdk.gd`, `player/interaction_functions/gxdk_pickup.gd`.
- **Título:** `Apply orientation to a picked up PhysicalBone3D`
- **gdlint:** no añade problemas (25 y 42, los mismos que antes).

Cuerpo:

```markdown
Since `605459a`, `GXDKPickup` can pick up a `PhysicalBone3D` and `GXDK.apply_force_to_target()`
moves it with impulses, but its orientation was left as a TODO in `_handle_picked_up_dynamic()`:
a held bone followed the hand position but not its rotation.

This PR:
- widens `GXDK.apply_torque_to_target()` to `PhysicsBody3D`, like `apply_force_to_target()`.
  A `RigidBody3D` still gets `apply_torque()`. `PhysicalBone3D` has no torque methods, so it gets
  the impulse for the step through `PhysicsServer3D.body_apply_torque_impulse(rid, torque * delta)`,
  the same way the linear force is applied as `apply_central_impulse(force * delta)`. Other types
  `push_error`, as in `apply_force_to_target()`;
- calls it for `PhysicalBone3D` in `_handle_picked_up_dynamic()` and removes the TODO branch.

How to test: a `Skeleton3D` with one bone, a `PhysicalBoneSimulator3D` and a `PhysicalBone3D`
with a box shape, simulating. Pick it up with a `GXDKCollisionHand`, lift it and turn the controller
60 degrees around the vertical axis. Tested headless (Godot 4.7.2): before, the bone turned
0.1 degrees; after, 60.0 degrees, the same as a `RigidBody3D` box in the same test. Not tested yet
with a jointed ragdoll or on device.
```

Diff:

```diff
diff --git a/gxdk.gd b/gxdk.gd
index 5a6871a..c62b207 100644
--- a/gxdk.gd
+++ b/gxdk.gd
@@ -207,7 +207,8 @@ static func apply_force_to_target(
 
 ## Calculate and apply torque needed to orientate rigid body to target.
+## Works with RigidBody3D and PhysicalBone3D.
 static func apply_torque_to_target(
 		delta : float,
-		apply_to: RigidBody3D,
+		apply_to: PhysicsBody3D,
 		global_target_orientation : Basis,
 		proportion : float = 1.0,
@@ -215,4 +216,8 @@ static func apply_torque_to_target(
 		parent_global_orientation : Basis = Basis()
 	):
+	if not apply_to is RigidBody3D and not apply_to is PhysicalBone3D:
+		push_error("apply_torque_to_target only works with RigidBody3D and PhysicalBone3D")
+		return
+
 	# Apply torque to rotate hand to tracked orientation:
 	var half_t2 = 0.5 * delta * delta
@@ -233,5 +238,9 @@ static func apply_torque_to_target(
 
 	# Apply as our torque
-	apply_to.apply_torque(proportion * torque)
+	if apply_to is RigidBody3D:
+		apply_to.apply_torque(proportion * torque)
+	elif apply_to is PhysicalBone3D:
+		# PhysicalBone3D has no torque functions, apply the impulse for this step instead.
+		PhysicsServer3D.body_apply_torque_impulse(apply_to.get_rid(), proportion * torque * delta)
 #endregion
 
diff --git a/player/interaction_functions/gxdk_pickup.gd b/player/interaction_functions/gxdk_pickup.gd
index 7eef459..2d27ebc 100644
--- a/player/interaction_functions/gxdk_pickup.gd
+++ b/player/interaction_functions/gxdk_pickup.gd
@@ -884,5 +884,5 @@ func _handle_picked_up_dynamic(delta: float, controller_target: Transform3D, glo
 			global_target.basis = global_target.basis.orthonormalized().slerp(closest_offset.basis, closest_factor)
 
-		if _picked_up is RigidBody3D:
+		if _picked_up is RigidBody3D or _picked_up is PhysicalBone3D:
 			# Apply angular motion to picked up object.
 			# We always do this on primary only!
@@ -891,7 +891,4 @@ func _handle_picked_up_dynamic(delta: float, controller_target: Transform3D, glo
 				parent_angular_velocity, parent_global_basis
 			)
-		else:
-			# TODO implement something for this!
-			pass
 
 	# If we're close to a snap zone, lerp!
```

## P8 · Poses de dedos en los overrides

- **Ficheros:** `hands/gxdk_collision_hand.gd`, `player/interaction_functions/gxdk_pickup.gd`.
- **Título:** `Make finger poses part of the target override system`
- **gdlint:** no añade problemas (9 y 42, los mismos que antes).

Cuerpo:

```markdown
`GXDKPickup.pickup_object()` had a TODO: "make finger poses part of the override system as well".
Today the pickup writes the grab point's finger poses straight into the hand's `finger_poses` and
`open_finger_poses`, and sets them to `null` on drop. Any poses set on the hand itself are lost
after the first pickup, and any other code that moves the hand with a target override has no way
to set finger poses without fighting the pickup.

This PR:
- adds optional `finger_poses` / `open_finger_poses` to `TargetOverride` and to
  `GXDKCollisionHand.add_target_override()` (new trailing parameters, default `null`);
- applies to the finger poses modifier the poses of the highest priority override that has them,
  or the hand's own `finger_poses` / `open_finger_poses` when none does;
- keeps the poses of an existing override when the same target is added again without poses, so
  an offset can be updated on its own (a common pattern: re-adding an override to adjust it);
- adds `get_current_finger_poses()` / `get_current_open_finger_poses()` to read what is applied;
- makes `GXDKPickup` pass the grab point poses in its override, and stop clearing the hand's poses
  on drop.

Existing calls keep working with the defaults. The only behaviour change: the hand's own
`finger_poses` now survive a pickup. Code that read `hand.finger_poses` to find the held object's
poses should use `get_current_finger_poses()`.

How to test: set `finger_poses` on a `GXDKCollisionHand`, pick up an object with a `GXDKGrabPoint`
that has its own poses, then drop it. Tested headless (Godot 4.7.2): the grab point poses apply
while held (also after re-adding the override without poses), a higher priority override with
other poses wins while active, and the hand's own poses come back on drop.
```

Diff:

```diff
diff --git a/hands/gxdk_collision_hand.gd b/hands/gxdk_collision_hand.gd
index 82eec87..3fd52df 100644
--- a/hands/gxdk_collision_hand.gd
+++ b/hands/gxdk_collision_hand.gd
@@ -112,9 +112,11 @@ const ORIENT_DISPLACEMENT := 0.05
 
 ## Set finger poses
+## A target override with finger poses takes precedence over these,
+## see [method add_target_override].
 @export var finger_poses: GXDKFingerPoses:
 	set(value):
 		finger_poses = value
 		if _finger_pose_modifier:
-			_finger_pose_modifier.finger_poses = finger_poses
+			_update_finger_poses()
 
 
@@ -127,5 +129,5 @@ const ORIENT_DISPLACEMENT := 0.05
 		open_finger_poses = value
 		if _finger_pose_modifier:
-			_finger_pose_modifier.open_finger_poses = open_finger_poses
+			_update_finger_poses()
 
 
@@ -226,9 +228,18 @@ class TargetOverride:
 	var offset : Transform3D
 
+	## Finger poses while this override is active (optional)
+	var finger_poses : GXDKFingerPoses
+
+	## Open finger poses while this override is active (optional)
+	var open_finger_poses : GXDKFingerPoses
+
 	## Target-override constructor
-	func _init(t : Node3D, p : int, o : Transform3D = Transform3D()):
+	func _init(t : Node3D, p : int, o : Transform3D = Transform3D(), \
+		fp : GXDKFingerPoses = null, ofp : GXDKFingerPoses = null):
 		target = t
 		priority = p
 		offset = o
+		finger_poses = fp
+		open_finger_poses = ofp
 
 
@@ -442,11 +453,25 @@ func trigger_haptic_pulse(action_name: String, frequency: float = 0.0, amplitude
 ## move to the highest priority target, or the [XRController3D] if no override
 ## is specified.
-func add_target_override(target : Node3D, priority : int, offset : Transform3D = Transform3D()) \
+## [param p_finger_poses] and [param p_open_finger_poses] optionally set the
+## finger poses while this override is active. The highest priority override
+## with finger poses wins over [member finger_poses] and [member open_finger_poses].
+## If an override for [param target] already exists and no finger poses are
+## given, its finger poses are kept (so the offset can be updated on its own).
+func add_target_override(target : Node3D, priority : int, offset : Transform3D = Transform3D(), \
+	p_finger_poses : GXDKFingerPoses = null, p_open_finger_poses : GXDKFingerPoses = null) \
 	-> void:
+	# Keep the finger poses of an existing override for this target
+	if not p_finger_poses and not p_open_finger_poses:
+		for o in _target_overrides:
+			if o.target == target:
+				p_finger_poses = o.finger_poses
+				p_open_finger_poses = o.open_finger_poses
+				break
+
 	# Remove any existing target override from this source
 	var modified := _remove_target_override(target)
 
 	# Insert the target override
-	_insert_target_override(target, priority, offset)
+	_insert_target_override(target, priority, offset, p_finger_poses, p_open_finger_poses)
 	modified = true
 
@@ -464,4 +489,17 @@ func remove_target_override(target : Node3D) -> void:
 	if modified:
 		_update_target()
+
+
+## Returns the finger poses applied to the hand: those of the highest priority
+## target override that has finger poses, or [member finger_poses].
+func get_current_finger_poses() -> GXDKFingerPoses:
+	var override : TargetOverride = _get_finger_poses_override()
+	return override.finger_poses if override else finger_poses
+
+
+## Returns the open finger poses applied to the hand, see [method get_current_finger_poses].
+func get_current_open_finger_poses() -> GXDKFingerPoses:
+	var override : TargetOverride = _get_finger_poses_override()
+	return override.open_finger_poses if override else open_finger_poses
 #endregion
 
@@ -760,8 +798,9 @@ func _process(_delta):
 # order.
 func _insert_target_override( \
-	target : Node3D, priority : int, offset : Transform3D = Transform3D() \
+	target : Node3D, priority : int, offset : Transform3D = Transform3D(), \
+	p_finger_poses : GXDKFingerPoses = null, p_open_finger_poses : GXDKFingerPoses = null \
 	) -> void:
 	# Construct the target override
-	var override := TargetOverride.new(target, priority, offset)
+	var override := TargetOverride.new(target, priority, offset, p_finger_poses, p_open_finger_poses)
 
 	# Iterate over all target overrides in the list
@@ -818,4 +857,25 @@ func _update_target() -> void:
 			# Reposition to our target override
 			global_transform = _target_override.global_transform * _target_offset
+
+	# Finger poses may come from our target overrides
+	_update_finger_poses()
+
+
+# Returns the highest priority target override with finger poses (or null)
+func _get_finger_poses_override() -> TargetOverride:
+	for o in _target_overrides:
+		if o.finger_poses or o.open_finger_poses:
+			return o
+
+	return null
+
+
+# This function applies the current finger poses to our finger poses modifier.
+func _update_finger_poses() -> void:
+	if not _finger_pose_modifier:
+		return
+
+	_finger_pose_modifier.finger_poses = get_current_finger_poses()
+	_finger_pose_modifier.open_finger_poses = get_current_open_finger_poses()
 #endregion
 
@@ -853,6 +913,5 @@ func _add_hand_modifiers(p_hand_mesh : Node3D) -> void:
 	# Add finger poses modifier
 	_finger_pose_modifier = GXDKFingerPosesModifier3D.new()
-	_finger_pose_modifier.finger_poses = finger_poses
-	_finger_pose_modifier.open_finger_poses = open_finger_poses
+	_update_finger_poses()
 	skeleton_node.add_child(_finger_pose_modifier)
 
diff --git a/player/interaction_functions/gxdk_pickup.gd b/player/interaction_functions/gxdk_pickup.gd
index 2d27ebc..69c8ad4 100644
--- a/player/interaction_functions/gxdk_pickup.gd
+++ b/player/interaction_functions/gxdk_pickup.gd
@@ -350,12 +350,7 @@ func pickup_object(object : GrabObject):
 
 	if _xr_collision_hand:
-		# Apply target override
-		_xr_collision_hand.add_target_override(_picked_up, 1, _grab_offset)
-
-		# TODO make finger poses part of the override system as well!
-
-		# Set finger poses based on what we've picked up (if applicable)
-		_xr_collision_hand.finger_poses = finger_poses
-		_xr_collision_hand.open_finger_poses = open_finger_poses
+		# Apply target override, with finger poses based on what we've picked up (if applicable)
+		_xr_collision_hand.add_target_override(
+			_picked_up, 1, _grab_offset, finger_poses, open_finger_poses)
 
 		# TODO, should make this an automatic when target override changes
@@ -394,6 +389,4 @@ func drop_held_object( \
 
 		_xr_collision_hand.remove_target_override(_picked_up)
-		_xr_collision_hand.finger_poses = null
-		_xr_collision_hand.open_finger_poses = null
 
 		# Reset our tween
```

## P9 · Herramienta de agarre en el editor

- **Ficheros:** `plugin.gd` (el parche) y los nuevos `editor/grab_pose/gxdk_grab_pose_dock.gd`,
  `hands/poses/gxdk_finger_pose_solver.gd` y `hands/poses/gxdk_grab_surface.gd`, con sus `.uid`.
  Sin `DOC/` ni `tests/`: el banco de pruebas es del fork. Los textos del panel están en inglés desde
  el 2026-11-29 (fork #1).
- **Título:** `Add a grab pose editor: place the hand and auto-close the fingers on a GXDKGrabPoint`
- **gdlint:** no añade problemas (la línea larga de `snap_zone_gizmo` ya estaba).

Cuerpo:

```markdown
`GXDKGrabPoint` has a TODO: "be able to specify a pose for the hand that we'll use, be nice if we
can auto generate this." This PR adds both:

- `GXDKFingerPoseSolver` (RefCounted, usable in game and in the editor): skins the GXDK hand mesh
  in the grab point space (the oriented MiddleMetacarpal bone, where `GXDKPickup` puts the hand),
  places the palm on a surface point along its normal, and closes each finger joint by joint until
  the skin touches the object. It returns a `GXDKFingerPoses` that `GXDKFingerPosesModifier3D`
  applies as is (same rotation maths).
- `GXDKGrabSurface`: the collision shapes of a body. Box, sphere, cylinder and capsule use exact
  signed distances (no physics needed); other shapes use physics queries filtered to the body.
- A "Grab pose" dock: select a body or one of its `GXDKGrabPoint` nodes, click "Mark point" and
  click on the object in the 3D view. The grab point is created or moved and the fingers close on
  the object. Then fine tune the hand (gizmo, rotate around the palm normal, move along it) and
  each finger (sliders), switch hands, or mirror the point for the other hand. Everything is
  stored in the grab point (`transform`, `finger_poses`) with undo/redo.

`plugin.gd` creates the dock and forwards `_handles()` and `_forward_3d_gui_input()` to it; the
3D view click is only taken while "Mark point" is active.

How to test: tested headless with Godot 4.7.2 (box, sphere, cylinder, capsule and a convex shape,
both hands: all five fingers touch at 1 mm without the skin entering the shape, the real modifier
puts the fingertips within 1 mm of the solver, a picked up object makes the hand use the pose),
and the dock was driven inside a headless editor (click, undo, switch hands, mirror, save and
reload).
```

Diff de `plugin.gd`:

```diff
diff --git a/plugin.gd b/plugin.gd
index 88dba35..878203d 100644
--- a/plugin.gd
+++ b/plugin.gd
@@ -27,7 +27,11 @@
 @tool
 extends EditorPlugin
 
+const GRAB_POSE_DOCK := \
+	"res://addons/godot-xr-development-kit/editor/grab_pose/gxdk_grab_pose_dock.gd"
+
 var snap_zone_gizmo: EditorNode3DGizmoPlugin
+var grab_pose_dock: Control
 
 func _enable_plugin():
 	# Add autoloads here.
@@ -46,6 +50,10 @@ func _enter_tree():
 	if snap_zone_gizmo:
 		add_node_3d_gizmo_plugin(snap_zone_gizmo)
 
+	# Grab pose editor: dock to place the hand and pose the fingers on a GXDKGrabPoint.
+	grab_pose_dock = load(GRAB_POSE_DOCK).new()
+	grab_pose_dock.setup(self)
+
 
 func _exit_tree():
 	# Clean-up of the plugin goes here.
@@ -53,3 +61,17 @@ func _exit_tree():
 	if snap_zone_gizmo:
 		remove_node_3d_gizmo_plugin(snap_zone_gizmo)
 		snap_zone_gizmo = null
+
+	if grab_pose_dock:
+		grab_pose_dock.cleanup()
+		grab_pose_dock = null
+
+
+func _handles(object: Object) -> bool:
+	return grab_pose_dock != null and grab_pose_dock.handles(object)
+
+
+func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
+	if grab_pose_dock:
+		return grab_pose_dock.forward_3d_gui_input(viewport_camera, event)
+	return AFTER_GUI_INPUT_PASS
```
