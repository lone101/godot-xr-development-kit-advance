#-------------------------------------------------------------------------------
# gxdk_staging.gd
#-------------------------------------------------------------------------------
# MIT License
#
# Copyright (c) 2026-present Bastiaan Olij, Malcolm A Nixon and contributors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#-------------------------------------------------------------------------------

@tool
class_name GXDKStaging
extends Node3D

## Signal emitted when loading screen is being showed,
## this is emitted right before we fade in the loading screen.
signal showing_loading_screen

## Signal emitted when loaded scene is being showed,
## this is emitted right before we fade in the loaded scene.
signal showing_loaded_scene

## Main scene file
@export_file('*.tscn') var main_scene : String

## If true, the player is prompted to continue
@export var prompt_for_continue : bool = false

@export_group("Loading Screen")

## If true, the loading screen is shown on every scene change, even when the
## new scene is already cached, and the scene is instantiated while the loading
## screen is visible (instead of while the view is black).
@export var always_show_loading_screen : bool = false

## Minimum time in seconds the loading screen stays visible once it is shown.
@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:s")
var minimum_loading_screen_time : float = 0.0

## If true, the stage's dependencies load on several threads
## ([code]use_sub_threads[/code] of [method ResourceLoader.load_threaded_request]).
## Off by default: with Godot 4.8 and a GPU it can freeze the game (D3D12) or
## never finish loading (Vulkan, Forward+), while headless it works. Turn it
## on only after loading every stage with it on the target device.
@export var load_with_sub_threads : bool = false

## Logo spinning on the loading screen. If empty, the one set in the loading
## screen scene is kept (the kit icon).
@export var loading_screen_logo : Texture2D:
	set(value):
		loading_screen_logo = value
		if is_inside_tree():
			_update_loading_screen()

## Splash screen texture behind the loading screen. If empty, the one set in
## the loading screen scene is kept (none).
@export var loading_screen_splash : Texture2D:
	set(value):
		loading_screen_splash = value
		if is_inside_tree():
			_update_loading_screen()

## Text shown when prompting the player to continue (it is translated if it
## is a translation key). If empty, the loading screen's text is kept.
@export var loading_screen_continue_text : String = "":
	set(value):
		loading_screen_continue_text = value
		if is_inside_tree():
			_update_loading_screen()

## Icon shown before the continue text. If empty, the loading screen's icon
## is kept (none).
@export var loading_screen_button_icon : Texture2D:
	set(value):
		loading_screen_button_icon = value
		if is_inside_tree():
			_update_loading_screen()

@export_group("Mixed Reality")

## If true, XR starts in passthrough: the real world is shown behind the scene
## on devices that support it ([member GXDKStartXR.enable_passthrough]). It can
## be changed at runtime to turn passthrough on or off.
@export var start_in_passthrough : bool = false:
	set(value):
		start_in_passthrough = value
		if is_inside_tree() and not Engine.is_editor_hint() and _start_xr:
			_start_xr.enable_passthrough = value

## If true, while passthrough is on the loading screen camera and the cameras and
## [WorldEnvironment] nodes of the loaded stage use a transparent copy of their
## environment ([method GXDKPassthrough.make_transparent_environment]).
@export var transparent_environments_in_passthrough : bool = true:
	set(value):
		transparent_environments_in_passthrough = value
		if is_inside_tree() and not Engine.is_editor_hint() and _start_xr:
			_update_passthrough_environments()

## The current scene
var _current_scene : GXDKStageBase

## The current scene path
var _current_scene_path : String

# Tween for fading
var _tween : Tween

# Misc
var _is_loading : bool = false
var _must_prompt_for_continue = true

# Original environments replaced while in passthrough, by the node holding them
var _passthrough_environments : Dictionary[Node, Environment] = {}

# Node helpers
@onready var _fade : GXDKEffectFade = $Fade
@onready var _xr_origin : XROrigin3D = $Player/XROrigin3D
@onready var _xr_camera : XRCamera3D = $Player/XROrigin3D/XRCamera3D
@onready var _loading_screen : Node3D = $LoadingScreen
@onready var _scene : Node3D = $Scene
@onready var _start_xr : GXDKStartXR = $StartXR

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Apply the loading screen settings (also in the editor, as a preview)
	_update_loading_screen()

	# Do not initialise if in the editor
	if Engine.is_editor_hint():
		return

	# Follow passthrough, and start in it if asked
	_start_xr.passthrough_changed.connect(_on_passthrough_changed)
	if start_in_passthrough:
		_start_xr.enable_passthrough = true

	# We start by loading our main level scene
	load_scene.call_deferred(main_scene)


# Verifies our staging has a valid configuration.
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()

	# Report main scene not specified
	if main_scene.is_empty():
		warnings.append("No main scene selected")

	# Report main scene invalid
	elif !FileAccess.file_exists(main_scene):
		warnings.append("Main scene doesn't exist")

	# Return warnings
	return warnings


## This function loads the [param p_scene_path] scene file.
##
## The [param user_data] parameter contains optional data passed from the old
## scene to the new scene.
##
## See [method GXDKStageBase.scene_loaded] for details on how to implement
## advanced scene-switching.
func load_scene(p_scene_path : String, user_data = null) -> void:
	# Do not load if in the editor
	if Engine.is_editor_hint():
		return

	# We're already in the process of loading a new scene
	if _is_loading:
		print("Already processing scene switching!")
		return

	# While we're loading a new scene..
	_is_loading = true

	# Start the threaded loading of the scene. If the scene is already cached
	# then this will finish immediately with THREAD_LOAD_LOADED.
	# GXDK Advance (P47): the dependencies load on several threads only if
	# load_with_sub_threads is on; the scene is instantiated here, on the main thread.
	ResourceLoader.load_threaded_request(p_scene_path, "", load_with_sub_threads)

	# If a current scene is visible then fade it out and unload it.
	if _current_scene:
		# Report pre-exiting and remove the scene signals
		_current_scene.scene_pre_exiting(user_data)
		_remove_signals(_current_scene)

		# Fade to black
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_method(_set_fade, 0.0, 1.0, 1.0)
		await _tween.finished

		# Now we remove our scene
		_current_scene.scene_exiting(user_data)
		_scene.remove_child(_current_scene)
		_current_scene.queue_free()
		_current_scene = null

	# The new scene instance, if created while the loading screen is visible
	var new_scene_instance : Node = null
	# Counts the minimum loading screen time in engine time, like the fades (P42)
	var minimum_time_timer : SceneTreeTimer = get_tree().create_timer(minimum_loading_screen_time)

	# If a continue-prompt is desired, the loading screen must always be shown
	# or the new scene has not finished loading, then switch to the loading screen.
	if prompt_for_continue or _must_prompt_for_continue or always_show_loading_screen or \
		ResourceLoader.load_threaded_get_status(p_scene_path) != ResourceLoader.THREAD_LOAD_LOADED:

		# Make our loading screen visible again and reset some stuff
		_xr_origin.set_process_internal(true)
		_xr_origin.current = true
		_xr_camera.current = true
		_loading_screen.progress = 0.0
		_loading_screen.enable_press_to_continue = false
		_loading_screen.follow_camera_enabled = true
		_loading_screen.visible = true

		# Recenter our pose, will only work on Stage,
		# we can't trigger a recenter in local or local floor modes
		# and this will be ignored
		_on_xr_pose_recenter()

		# Let the world know
		showing_loading_screen.emit()

		# Fade to visible
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_method(_set_fade, 1.0, 0.0, 1.0)
		await _tween.finished

	# If the loading screen is visible then show the progress and optionally
	# wait for the continue. Once done fade out the loading screen.
	if _loading_screen.visible:
		# Loop waiting for the scene to load
		var res : ResourceLoader.ThreadLoadStatus
		while true:
			var progress := []
			res = ResourceLoader.load_threaded_get_status(p_scene_path, progress)
			if res != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				break;

			_loading_screen.progress = progress[0]
			await get_tree().create_timer(0.1).timeout

		# Handle load error
		if res != ResourceLoader.THREAD_LOAD_LOADED:
			# Report the error to the log and console
			push_error("Error ", res, " loading resource ", p_scene_path)

			# Halt if running in the debugger
			# gdlint:ignore=expression-not-assigned
			breakpoint

			# Terminate with a non-zero error code to indicate failure
			get_tree().quit(1)

		# Instantiate the new scene (the slow part) while the loading screen is visible
		if always_show_loading_screen:
			_loading_screen.progress = 1.0
			await get_tree().process_frame
			var loaded_scene : PackedScene = ResourceLoader.load_threaded_get(p_scene_path)
			new_scene_instance = loaded_scene.instantiate()

		# Keep the loading screen visible for the minimum time
		if minimum_time_timer.time_left > 0.0:
			await minimum_time_timer.timeout

		# Wait for user to be ready
		if prompt_for_continue or _must_prompt_for_continue:
			_loading_screen.enable_press_to_continue = true
			await _loading_screen.continue_pressed

		# Now that we've prompted, we don't have to until user takes off headset
		_must_prompt_for_continue = false

		# Fade to black
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_method(_set_fade, 0.0, 1.0, 1.0)
		await _tween.finished

		# Hide our loading screen
		_loading_screen.visible = false
		_loading_screen.follow_camera_enabled = false

	# Get the loaded scene, unless already instantiated
	if not new_scene_instance:
		var new_scene : PackedScene = ResourceLoader.load_threaded_get(p_scene_path)
		new_scene_instance = new_scene.instantiate()

	# Setup our new scene
	_current_scene = new_scene_instance
	_current_scene_path = p_scene_path
	_scene.add_child(_current_scene)
	_add_signals(_current_scene)
	_update_passthrough_environments()

	# We create a small delay here to give tracking some time to update our nodes...
	await get_tree().create_timer(0.1).timeout
	_current_scene.scene_loaded(user_data)

	# Let world know
	showing_loaded_scene.emit()

	# Fade to visible
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_fade, 1.0, 0.0, 1.0)
	await _tween.finished

	# Report new scene visible
	_current_scene.scene_visible(user_data)

	# And we're done.
	_is_loading = false


## Returns true from a [method load_scene] until the new scene is fully visible: with the old
## scene fading out, the loading screen and the new scene fading in. Pausing the tree meanwhile
## stops the fades, also with a black view. GXDK Advance (P65).
func is_loading() -> bool:
	return _is_loading


## Returns true if passthrough is on (see [member start_in_passthrough]).
func is_passthrough_active() -> bool:
	return _start_xr != null and _start_xr.is_passthrough_active()


# Updates fade setting, callback for tweening
func _set_fade(p_value : float) -> void:
	_fade.fade = p_value


# Passes the loading screen settings that are set on to the loading screen
func _update_loading_screen() -> void:
	if not _loading_screen:
		return

	if loading_screen_logo:
		_loading_screen.spinning_logo = loading_screen_logo
	if loading_screen_splash:
		_loading_screen.splash_screen = loading_screen_splash
	if not loading_screen_continue_text.is_empty():
		_loading_screen.press_to_continue_text = loading_screen_continue_text
	if loading_screen_button_icon:
		_loading_screen.button_icon = loading_screen_button_icon


# While passthrough is on, swaps the environments of the loading screen camera
# and of the current stage's cameras and WorldEnvironment nodes for transparent
# copies; when it goes off, puts the originals back.
func _update_passthrough_environments() -> void:
	var transparent := transparent_environments_in_passthrough and is_passthrough_active()

	# Forget the nodes that are gone (an unloaded stage)
	for holder in _passthrough_environments.keys():
		if not is_instance_valid(holder) or not holder.is_inside_tree():
			_passthrough_environments.erase(holder)

	var holders : Array[Node] = [_xr_camera]
	if _current_scene:
		holders.append_array(_current_scene.find_children("*", "WorldEnvironment", true, false))
		holders.append_array(_current_scene.find_children("*", "Camera3D", true, false))

	for holder : Node in holders:
		var environment : Environment = holder.get("environment")
		if transparent:
			if not _passthrough_environments.has(holder) and environment:
				_passthrough_environments[holder] = environment
				holder.set("environment", GXDKPassthrough.make_transparent_environment(environment))
		elif _passthrough_environments.has(holder):
			holder.set("environment", _passthrough_environments[holder])
			_passthrough_environments.erase(holder)


func _on_passthrough_changed(_enabled : bool) -> void:
	_update_passthrough_environments()


# Add signals to our scene
func _add_signals(p_scene : GXDKStageBase):
	p_scene.request_exit_to_main_menu.connect(_on_exit_to_main_menu)
	p_scene.request_load_scene.connect(_on_load_scene)
	p_scene.request_reset_scene.connect(_on_reset_scene)


# Remove signals from our scene
func _remove_signals(p_scene : GXDKStageBase):
	p_scene.request_exit_to_main_menu.disconnect(_on_exit_to_main_menu)
	p_scene.request_load_scene.disconnect(_on_load_scene)
	p_scene.request_reset_scene.disconnect(_on_reset_scene)


# Return to the main scene
func _on_exit_to_main_menu():
	load_scene(main_scene)


# Change to a new scene
func _on_load_scene(p_scene_path : String, user_data):
	load_scene(p_scene_path, user_data)


# Reload the current scene
func _on_reset_scene(user_data):
	load_scene(_current_scene_path, user_data)


# Handle user requesting a recenter
func _on_xr_pose_recenter():
	if _is_loading:

		var play_area_mode : XRInterface.PlayAreaMode = _start_xr.get_play_area_mode()
		if play_area_mode == XRInterface.XR_PLAY_AREA_SITTING:
			# This is already handled by the headset, no need to do more!
			pass
		elif play_area_mode == XRInterface.XR_PLAY_AREA_ROOMSCALE:
			# This is already handled by the headset, we ignore the height
			pass
		else:
			# Center our player on the XROrigin3D node.
			XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)

		# Reset origin
		_xr_origin.transform = Transform3D()

		# Reset camera position
		_xr_camera.position.x = 0.0
		_xr_camera.position.z = 0.0
	elif _current_scene:
		_current_scene.pose_recentered()


func _on_xr_ended():
	# Focus lost
	if _is_loading:
		_must_prompt_for_continue = true
