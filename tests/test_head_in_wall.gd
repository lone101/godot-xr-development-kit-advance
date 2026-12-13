#-------------------------------------------------------------------------------
# test_head_in_wall.gd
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

## Headless test of what happens when the head goes into a wall (fork issue #92, patch P49), with
## the GXDK player ([code]prefabs/gxdk_character_body_3d.tscn[/code]) and a fake [code]head[/code]
## tracker, facing a wall whose face is at [constant WALL_Z]:
## [br]1. [constant GXDKPhysicalMovementHandler.HeadCollisionMode.FADE]: with the head just inside
## the wall the screen is black and the arrow points back, away from the wall (down on the
## message); far inside (the body left behind) too; back out, no fade.
## [br]2. [constant GXDKPhysicalMovementHandler.HeadCollisionMode.PUSH_BACK]: the head never goes
## into the wall, the body stays under it and the screen is not faded.
## [br]3. [constant GXDKPhysicalMovementHandler.HeadCollisionMode.FADE_TO_PASSTHROUGH]: without a
## passthrough capable interface the fade stays black; with a fake one as the primary interface
## it turns passthrough on while faded (alpha blend, transparent viewport, the passthrough
## material) and off again when the head comes out.
## [br]4. [GXDKEffectFade]'s arrow turns towards its direction and hides with
## [member GXDKPhysicalMovementHandler.fade_show_arrow] off.
## Usage: [code]res://tests/test_head_in_wall.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
const MODE := GXDKPhysicalMovementHandler.HeadCollisionMode
## Face of the wall in front of the player (it fills z < WALL_Z).
const WALL_Z := -0.6
## Eye height of the fake head.
const EYE := 1.6
## Head just inside the wall (its centre on the face) and far inside (the body left behind).
const HEAD_IN := -0.6
const HEAD_DEEP := -1.2
## Tolerance of positions, in metres.
const TOLERANCE := 0.01


## An initialized XR interface that offers passthrough (alpha blend). GXDKPassthrough calls these
## by name, so the script's versions are used.
class FakeXRInterface:
	extends XRInterfaceExtension

	var blend_mode : int = XRInterface.XR_ENV_BLEND_MODE_OPAQUE

	func _get_name() -> StringName:
		return &"GXDKTestHeadInWallXR"

	func _is_initialized() -> bool:
		return true

	@warning_ignore("native_method_override")
	func get_supported_environment_blend_modes() -> Array:
		return [XRInterface.XR_ENV_BLEND_MODE_OPAQUE, XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND]

	@warning_ignore("native_method_override")
	func set_environment_blend_mode(mode : XRInterface.EnvironmentBlendMode) -> bool:
		blend_mode = mode
		return true


var _failures: Array[String] = []
var _head: XRPositionalTracker
var _player: CharacterBody3D
var _origin: XROrigin3D
var _camera: XRCamera3D
var _handler: GXDKPhysicalMovementHandler
var _fade: GXDKEffectFade


func _ready() -> void:
	Bench.add_environment(self)
	# A current desktop camera: without XR, a current XRCamera3D has no projection to draw with.
	Bench.look_from(Bench.desktop_camera(self), Vector3(2, 2, 2), Vector3(0, 1, -0.5))
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(10, 0.1, 10), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, Vector3(0, 1.5, WALL_Z - 0.1), Vector3(4, 3, 0.2), Color(0.5, 0.4, 0.35))
	_head = XRPositionalTracker.new()
	_head.name = &"head"
	_head.type = XRServer.TRACKER_HEAD
	XRServer.add_tracker(_head)
	_set_head(0.0)
	await _test_fade()
	await _test_push_back()
	await _test_passthrough()
	await _test_arrow()
	XRServer.remove_tracker(_head)
	Bench.finish(get_tree(), "head_in_wall", _failures)


## Puts the head [param z] metres forward (towards the wall), at eye height, facing the wall.
func _set_head(z: float) -> void:
	_head.set_pose(&"default", Transform3D(Basis(), Vector3(0, EYE, z)), Vector3(), Vector3(),
		XRPose.XR_TRACKING_CONFIDENCE_HIGH)


## A new player at the origin with [param mode], settled with the head at the start.
func _new_player(mode: int) -> void:
	if _player:
		_player.queue_free()
		await Bench.physics_frames(get_tree(), 2)
	_set_head(0.0)
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	_handler = _player.get_node("XROrigin3D/GXDKPhysicalMovementHandler")
	_handler.player_head_collision_mode = mode
	add_child(_player)
	_origin = _player.get_node("XROrigin3D")
	_camera = _player.get_node("XROrigin3D/XRCamera3D")
	_fade = null
	for c in _camera.get_children(true):
		if c is GXDKEffectFade:
			_fade = c
	await Bench.physics_frames(get_tree(), 30)


## Moves the head to [param z] and lets it settle.
func _head_to(z: float) -> void:
	_set_head(z)
	await Bench.physics_frames(get_tree(), 10)
	await Bench.process_frames(get_tree(), 2)


func _describe(label: String) -> String:
	return "%s: camera z %.3f, body z %.3f, fade %.2f, arrow %s (%s)" % [label,
		_camera.global_position.z, _player.global_position.z, _fade.fade, _fade.arrow_direction,
		"shown" if _fade._arrow.visible else "hidden"]


# 1. Black fade with an arrow back.
func _test_fade() -> void:
	await _new_player(MODE.FADE)
	if not _fade:
		_failures.append("fade: no GXDKEffectFade on the camera")
		return
	if _fade.fade != 0.0:
		_failures.append("fade: faded at the start (%.2f)" % _fade.fade)
	for z in [HEAD_IN, HEAD_DEEP]:
		await _head_to(z)
		print(_describe("fade, head at %.1f" % z))
		if _fade.fade < 1.0:
			_failures.append("fade: head at %.1f, fade %.2f, not black" % [z, _fade.fade])
		if not _fade._arrow.visible or _fade.arrow_direction.normalized().dot(Vector3.BACK) < 0.9:
			_failures.append("fade: head at %.1f, the arrow does not point back: %s" % [z,
				_fade.arrow_direction])
		if absf(absf(_fade._arrow.rotation.z) - PI) > 0.05:
			_failures.append("fade: head at %.1f, the arrow is not turned down on the message (%.2f rad)"
				% [z, _fade._arrow.rotation.z])
		if _fade._screen_quad.material_override != _fade._screen_material:
			_failures.append("fade: not the black material")
	await _head_to(0.0)
	print(_describe("fade, head back"))
	if _fade.fade != 0.0 or _fade._arrow.visible:
		_failures.append("fade: still faded with the head back (%.2f)" % _fade.fade)


# 2. Pushed back: never inside the wall, never faded.
func _test_push_back() -> void:
	await _new_player(MODE.PUSH_BACK)
	var radius := _handler.player_head_collision_radius
	for z in [HEAD_IN, HEAD_DEEP, HEAD_IN]:
		await _head_to(z)
		print(_describe("push back, head at %.1f" % z))
		var cam := _camera.global_position
		if cam.z - radius < WALL_Z - TOLERANCE:
			_failures.append("push back: head at %.1f went %.3f m into the wall" % [z,
				WALL_Z - (cam.z - radius)])
		if _fade.fade != 0.0:
			_failures.append("push back: head at %.1f faded (%.2f)" % [z, _fade.fade])
		var neck := _origin.global_transform * _camera.transform * _handler.player_neck_offset
		var gap := Vector2(neck.x - _player.global_position.x, neck.z - _player.global_position.z)
		if gap.length() > TOLERANCE:
			_failures.append("push back: head at %.1f, the body is %.3f m from under the neck" % [z,
				gap.length()])
	# Back out the view keeps its push: the head is still clear of the wall.
	await _head_to(0.0)
	print(_describe("push back, head back"))
	if _fade.fade != 0.0:
		_failures.append("push back: faded with the head back")


# 3. Fade to the real world.
func _test_passthrough() -> void:
	await _new_player(MODE.FADE_TO_PASSTHROUGH)
	var viewport := get_viewport()
	await _head_to(HEAD_IN)
	print(_describe("passthrough without an interface") + ", transparent %s" % viewport.transparent_bg)
	if _fade.fade < 1.0 or _fade._screen_quad.material_override != _fade._screen_material \
			or viewport.transparent_bg:
		_failures.append("passthrough: without an interface it is not the black fade")
	await _head_to(0.0)

	var fake := FakeXRInterface.new()
	XRServer.add_interface(fake)
	XRServer.primary_interface = fake
	await _head_to(HEAD_IN)
	print(_describe("passthrough with a fake interface") + ", blend %d, transparent %s" % [
		fake.blend_mode, viewport.transparent_bg])
	if fake.blend_mode != XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND or not viewport.transparent_bg:
		_failures.append("passthrough: not turned on while faded (blend %d, transparent %s)" % [
			fake.blend_mode, viewport.transparent_bg])
	if _fade._screen_quad.material_override != _fade._passthrough_material:
		_failures.append("passthrough: the fade does not use the passthrough material")
	if not _fade._arrow.visible:
		_failures.append("passthrough: no arrow")
	await _head_to(0.0)
	print(_describe("passthrough, head back") + ", blend %d, transparent %s" % [fake.blend_mode,
		viewport.transparent_bg])
	if fake.blend_mode != XRInterface.XR_ENV_BLEND_MODE_OPAQUE or viewport.transparent_bg:
		_failures.append("passthrough: not turned off after the fade (blend %d, transparent %s)" % [
			fake.blend_mode, viewport.transparent_bg])

	# Already in passthrough (the game's choice): it stays on after the fade.
	GXDKPassthrough.set_enabled(fake, viewport, true)
	await _head_to(HEAD_IN)
	await _head_to(0.0)
	if fake.blend_mode != XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND or not viewport.transparent_bg:
		_failures.append("passthrough: the game's passthrough was turned off by the fade")
	GXDKPassthrough.set_enabled(fake, viewport, false)

	# Left in the tree faded: leaving it gives the state back.
	await _head_to(HEAD_IN)
	_player.queue_free()
	await Bench.physics_frames(get_tree(), 2)
	_player = null
	if viewport.transparent_bg:
		_failures.append("passthrough: still on after the player left the tree")
	XRServer.primary_interface = null
	XRServer.remove_interface(fake)


# 4. The arrow on its own, and turned off.
func _test_arrow() -> void:
	await _new_player(MODE.FADE)
	_fade.fade = 1.0
	_fade.message = "Test"
	var expected := {Vector3.FORWARD: 0.0, Vector3.RIGHT: -PI / 2.0, Vector3.LEFT: PI / 2.0}
	for dir: Vector3 in expected:
		# Away from the handler, which sets the arrow in the physics frame.
		_handler.set_physics_process(false)
		_fade.arrow_direction = dir
		await Bench.process_frames(get_tree(), 2)
		var angle := _fade._arrow.rotation.z
		print("arrow towards %s: %.3f rad" % [dir, angle])
		if absf(angle - expected[dir]) > 0.05:
			_failures.append("arrow: towards %s turned %.2f rad, not %.2f" % [dir, angle,
				expected[dir]])
	_fade.arrow_direction = Vector3.ZERO
	if _fade._arrow.visible:
		_failures.append("arrow: shown without a direction")
	_handler.set_physics_process(true)
	_fade.message = _handler.fade_message
	_handler.fade_show_arrow = false
	await _head_to(HEAD_IN)
	print(_describe("arrow turned off"))
	if _fade.fade < 1.0 or _fade._arrow.visible:
		_failures.append("arrow: with fade_show_arrow off, fade %.2f and arrow %s" % [_fade.fade,
			_fade._arrow.visible])
	await _head_to(0.0)
