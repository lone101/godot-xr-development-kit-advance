#-------------------------------------------------------------------------------
# test_grab_pose_simulator.gd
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

## Headless test of a grab pose made with the solver ([GXDKFingerPoseSolver], the one of the
## "GXDK Grab Pose" tool) when grabbing with [GXDKDesktopSimulator] and the GXDK player: a box with
## a [GXDKGrabPoint] for the right hand, placed and with the fingers closed on its front face, is
## grabbed with [kbd]G[/kbd].[br]
## It fails if it is not grabbed; if the hand does not apply the point's poses
## ([method GXDKCollisionHand.get_current_finger_poses]); if the finger tips of the hand's
## skeleton, in the frame of its metacarpal, end up more than 2 mm from where the solver says in
## the point's frame; if the hand's metacarpal (where [GXDKPickup] goes) ends up more than 1 cm
## from the point; or if after releasing the hand keeps those poses.
## Usage: [code]res://tests/test_grab_pose_simulator.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn"
const TABLE := Vector3(0.15, 0.75, -0.55)
const BOX := Vector3(0.06, 0.22, 0.06)
const TIPS: Array[String] = ["ThumbTip", "IndexTip", "MiddleTip", "RingTip", "LittleTip"]
const TOLERANCE := 0.002
const PLACE_TOLERANCE := 0.01

var _sim: GXDKDesktopSimulator
var _hand: GXDKCollisionHand
var _box: RigidBody3D
var _point: GXDKGrabPoint
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(0.6, 0.75, 0.4),
		Color(0.55, 0.42, 0.3))
	_box = _make_box()
	add_child(_box)
	_box.global_position = TABLE + Vector3(0, BOX.y * 0.5, 0)
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	_hand = player.get_node("XROrigin3D/RightCollisionHand") as GXDKCollisionHand
	var pickup := GXDKPickup.new()
	pickup.name = "GXDKPickup"
	pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_hand.add_child(pickup)
	add_child(player)
	await _physics(10)
	_make_grab_point()
	await _grab()
	await _release()
	Bench.finish(get_tree(), "grab_pose_simulator", _failures)


func _make_box() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Box"
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.3
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = BOX
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(BOX, Color(0.3, 0.5, 0.8)))
	body.add_child(GXDKRigidBodyBehaviour.new())
	return body


## Grab point of the right hand on the front face of the box, as the tool would leave it: palm
## placed and fingers closed.
func _make_grab_point() -> void:
	var surface := GXDKGrabSurface.from_body(_box)
	var solver := GXDKFingerPoseSolver.create(1)
	var center := _box.global_position
	var hit := surface.intersect_ray(center + Vector3(0, 0, 1), center - Vector3(0, 0, 1))
	var xform := solver.place_on_surface(surface, hit["position"], hit["normal"], Basis())
	_point = GXDKGrabPoint.new()
	_point.name = "GrabPoint"
	_point.left_hand = false
	_point.finger_poses = solver.solve(surface, xform)
	_box.add_child(_point)
	_point.global_transform = xform


func _grab() -> void:
	# The controller, where the hand fits on the grab point (GXDKPickup goes on the hand's
	# metacarpal); it approaches slowly. If the controller went into the box, the physical hand
	# would stay outside and GXDKPickup would keep that difference when grabbing.
	var pickup := _hand.get_node("GXDKPickup") as Node3D
	var near := _point.global_transform * pickup.transform.affine_inverse()
	var far := Transform3D(near.basis, near.origin + Vector3(0, 0, 0.2))
	_sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT, far)
	await _physics(20)
	for i in 20:
		_sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT,
			far.interpolate_with(near, (i + 1) / 20.0))
		await _physics(1)
	await _physics(10)
	_press_key(KEY_G)
	await _physics(40)
	var by := GXDKPickup.picked_up_by(_box)
	print("grabbed with G: %s" % (by != null))
	if by == null:
		_failures.append("the box is not grabbed with G")
		return
	if _hand.get_current_finger_poses() != _point.finger_poses:
		_failures.append("the hand does not apply the GXDKGrabPoint poses")
	await _physics(5)
	# Finger pose: tips in the frame of the hand skeleton's metacarpal (where GXDKPickup puts the
	# hand), against the solver's in the grab point's frame.
	var skel := _hand.get("_hand_skeleton") as Skeleton3D
	var orient := Basis.from_euler(Vector3(0.5 * PI, PI, 0.5 * PI))
	var mm := skel.get_bone_global_pose(skel.find_bone("RightMiddleMetacarpal"))
	var frame := skel.global_transform * mm * Transform3D(orient, Vector3())
	var solver := GXDKFingerPoseSolver.create(1)
	var to_point := _point.global_transform.affine_inverse()
	var worst := 0.0
	for tip in TIPS:
		var got := frame.affine_inverse() * (skel.global_transform
			* skel.get_bone_global_pose(skel.find_bone("Right" + tip)).origin)
		var want := to_point * solver.get_bone_position(tip, _point.global_transform,
			_point.finger_poses)
		worst = maxf(worst, want.distance_to(got))
	print("tips relative to the metacarpal: at most %.1f mm from the solver" % (worst * 1000.0))
	if worst > TOLERANCE:
		_failures.append("a tip ends up %.1f mm from the solved pose" % (worst * 1000.0))
	# The hand, on the grab point relative to the box.
	var off := frame.origin.distance_to(_point.global_position)
	print("hand metacarpal %.1f mm from the GXDKGrabPoint" % (off * 1000.0))
	if off > PLACE_TOLERANCE:
		_failures.append("the hand ends up %.1f mm from the grab point" % (off * 1000.0))


func _release() -> void:
	_press_key(KEY_G)
	await _physics(15)
	if GXDKPickup.picked_up_by(_box) != null:
		_failures.append("the box is not released with G")
	if _point.finger_poses and _hand.get_current_finger_poses() == _point.finger_poses:
		_failures.append("after releasing, the hand keeps the point's poses")


func _press_key(key: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = pressed
		Input.parse_input_event(e)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
