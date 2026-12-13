#-------------------------------------------------------------------------------
# test_gpu_passthrough_fade.gd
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

## Test with a window and a GPU (not headless) of [GXDKEffectFade]'s fade to the real world
## (fork issue #92, patch P49): with [member GXDKEffectFade.passthrough] on and a transparent
## viewport, the fade must leave the frame transparent (alpha 0) where it is faded, so the
## headset's compositor shows the real world, and the black fade must keep it opaque. Headless
## nothing is drawn, so only a GPU can tell whether the blend mode does it.
## [br]It renders an opaque red quad that fills a transparent [SubViewport] (with a camera and
## the effect), reads the centre pixel and checks: no fade (opaque red), passthrough fade at 1
## (transparent), at 0.5 (part red, part transparent), and the black fade at 1 (opaque black).
## Half way is a range: Forward+ gives the red in sRGB (0.74, alpha 0.50) and Mobile's
## 10-10-10-2 buffer keeps 2 bits of alpha (0.54, alpha 0.33).
## Usage: [code]-s res://tests/gpu/test_gpu_passthrough_fade.gd[/code] (without
## [code]--headless[/code])

const FADE_SCRIPT := "res://addons/gxdk_advance/effects/fade/gxdk_fade.gd"
## Most a channel can be off its expected value (8-bit render target, tonemapping).
const TOLERANCE := 0.06

var _failures: Array[String] = []
var _viewport: SubViewport
var _fade: Node3D


func _initialize() -> void:
	print("GPU: %s, %s, %s" % [RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_name()])
	if DisplayServer.get_name() == "headless":
		_failures.append("run it without --headless: it needs a window and a GPU")
		_finish()
		return
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(64, 64)
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)

	var camera := Camera3D.new()
	_viewport.add_child(camera)
	camera.current = true

	# Opaque red in front of the camera, filling the view.
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(10, 10)
	quad.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color.RED
	quad.material_override = material
	quad.position = Vector3(0, 0, -2)
	_viewport.add_child(quad)

	# Neutral tonemapping, so red stays red.
	var world_environment := WorldEnvironment.new()
	world_environment.environment = Environment.new()
	world_environment.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_viewport.add_child(world_environment)

	_fade = (load(FADE_SCRIPT) as Script).new()
	camera.add_child(_fade)
	_run.call_deferred()


func _run() -> void:
	await _check("no fade", false, 0.0, Color(1, 0, 0, 1))
	await _check("passthrough fade 1", true, 1.0, Color(0, 0, 0, 0))
	await _check("passthrough fade 0.5", true, 0.5, Color(0.2, 0, 0, 0.2), Color(0.9, 0, 0, 0.8))
	await _check("black fade 1", false, 1.0, Color(0, 0, 0, 1))
	_finish()


## Checks the centre pixel is [param expected] or, with [param highest], between both.
func _check(label: String, passthrough: bool, fade: float, expected: Color,
		highest := Color(-1, -1, -1, -1)) -> void:
	_fade.set("passthrough", passthrough)
	_fade.set("fade", fade)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	var pixel := image.get_pixel(32, 32)
	var ranged := highest.a >= 0.0
	var low := expected if ranged else expected - Color(TOLERANCE, TOLERANCE, TOLERANCE, TOLERANCE)
	var high := highest if ranged else expected + Color(TOLERANCE, TOLERANCE, TOLERANCE, TOLERANCE)
	print("%s: %s (expected %s to %s)" % [label, pixel, low, high])
	for c in 4:
		if pixel[c] < low[c] - (TOLERANCE if ranged else 0.0) \
				or pixel[c] > high[c] + (TOLERANCE if ranged else 0.0):
			_failures.append("%s: pixel %s, expected %s to %s" % [label, pixel, low, high])
			break


func _finish() -> void:
	if _failures.is_empty():
		print("OK gpu_passthrough_fade")
		quit(0)
	else:
		print("FAIL gpu_passthrough_fade: %s" % "; ".join(_failures))
		quit(1)
