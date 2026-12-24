#-------------------------------------------------------------------------------
# test_gpu_fade_off_camera.gd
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

## Test with a window and a GPU (not headless) of [GXDKEffectFade] away from the camera (fork
## issue #111, patch P61): with the effect under the scene's root, behind the camera, the fade
## must still cover the view, looking away from it and towards it. Its full-screen quad used to
## be culled where the node is, so nothing was faded. The message must also show in front of
## the camera (one [member GXDKEffectFade.message_distance] ahead), not in front of the node.
## [br]Opaque red quads fill the view both ways; the centre pixel must be red without the fade
## and black with it.
## Usage: [code]-s res://tests/gpu/test_gpu_fade_off_camera.gd[/code] (without
## [code]--headless[/code])

const FADE_SCRIPT := "res://addons/gxdk_advance/effects/fade/gxdk_fade.gd"
## Most a channel can be off its expected value (8-bit render target, tonemapping).
const TOLERANCE := 0.06

var _failures: Array[String] = []
var _viewport: SubViewport
var _camera: Camera3D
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
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)

	_camera = Camera3D.new()
	_viewport.add_child(_camera)
	_camera.current = true

	# Opaque red in front of the camera and behind it, filling the view both ways.
	for z in [-2.0, 2.0]:
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(10, 10)
		quad.mesh = mesh
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = Color.RED
		quad.material_override = material
		quad.position = Vector3(0, 0, z)
		_viewport.add_child(quad)

	# Neutral tonemapping, so red stays red.
	var world_environment := WorldEnvironment.new()
	world_environment.environment = Environment.new()
	world_environment.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_viewport.add_child(world_environment)

	# The effect under the scene's root, 3 m behind the camera (its quad 2.5 m behind).
	_fade = (load(FADE_SCRIPT) as Script).new()
	_fade.position = Vector3(0, 0, 3)
	_viewport.add_child(_fade)
	_run.call_deferred()


func _run() -> void:
	for turn in [0.0, PI]:
		var way := "looking away from the effect" if turn == 0.0 else "looking at the effect"
		_camera.rotation = Vector3(0, turn, 0)
		await _check("%s, no fade" % way, 0.0, Color(1, 0, 0, 1))
		await _check("%s, fade 1" % way, 1.0, Color(0, 0, 0, 1))
	# The message, in front of the camera.
	_camera.rotation = Vector3.ZERO
	_fade.set("fade", 0.0)
	await _frames()
	_fade.set("message", "Test")
	_fade.set("fade", 1.0)
	await _frames()
	var label := _fade.get("_message") as Node3D
	var want: Vector3 = _camera.global_position \
		- _camera.global_basis.z * float(_fade.get("message_distance"))
	var off := label.global_position.distance_to(want) if label else INF
	print("message %.3f m from 1 m in front of the camera" % off)
	if off > 0.05:
		_failures.append("the message is %.3f m from the front of the camera" % off)
	_finish()


func _frames() -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw


## Checks the centre pixel is [param expected].
func _check(label: String, fade: float, expected: Color) -> void:
	_fade.set("fade", fade)
	await _frames()
	var pixel := _viewport.get_texture().get_image().get_pixel(32, 32)
	print("%s: %s (expected %s)" % [label, pixel, expected])
	for c in 3:
		if absf(pixel[c] - expected[c]) > TOLERANCE:
			_failures.append("%s: pixel %s, expected %s" % [label, pixel, expected])
			break


func _finish() -> void:
	if _failures.is_empty():
		print("OK gpu_fade_off_camera")
		quit(0)
	else:
		print("FAIL gpu_fade_off_camera: %s" % "; ".join(_failures))
		quit(1)
