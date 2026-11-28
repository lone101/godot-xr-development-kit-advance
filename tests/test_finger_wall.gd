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

## Prueba sin casco de la colisión de la mano que se ve (de
## [code]poc/colision_manos/prueba_dedos_avatar[/code] del juego): empuja el mando derecho 40 cm
## más allá de la cara de un muro en tres posturas (dedos al muro, palma al muro y canto) y mide
## la mano física y el punto más metido de los dedos del avatar (punta incluida), sin y con las
## formas del avatar ([member GXDKArmsModifier3D.avatar_shapes]). Con ellas, ningún dedo puede
## entrar más de [constant MAX_FINGER_DEPTH].
## Uso: [code]res://tests/test_finger_wall.tscn -- [modo 1|2] [caja|malla|malla2][/code]
## ([code]malla[/code]: muro como [ConcavePolygonShape3D] de una cara; [code]malla2[/code], la misma
## con [member ConcavePolygonShape3D.backface_collision]).

const Bench := preload("res://tests/gxdk_test_bench.gd")
## z de la cara del muro (el muro va hacia -z).
const WALL_FACE := -0.5
## Lo más que puede entrar un dedo del avatar en el muro con las formas del avatar.
const MAX_FINGER_DEPTH := 0.02
const STEPS := 50

var _failures: Array[String] = []
var _tracker: XRControllerTracker


func _ready() -> void:
	var mode := Bench.arg_int(0, 1)
	var wall_type := Bench.arg_str(1, "caja")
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
		Bench.finish(get_tree(), "finger_wall", ["sin esqueleto en el modo %d" % mode])
		return
	var mod := skel.get_node("GXDKArmsModifier3D") as GXDKArmsModifier3D
	var chains := _finger_chains(skel)
	print("%s muro=%s escala_manos=%.2f" % [Bench.MODE_NAMES[mode], wall_type,
		avatar.get_hands_scale()])
	var postures := {
		"dedos al muro": Basis(),
		"palma al muro": Basis(Vector3.RIGHT, -PI / 2.0),
		"canto": Basis(Vector3.FORWARD, PI / 2.0),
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
			print("formas_avatar=%s %-14s mano %.3f m tras la cara | dedos %.3f m (%s)" % [
				shapes, posture, WALL_FACE - hand.global_position.z, worst[0], worst[1]])
			if shapes and worst[0] > MAX_FINGER_DEPTH:
				_failures.append("%s: %s entra %.3f m" % [posture, worst[1], worst[0]])
	Bench.finish(get_tree(), "finger_wall", _failures)


func _hold(frames: int, pose: Transform3D) -> void:
	for i in frames:
		_tracker.set_pose(&"grip", pose, Vector3(), Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		await get_tree().physics_frame


## Por dedo, los huesos de la base a la punta de la mano derecha.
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


## [lo que entra en el muro el punto más metido de los dedos (positivo = dentro), hueso]. La punta
## se alarga desde el último hueso como hace [GXDKArmsModifier3D].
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
	if wall_type == "caja":
		Bench.add_box(self, pos, size)
		return
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var shape := mesh.create_trimesh_shape() as ConcavePolygonShape3D
	shape.backface_collision = wall_type == "malla2"
	cs.shape = shape
	body.add_child(cs)
	body.position = pos
	add_child(body)
