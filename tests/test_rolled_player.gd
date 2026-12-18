#-------------------------------------------------------------------------------
# test_rolled_player.gd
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

## Headless test of a player rolled around the gaze or upside down (zero g, fork issue #94,
## P50): the whole [CharacterBody3D] is turned 90° and 180° around the gaze, with
## [GXDKLocomotionHandler] off and no gravity, as a game does in free flight. In each roll it
## checks, in the body's frame, that the [code]IK_ARMS[/code] shoulders of [GXDKPlayerAvatar]
## stay under the head where they were upright, that the shoulder line is level with the body,
## that the avatar's palms reach the physical hands, and that [GXDKInventoryView] keeps the
## player's up (its panel not tilted) and the pose it had upright.
## Usage: [code]res://tests/test_rolled_player.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const INVENTORY_SCENE := "res://addons/gxdk_advance/components/inventory/gxdk_body_inventory.tscn"
## Rolls around the gaze, in degrees (0 is the upright reference).
const ROLLS := [0.0, 90.0, 180.0]
## Eyes above the XROrigin3D.
const EYES := Vector3(0.0, 1.6, 0.0)
## Controllers relative to the eyes, in the body's frame.
const HANDS := [Vector3(-0.22, -0.4, -0.35), Vector3(0.24, -0.35, -0.42)]
## Where the body floats (nothing to stand on).
const START := Vector3(0.0, 3.0, 0.0)
## Most the shoulders (or the panel) may move from the upright pose, in the body's frame.
const MAX_SHIFT := 0.02
## Most the shoulder line or the panel's X may lean along the player's up (cosine).
const MAX_TILT := 0.05
## Maximum distance between the avatar's palm and the physical hand's.
const MAX_PALM_GAP := 0.05

var _failures: Array[String] = []
var _player: CharacterBody3D
var _origin: XROrigin3D
var _camera: XRCamera3D
var _avatar: GXDKPlayerAvatar
var _view: GXDKInventoryView
var _hands: Array[Node3D] = []
var _trackers: Array[XRControllerTracker] = []
var _shoulder_bones: Array[int] = []
# Upright reference in the body's frame: shoulders' middle from the eyes, and the panel.
var _shoulders_upright := Vector3.INF
var _panel_upright := Transform3D()


func _ready() -> void:
	Bench.add_environment(self)
	# Zero g: nothing pulls the body, as in free flight.
	PhysicsServer3D.area_set_param(get_world_3d().space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	_player = Bench.make_player(1) as CharacterBody3D
	# The game turns GXDKLocomotionHandler off while flying: nothing re-uprights the body.
	_player.get_node("GXDKLocomotionHandler").process_mode = Node.PROCESS_MODE_DISABLED
	_origin = _player.get_node("XROrigin3D")
	_camera = _origin.get_node("XRCamera3D")
	_avatar = _origin.get_node("GXDKPlayerAvatar")
	_hands = [_origin.get_node("LeftCollisionHand"), _origin.get_node("RightCollisionHand")]
	var body := (load(INVENTORY_SCENE) as PackedScene).instantiate() as GXDKBodyInventory
	_origin.add_child(body)
	_view = body.view
	add_child(_player)
	_player.global_position = START
	await _settle(60)
	var skel := _avatar.get_skeleton()
	if skel == null:
		Bench.finish(get_tree(), "rolled_player", ["IK_ARMS: no model or no skeleton"])
		return
	var bones := GXDKBoneProfile.detect(skel)
	_shoulder_bones = [bones.get("upper_arm_l", -1), bones.get("upper_arm_r", -1)]
	if _shoulder_bones.has(-1):
		Bench.finish(get_tree(), "rolled_player", ["IK_ARMS: no upper arm bones"])
		return
	_view.open(body, [] as Array[StringName], _hands[1] as GXDKCollisionHand)
	var upright := _player.global_transform
	for roll: float in ROLLS:
		# Around the gaze, through the eyes.
		var pivot := _camera.global_position
		var r := Basis(-_camera.global_basis.z, deg_to_rad(roll))
		_player.global_transform = Transform3D(r * upright.basis, pivot + r * (upright.origin - pivot))
		await _settle(90)
		await _check(roll)
	_view.close()
	Bench.finish(get_tree(), "rolled_player", _failures)


func _check(roll: float) -> void:
	var where := "roll %d°" % roundi(roll)
	var frame := _player.global_transform.orthonormalized()
	var up := frame.basis.y
	var eyes := _camera.global_position
	var poses: Dictionary = await Bench.read_bones(get_tree(), _avatar.get_skeleton(),
		_shoulder_bones)
	var left: Vector3 = poses[_shoulder_bones[0]]
	var right: Vector3 = poses[_shoulder_bones[1]]
	var middle := frame.basis.inverse() * ((left + right) * 0.5 - eyes)
	var tilt := absf((right - left).normalized().dot(up))
	print("%s: shoulders' middle from the eyes %s (body frame), line along up %.3f"
		% [where, middle, tilt])
	if middle.y > -0.1:
		_failures.append("%s: the shoulders are not under the head (%s)" % [where, middle])
	if tilt > MAX_TILT:
		_failures.append("%s: the shoulder line leans %.3f along the body's up" % [where, tilt])
	if _shoulders_upright == Vector3.INF:
		_shoulders_upright = middle
	elif middle.distance_to(_shoulders_upright) > MAX_SHIFT:
		_failures.append("%s: the shoulders moved %.3f m from where they were upright"
			% [where, middle.distance_to(_shoulders_upright)])
	for side in 2:
		var hand_frame: Variant = _avatar.get_hand_frame(side)
		if hand_frame == null:
			_failures.append("%s: no hand frame %d" % [where, side])
			continue
		var gap := (hand_frame as Transform3D).origin.distance_to(Bench.palm(_hands[side]).origin)
		print("%s hand %d: avatar palm %.3f m from the physical one" % [where, side, gap])
		if gap > MAX_PALM_GAP:
			_failures.append("%s: palm %d at %.3f m" % [where, side, gap])
	# The inventory view: its up is the player's, and it sits where it did upright.
	var panel := frame.affine_inverse() * _view.global_transform.orthonormalized()
	var panel_tilt := absf(_view.global_basis.x.normalized().dot(up))
	var panel_up := _view.global_basis.y.normalized().dot(up)
	print("%s: view X along up %.3f, view Y on up %.3f" % [where, panel_tilt, panel_up])
	if not _view.is_open():
		_failures.append("%s: the inventory view is closed" % where)
	if panel_tilt > MAX_TILT or panel_up < 0.5:
		_failures.append("%s: the inventory view does not keep the player's up (X %.3f, Y %.3f)"
			% [where, panel_tilt, panel_up])
	if roll == 0.0:
		_panel_upright = panel
	else:
		var moved := panel.origin.distance_to(_panel_upright.origin)
		var turned := (panel.basis * _panel_upright.basis.inverse()).get_rotation_quaternion() \
			.get_angle()
		if moved > MAX_SHIFT or turned > 0.03:
			_failures.append("%s: the inventory view is %.3f m and %.3f rad off its upright pose"
				% [where, moved, turned])


# Eyes and controllers fixed in the XROrigin3D's space (the body's frame), for [param n] physics
# frames.
func _settle(n: int) -> void:
	await Bench.physics_frames(get_tree(), n, _hold_pose)


func _hold_pose() -> void:
	_camera.transform = Transform3D(Basis(), EYES)
	var eyes := _origin.global_transform * EYES
	var b := _origin.global_basis * Basis.from_euler(Vector3(deg_to_rad(-20.0), 0.0, 0.0))
	for side in 2:
		Bench.set_grip_pose(_trackers[side], _origin,
			Transform3D(b, eyes + _origin.global_basis * (HANDS[side] as Vector3)))
