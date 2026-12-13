#-------------------------------------------------------------------------------
# test_gpu_staging_load.gd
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

extends SceneTree

## Test with a window and a GPU (not headless) of [GXDKStaging] loading a real stage, the
## showroom (fork issue #91): with Godot 4.8, loading with [code]use_sub_threads[/code] froze the
## main thread on D3D12 and never finished on Vulkan (Forward+), while headless it worked, so the
## headless bench could not see it. [code]check.py --gpu[/code] runs it in a window with each
## renderer and driver, in a host with texture streaming on and the shader and pipeline caches
## off, so every run compiles its shaders, as the first launch of a game does.
## [br]It is a [SceneTree] script ([code]-s[/code]), not a scene, and it does not name the kit's
## classes nor preload the bench's helpers: each of those makes the main thread compile kit
## scripts before the load, and with them compiled the same load did not freeze on this desktop
## (fork issue #91). The staging and its stage must compile their scripts while they load, as in
## a game.
## [br]Without arguments it loads as the staging does by default; with [code]-- sub[/code] it
## turns on [member GXDKStaging.load_with_sub_threads], to reproduce the problem.
## [br]A frozen main thread cannot fail by itself, so a watchdog thread prints [code]FAIL[/code]
## and kills the process after [constant TIMEOUT_MSEC]; it also tells a frozen main thread (no
## frames for [constant FROZEN_MSEC]) from a load that does not finish.
## Usage: [code]-s res://tests/gpu/test_gpu_staging_load.gd[/code] (without
## [code]--headless[/code])

const STAGING_SCENE := "res://addons/gxdk_advance/staging/gxdk_staging.tscn"
const STAGE_SCENE := "res://addons/gxdk_advance/samples/showroom/gxdk_showroom.tscn"
## Frames rendered with the stage in view before passing.
const FRAMES_AFTER_LOAD := 30
## Wall clock: the load runs in threads and the GPU work does not follow simulated time. The
## showroom loads in about 4 s on a desktop with the caches off; the staging adds its fades.
const TIMEOUT_MSEC := 60000
## Without a new frame for this long, the main thread counts as frozen.
const FROZEN_MSEC := 5000

var _failures: Array[String] = []
var _watchdog := Thread.new()
var _mutex := Mutex.new()
# Shared with the watchdog (under _mutex)
var _done := false
var _last_frame_msec := 0
var _progress := 0.0
var _stage := "starting"


func _initialize() -> void:
	var sub_threads := OS.get_cmdline_user_args().has("sub")
	print("GPU: %s, %s, %s, texture streaming %s, shader cache %s, sub-threads %s" % [
		RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_name(),
		ProjectSettings.get_setting("rendering/textures/streaming/enabled", false),
		ProjectSettings.get_setting("rendering/shader_compiler/shader_cache/enabled", true),
		sub_threads])
	if DisplayServer.get_name() == "headless":
		_failures.append("run it without --headless: it needs a window and a GPU")
		_finish()
		return
	_last_frame_msec = Time.get_ticks_msec()
	_watchdog.start(_watch.bind(Time.get_ticks_msec()))

	var start := Time.get_ticks_msec()
	# Untyped on purpose: see the class description.
	var staging = (load(STAGING_SCENE) as PackedScene).instantiate()
	staging.main_scene = STAGE_SCENE
	# Without "sub" the default stays, so the test also guards the default value.
	if sub_threads:
		staging.load_with_sub_threads = true
	root.add_child(staging)
	var screen = staging.get_node("LoadingScreen")
	_set_state("loading", 0.0)
	await process_frame
	while staging._is_loading:
		if screen.enable_press_to_continue and screen._hold_button.enabled:
			screen._on_hold_button_pressed()
		_set_state("loading", screen.progress)
		await process_frame
	print("Stage loaded in %.1f s" % ((Time.get_ticks_msec() - start) / 1000.0))
	if not staging._current_scene or staging._current_scene.scene_file_path != STAGE_SCENE:
		_failures.append("the showroom is not the current stage")

	_set_state("rendering the stage", 1.0)
	for i in FRAMES_AFTER_LOAD:
		await process_frame
		_set_state("rendering the stage", 1.0)

	_mutex.lock()
	_done = true
	_mutex.unlock()
	_watchdog.wait_to_finish()
	_finish()


# Like the bench's finish(), which this test does not preload.
func _finish() -> void:
	if _failures.is_empty():
		print("OK gpu_staging_load")
		quit(0)
	else:
		print("FAIL gpu_staging_load: %s" % "; ".join(_failures))
		quit(1)

func _set_state(stage: String, progress: float) -> void:
	_mutex.lock()
	_stage = stage
	_progress = progress
	_last_frame_msec = Time.get_ticks_msec()
	_mutex.unlock()


# Runs in its own thread: fails and kills the process if the test does not end in time.
func _watch(start: int) -> void:
	while true:
		OS.delay_msec(250)
		_mutex.lock()
		var done := _done
		var stage := _stage
		var progress := _progress
		var since_frame := Time.get_ticks_msec() - _last_frame_msec
		_mutex.unlock()
		if done:
			return
		if Time.get_ticks_msec() - start < TIMEOUT_MSEC:
			continue
		var reason := "the main thread is frozen (no frame for %.0f s)" % (since_frame / 1000.0) \
			if since_frame > FROZEN_MSEC else "the load does not finish"
		printerr("FAIL gpu_staging_load: %s after %d s, while %s at %.0f %%" % [
			reason, TIMEOUT_MSEC / 1000, stage, progress * 100.0])
		OS.kill(OS.get_process_id())
		return
