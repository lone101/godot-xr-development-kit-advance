#-------------------------------------------------------------------------------
# test_avatar_modes.gd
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

## Headless test of [GXDKPlayerAvatar] with the sample mannequin (from the game's
## [code]poc/cuerpo_xr[/code]): it sets up the player in each mode, takes the head to four poses
## (standing, crouched, head turned, walking) with the controllers in front of the chest and checks
## that there is a model when there should be, that the avatar's palm lands on the physical hand's
## and, in full body, that the model's head follows the camera.
## Usage: [code]res://tests/test_avatar_modes.tscn -- [mode 0|1|2|-1 all] [folder][/code]
## (with a folder and without [code]--headless[/code] it saves screenshots from outside and from the
## eyes).

const Bench := preload("res://tests/gxdk_test_bench.gd")
const POSES := [
	["standing", Vector3(0, 1.6, 0), 0.0, -15.0],
	["crouched", Vector3(0, 1.05, 0), 0.0, -25.0],
	["head_turned", Vector3(0, 1.6, 0), 60.0, -10.0],
	["walking", Vector3(0, 1.6, -0.6), 0.0, -10.0],
]
## Maximum distance between the avatar's palm and the physical hand's.
const MAX_PALM_GAP := 0.05
## Maximum distance between the model's head and the camera in full body.
const MAX_HEAD_GAP := 0.25

var _failures: Array[String] = []
var _folder := ""
var _camera: GXDKFreeCamera
var _player: Node3D
var _avatar: GXDKPlayerAvatar
var _xr_camera: XRCamera3D
var _origin: XROrigin3D
var _hands: Array[Node3D] = []
var _trackers: Array[XRControllerTracker] = []


func _ready() -> void:
	var only := Bench.arg_int(0, -1)
	_folder = Bench.arg_str(1, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.1, 0), Vector3(20, 0.2, 20), Color(0.4, 0.4, 0.42))
	_camera = Bench.desktop_camera(self)
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	for mode in 3:
		if only < 0 or only == mode:
			await _test_mode(mode)
	Bench.finish(get_tree(), "avatar_modes", _failures)


func _test_mode(mode: int) -> void:
	_player = Bench.make_player(mode)
	add_child(_player)
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar")
	_origin = _player.get_node("XROrigin3D")
	_xr_camera = _player.get_node("XROrigin3D/XRCamera3D")
	_hands = [_player.get_node("XROrigin3D/LeftCollisionHand"),
		_player.get_node("XROrigin3D/RightCollisionHand")]
	var mode_name: String = Bench.MODE_NAMES[mode]
	for p: Array in POSES:
		await _pose(p[1], p[2], p[3])
		await _check(mode, mode_name, p[0])
		await _capture("m%d_%s" % [mode, p[0]])
	_player.queue_free()
	await get_tree().physics_frame


func _check(mode: int, mode_name: String, pose_name: String) -> void:
	var where := "%s/%s" % [mode_name, pose_name]
	if mode == 0:
		if _avatar.get_model() != null:
			_failures.append("%s: there is a model in GXDK_HANDS" % where)
		return
	if _avatar.get_model() == null or _avatar.get_skeleton() == null:
		_failures.append("%s: no model or no skeleton" % where)
		return
	for side in 2:
		var frame: Variant = _avatar.get_hand_frame(side)
		if frame == null:
			_failures.append("%s: no hand frame %d" % [where, side])
			continue
		var gap := (frame as Transform3D).origin.distance_to(Bench.palm(_hands[side]).origin)
		print("%s hand %d: avatar palm %.3f m from the physical one" % [where, side, gap])
		if gap > MAX_PALM_GAP:
			_failures.append("%s: palm %d at %.3f m" % [where, side, gap])
	if mode == 2:
		var skel := _avatar.get_skeleton()
		var head := GXDKBoneProfile.detect(skel).get("head", -1) as int
		if head < 0:
			_failures.append("%s: no head bone" % where)
			return
		var poses: Dictionary = await Bench.read_bones(get_tree(), skel, [head])
		var pos: Vector3 = poses[head]
		var gap := pos.distance_to(_xr_camera.global_position)
		print("%s head %.3f m from the camera" % [where, gap])
		if gap > MAX_HEAD_GAP:
			_failures.append("%s: head %.3f m from the camera" % [where, gap])


func _pose(head: Vector3, yaw: float, pitch: float) -> void:
	# In world coordinates: without a headset the GXDK body sinks a few centimetres.
	var start := _xr_camera.global_position
	var rot := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0))
	for i in 70:
		var t := minf(float(i + 1) / 40.0, 1.0)
		_xr_camera.global_transform = Transform3D(rot, start.lerp(head, t))
		_place_controllers()
		await get_tree().physics_frame


## Controllers in front of the chest, palm inwards and tip forwards.
func _place_controllers() -> void:
	var cam := _xr_camera.global_transform
	var turn := Basis(Vector3.UP, cam.basis.get_euler().y)
	var offsets := [Vector3(-0.22, -0.4, -0.35), Vector3(0.24, -0.35, -0.42)]
	for side in 2:
		var b := turn * Basis.from_euler(Vector3(deg_to_rad(-20.0), 0.0, 0.0))
		Bench.set_grip_pose(_trackers[side], _origin,
			Transform3D(b, cam.origin + turn * (offsets[side] as Vector3)))


func _capture(file_name: String) -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var c := _xr_camera.global_position
	var feet := Vector3(c.x, 0.0, c.z)
	_camera.fov = 50.0
	Bench.look_from(_camera, feet + Vector3(1.3, 1.3, -1.9), feet + Vector3(0, 0.85, 0))
	await Bench.capture(get_tree(), _folder, file_name + "_outside")
	_camera.fov = 90.0
	_camera.global_transform = _xr_camera.global_transform
	await Bench.capture(get_tree(), _folder, file_name + "_eyes")
