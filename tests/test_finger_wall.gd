#-------------------------------------------------------------------------------
# test_finger_wall.gd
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

## Headless test of the collision of the visible hand (from the game's
## [code]poc/colision_manos/prueba_dedos_avatar[/code]): it pushes the right controller 40 cm
## beyond the face of a wall in three postures (fingers to the wall, palm to the wall and edge) and
## measures the physical hand and the deepest point of the avatar's fingers (tip included), without
## and with the avatar's shapes ([member GXDKArmsModifier3D.avatar_shapes]). With them, no finger
## can go in more than [constant MAX_FINGER_DEPTH].
## Usage: [code]res://tests/test_finger_wall.tscn -- [mode 1|2] [box|mesh|mesh2][/code]
## ([code]mesh[/code]: the wall as a one-sided [ConcavePolygonShape3D]; [code]mesh2[/code], the
## same with [member ConcavePolygonShape3D.backface_collision]).

const Bench := preload("res://tests/gxdk_test_bench.gd")
## z of the wall's face (the wall goes towards -z).
const WALL_FACE := -0.5
## The most an avatar finger can go into the wall with the avatar's shapes.
const MAX_FINGER_DEPTH := 0.02
const STEPS := 50

var _failures: Array[String] = []
var _tracker: XRControllerTracker


func _ready() -> void:
	var mode := Bench.arg_int(0, 1)
	var wall_type := Bench.arg_str(1, "box")
	var player := Bench.make_player(mode)
	add_child(player)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6))
	_add_wall(Vector3(0, 1.2, WALL_FACE - 0.1), Vector3(4, 2.4, 0.2), wall_type)
	_tracker = Bench.add_controller_tracker(1)
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	var hand := player.get_node("XROrigin3D/RightCollisionHand") as Node3D
	await _hold(30, Transform3D(Basis(), Vector3(0.2, 1.1, -0.1)))
	var skel := avatar.get_skeleton()
	if skel == null:
		Bench.finish(get_tree(), "finger_wall", ["no skeleton in mode %d" % mode])
		return
	var mod := skel.get_node("GXDKArmsModifier3D") as GXDKArmsModifier3D
	var chains := _finger_chains(skel)
	print("%s wall=%s hands_scale=%.2f" % [Bench.MODE_NAMES[mode], wall_type,
		avatar.get_hands_scale()])
	var postures := {
		"fingers to the wall": Basis(),
		"palm to the wall": Basis(Vector3.RIGHT, -PI / 2.0),
		"edge": Basis(Vector3.FORWARD, PI / 2.0),
	}
	for shapes in [false, true]:
		mod.avatar_shapes = shapes
		for posture: String in postures:
			var b: Basis = postures[posture]
			await _hold(30, Transform3D(b, Vector3(0.2, 1.1, -0.1)))
			for i in STEPS + 20:
				var z := lerpf(-0.1, WALL_FACE - 0.4, minf(float(i) / STEPS, 1.0))
				await _hold(1, Transform3D(b, Vector3(0.2, 1.1, z)))
			var worst: Array = await _deepest_finger(skel, mod.tip_length, chains)
			print("avatar_shapes=%s %-19s hand %.3f m past the face | fingers %.3f m (%s)" % [
				shapes, posture, WALL_FACE - hand.global_position.z, worst[0], worst[1]])
			if shapes and worst[0] > MAX_FINGER_DEPTH:
				_failures.append("%s: %s goes in %.3f m" % [posture, worst[1], worst[0]])
	Bench.finish(get_tree(), "finger_wall", _failures)


func _hold(frames: int, pose: Transform3D) -> void:
	for i in frames:
		_tracker.set_pose(&"grip", pose, Vector3(), Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		await get_tree().physics_frame


## Per finger, the bones from the base to the tip of the right hand.
func _finger_chains(skel: Skeleton3D) -> Array:
	var bones := GXDKBoneProfile.detect(skel)
	var out := []
	for finger: String in GXDKBoneProfile.FINGERS:
		var chain := []
		for k in range(1, 4):
			if bones.has("%s_r%d" % [finger, k]):
				chain.append(bones["%s_r%d" % [finger, k]])
		if chain.size() >= 2:
			out.append(chain)
	return out


## [how far the deepest point of the fingers goes into the wall (positive = inside), bone]. The tip
## is extended from the last bone as [GXDKArmsModifier3D] does.
func _deepest_finger(skel: Skeleton3D, tip_length: float, chains: Array) -> Array:
	var bones := []
	for c: Array in chains:
		bones.append_array(c.slice(c.size() - 2))
	var pos: Dictionary = await Bench.read_bones(get_tree(), skel, bones)
	var out := [-INF, ""]
	for c: Array in chains:
		var a: Vector3 = pos[c[c.size() - 2]]
		var b: Vector3 = pos[c[c.size() - 1]]
		for p: Vector3 in [b, b + (b - a) * tip_length]:
			if WALL_FACE - p.z > out[0]:
				out = [WALL_FACE - p.z, skel.get_bone_name(c[c.size() - 1])]
	return out


func _add_wall(pos: Vector3, size: Vector3, wall_type: String) -> void:
	if wall_type == "box":
		Bench.add_box(self, pos, size)
		return
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var shape := mesh.create_trimesh_shape() as ConcavePolygonShape3D
	shape.backface_collision = wall_type == "mesh2"
	cs.shape = shape
	body.add_child(cs)
	body.position = pos
	add_child(body)
