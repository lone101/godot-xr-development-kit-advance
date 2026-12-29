#-------------------------------------------------------------------------------
# test_staging_loading_screen.gd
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

extends Node3D

## Headless test of the loading screen options of [GXDKStaging] (patches P4 and P5):
## [br]1. By default, the loading screen keeps its logo and its text, and reloading a stage that is
## already cached does not show it.
## [br]2. With [member GXDKStaging.loading_screen_logo] and
## [member GXDKStaging.loading_screen_continue_text] set at runtime, the screen uses them.
## [br]3. With [member GXDKStaging.always_show_loading_screen] it also shows with the stage cached,
## lasts at least [member GXDKStaging.minimum_loading_screen_time] and the stage is instantiated
## with it in view.
## [br]4. The same options set before entering the tree (as in [code]main.tscn[/code]) reach the
## loading screen.
## [br]5. The loading screen processes (spins its logo) only while it is visible in the tree (P47):
## on while it shows, off once the staging hides it, and off while a parent hides it.
## [br]6. [method GXDKStaging.is_loading] is true from the request, with the old stage still there,
## until the new one is visible (P65).
## Times are engine time (the sum of the process deltas), like [GXDKStaging]'s timers and fades
## (P42), so the test holds on simulated time ([code]--fixed-fps 60[/code]).
## Usage: [code]res://tests/test_staging_loading_screen.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const Stage := preload("res://tests/gxdk_test_stage.gd")
const STAGING_SCENE := "res://addons/gxdk_advance/staging/gxdk_staging.tscn"
const STAGE_SCENE := "res://tests/gxdk_test_stage.tscn"
const KIT_ICON := "res://addons/gxdk_advance/icon.png"
const DEFAULT_TEXT := "Hold trigger to continue"
const CUSTOM_TEXT := "Hold the trigger to continue"
## Minimum loading screen time requested in test 3.
const MIN_TIME := 1.5
## Duration of GXDKStaging's fade to black, which comes after the minimum time.
const FADE_TIME := 1.0
## Margin of the times, in seconds.
const TOLERANCE := 0.1
## Maximum time of a scene change before treating it as hung. Wall clock on purpose: the scene
## loads in a thread, which does not follow simulated time.
const TIMEOUT_MSEC := 20000

var _failures: Array[String] = []
# Keeps the stage in the resource cache, so "cached" reloads finish loading at once. Without it the
# reload loads again in a thread, which in real time ends during the 1 s fade to black but on
# simulated time does not: the fade takes a few milliseconds of wall clock.
var _stage_scene: PackedScene = load(STAGE_SCENE)
var _staging: GXDKStaging
var _screen: GXDKLoadingScreen
var _shown_count: int = 0
var _clock := 0.0  # engine time, in seconds
var _shown_time := 0.0
var _hidden_time := 0.0
var _shown_frame: int = 0
var _hidden_frame: int = 0
# Whether the loading screen was processing each time it started showing.
var _processing_when_shown: Array[bool] = []


func _ready() -> void:
	await _test_defaults()
	await _test_runtime_options()
	await _test_options_before_ready()
	await _test_processing_follows_visibility()
	Bench.finish(get_tree(), "staging_loading_screen", _failures)


func _process(delta: float) -> void:
	_clock += delta


# 1. Default values: GXDK's usual behaviour.
func _test_defaults() -> void:
	await _make_staging({})
	if _screen.spinning_logo == null or _screen.spinning_logo.resource_path != KIT_ICON:
		_failures.append("default: the logo is not the kit's icon")
	if _screen.press_to_continue_text != DEFAULT_TEXT:
		_failures.append("default: the text is \"%s\"" % _screen.press_to_continue_text)

	# First load: the screen shows (it has to be pressed to continue).
	await _wait_scene_change("first load")
	if _shown_count != 1:
		_failures.append("first load: the loading screen showed %d times" % _shown_count)

	if _staging.is_loading():
		_failures.append("is_loading(): true with the stage visible")

	# Reload of a cached stage: GXDK does not show the screen.
	_shown_count = 0
	_staging._current_scene.reset_scene()
	if not _staging.is_loading():
		_failures.append("is_loading(): false with the old stage fading out")
	_staging.showing_loaded_scene.connect(func() -> void:
		if not _staging.is_loading():
			_failures.append("is_loading(): false with the new stage fading in"), CONNECT_ONE_SHOT)
	await _wait_scene_change("default reload")
	print("Default, cached reload: loading screen %d times" % _shown_count)
	if _shown_count != 0:
		_failures.append("default: the loading screen shows with the stage cached")


# 2 and 3. Options set with the staging already running.
func _test_runtime_options() -> void:
	var logo := _make_logo()
	_staging.loading_screen_logo = logo
	_staging.loading_screen_continue_text = CUSTOM_TEXT
	_check_custom_screen("at runtime", logo)

	_staging.always_show_loading_screen = true
	_staging.minimum_loading_screen_time = MIN_TIME
	_shown_count = 0
	_hidden_frame = 0
	_staging._current_scene.reset_scene()
	await _wait_scene_change("always shown reload")
	var visible_time := _hidden_time - _shown_time
	print("Always shown: screen %d times, %.2f s in view; stage instantiated %d frames after" % [
		_shown_count, visible_time, Stage.created_frame - _shown_frame])
	if _shown_count != 1:
		_failures.append("always shown: the loading screen showed %d times" % _shown_count)
	elif visible_time < MIN_TIME + FADE_TIME - TOLERANCE:
		_failures.append("always shown: the screen lasted %.2f s (minimum %.1f + fade)" % [
			visible_time, MIN_TIME])
	if Stage.created_frame < _shown_frame or Stage.created_frame > _hidden_frame:
		_failures.append("always shown: the stage was not instantiated with the screen in view")
	await _free_staging()


# 4. Options set before adding the staging to the tree.
func _test_options_before_ready() -> void:
	var logo := _make_logo()
	await _make_staging({
		"loading_screen_logo": logo,
		"loading_screen_continue_text": CUSTOM_TEXT,
		"always_show_loading_screen": true,
	})
	_check_custom_screen("before entering", logo)
	await _wait_scene_change("load with options set before")
	await _free_staging()


func _check_custom_screen(when: String, logo: Texture2D) -> void:
	if _screen.spinning_logo != logo:
		_failures.append("%s: the screen does not use the new logo" % when)
	if _screen.press_to_continue_text != CUSTOM_TEXT:
		_failures.append("%s: the text is \"%s\"" % [when, _screen.press_to_continue_text])
	var label: Label3D = _screen.get_node("PressToContinue")
	if label.text != CUSTOM_TEXT:
		_failures.append("%s: the Label3D says \"%s\"" % [when, label.text])


# 5. The loading screen does no work while hidden.
func _test_processing_follows_visibility() -> void:
	await _make_staging({})
	await _wait_scene_change("load for the processing check")
	if _processing_when_shown.is_empty() or _processing_when_shown.has(false):
		_failures.append("processing: the loading screen did not process while shown %s" % [
			_processing_when_shown])

	# Hidden by the staging once the stage is shown: no processing, the logo stays still.
	if _screen.visible:
		_failures.append("processing: the loading screen is still visible after the load")
	var processing_hidden := _screen.is_processing()
	if processing_hidden:
		_failures.append("processing: the loading screen processes while hidden")
	var angle: float = _screen.spinning_logo_angle
	await Bench.process_frames(get_tree(), 5)
	if _screen.spinning_logo_angle != angle:
		_failures.append("processing: the logo spins while the loading screen is hidden")

	# Shown again: it processes and the logo turns.
	_screen.visible = true
	if not _screen.is_processing():
		_failures.append("processing: the loading screen does not process once shown again")
	await Bench.process_frames(get_tree(), 5)
	if _screen.spinning_logo_angle == angle:
		_failures.append("processing: the logo does not spin once shown again")

	# A hidden parent hides it too.
	_staging.visible = false
	var hidden_by_parent := _screen.is_processing()
	_staging.visible = true
	var shown_by_parent := _screen.is_processing()
	print("Processing: while shown %s, hidden %s, hidden by its parent %s, shown again %s" % [
		_processing_when_shown, processing_hidden, hidden_by_parent,
		shown_by_parent])
	if hidden_by_parent:
		_failures.append("processing: the loading screen processes while its parent is hidden")
	if not shown_by_parent:
		_failures.append("processing: the loading screen does not process once its parent shows")
	_screen.visible = false
	await _free_staging()


# Creates GXDK's staging with the test stage and the properties of [param options], set before
# adding it to the tree, and waits for its first load to start.
func _make_staging(options: Dictionary) -> void:
	_staging = (load(STAGING_SCENE) as PackedScene).instantiate()
	_staging.main_scene = STAGE_SCENE
	for property: String in options:
		_staging.set(property, options[property])
	_shown_count = 0
	_staging.showing_loading_screen.connect(_on_showing_loading_screen)
	add_child(_staging)
	_screen = _staging.get_node("LoadingScreen")
	_screen.visibility_changed.connect(_on_loading_screen_visibility_changed)
	# load_scene() is called deferred from _ready().
	await get_tree().process_frame


func _free_staging() -> void:
	_staging.queue_free()
	await get_tree().process_frame
	_staging = null
	_screen = null


# Waits for the current scene change to finish, pressing "continue" if it asks for it.
func _wait_scene_change(what: String) -> void:
	var start := Time.get_ticks_msec()
	await get_tree().process_frame
	while _staging._is_loading:
		if _screen.enable_press_to_continue and _screen._hold_button.enabled:
			_screen._on_hold_button_pressed()
		if Time.get_ticks_msec() - start > TIMEOUT_MSEC:
			_failures.append("%s: the scene change does not finish" % what)
			return
		await get_tree().process_frame


func _make_logo() -> Texture2D:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 0.5, 0.0))
	return ImageTexture.create_from_image(image)


func _on_showing_loading_screen() -> void:
	_shown_count += 1
	_processing_when_shown.append(_screen.is_processing())
	_shown_time = _clock
	_shown_frame = Engine.get_process_frames()


func _on_loading_screen_visibility_changed() -> void:
	if _screen and not _screen.visible:
		_hidden_time = _clock
		_hidden_frame = Engine.get_process_frames()
