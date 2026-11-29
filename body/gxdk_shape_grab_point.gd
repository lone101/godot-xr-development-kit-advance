#-------------------------------------------------------------------------------
# gxdk_shape_grab_point.gd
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

@tool
class_name GXDKShapeGrabPoint
extends GXDKGrabPoint

## GXDK Shape Grab Point
##
## [GXDKGrabPoint] that fits the hand to the object's shape (snap, DEC-206).
##
## A GXDK [GXDKGrabPoint] always puts the palm at its transform: a single turn, whatever the hand
## and wherever it comes from. This one computes, as each hand comes near, where and how the palm
## rests on a simple shape centred on the node (box, cylinder on its Y or sphere): on the face
## closest to the palm, [member clearance] away, with the fingers wrapping the narrow side (the
## index along the long side) and the turn the hand came with. When grabbing, GXDK takes the hand
## there (target override) and the object stays stuck to the hand in that pose; the fingers wrap
## it ([GXDKControllerFingersModifier3D]) and stop when touching it
## ([member GXDKArmsModifier3D.fingers_touch]).
##
## It works for both hands ([code]left_hand[/code] / [code]right_hand[/code]) and is seen and
## tuned in the editor (the body's [CollisionShape3D], which must match, gives the shape's gizmo).
## It needs the hand to be a [GXDKAvatarCollisionHand]; otherwise it behaves like a plain
## [GXDKGrabPoint].


#region Enums
## Shape the palm rests on.
enum GrabShape { BOX, CYLINDER, SPHERE }
#endregion


#region Export variables
## Shape the palm rests on, centred on this node.
@export var grab_shape: GrabShape = GrabShape.BOX
## Total size: box = width, height and depth; cylinder = diameter (x) and height (y); sphere =
## diameter (x).
@export var size := Vector3(0.1, 0.1, 0.1)
## Faces it can be grabbed by. On the cylinder, ±Y are the caps and any of X or Z the side.
@export_flags("+X", "-X", "+Y", "-Y", "+Z", "-Z") var faces := 63
## From the palm's centre to the surface (m).
@export var clearance := 0.015
## The palm does not get closer than this to the face's edges (m).
@export var edge_margin := 0.03
## How far the fingers can sink beyond the shape (m): on soft objects (plush toys, towels) the
## collision box is bigger than what is seen and the fingers stayed in the air.
@export var finger_sink := 0.0
#endregion


#region Public functions
## Pose (global) where [GXDKPickup] puts its node so the palm of the hand at
## [param hand_position] rests on the shape.
func get_hand_transform(hand_position: Vector3) -> Transform3D:
	if Engine.is_editor_hint():
		return global_transform
	var pickup := _pickup_at(hand_position)
	var hand := pickup.get_xr_collision_hand() as GXDKAvatarCollisionHand if pickup else null
	if hand == null:
		return global_transform
	var frame := hand.get_palm_frame()
	if frame.basis == Basis():
		return global_transform
	var palm_g := hand.global_transform * frame
	var support := get_support(global_transform.affine_inverse() * palm_g.origin,
		global_basis.inverse() * palm_g.basis.z * (1.0 if hand.hand == 1 else -1.0))
	if support.is_empty():
		return global_transform
	var b := global_basis.orthonormalized()
	var h := hand.get_palm_pose_on(global_transform * (support[0] as Vector3),
		b * (support[1] as Vector3), b * (support[2] as Vector3), clearance)
	if h == Transform3D():
		return global_transform
	# GXDKPickup stores the hand relative to its own node: from the hand to where the pickup goes.
	var target := hand.get_tracked_transform()
	return h * target.affine_inverse() * pickup.global_transform


## Palm rest in this node's space for a palm at [param palm] facing [param facing]: [centre on
## the surface, outward normal, index axis (zero = the hand's)], or empty if no face is valid.
func get_support(palm: Vector3, facing: Vector3) -> Array:
	var best := []
	var score := INF
	for c in _candidates(palm):
		var n: Vector3 = c[1]
		# What counts is how far the palm ends up; when equal, the face it already faces.
		var d := palm.distance_to((c[0] as Vector3) + n * clearance) + 0.04 * (1.0 + facing.dot(n))
		if d < score:
			score = d
			best = c
	return best
#endregion


#region Private functions
func _candidates(q: Vector3) -> Array:
	var r := []
	var e := size * 0.5
	match grab_shape:
		GrabShape.SPHERE:
			var n := q.normalized() if q.length_squared() > 1e-8 else Vector3.UP
			r.append([n * e.x, n, Vector3.ZERO])
		GrabShape.CYLINDER:
			if faces & 0b110011:
				var radial := Vector3(q.x, 0.0, q.z)
				radial = radial.normalized() if radial.length_squared() > 1e-8 else Vector3.BACK
				var y := clampf(q.y, -maxf(e.y - edge_margin, 0.0), maxf(e.y - edge_margin, 0.0))
				r.append([radial * e.x + Vector3(0.0, y, 0.0), radial, Vector3.UP])
			for s in [1.0, -1.0]:
				if faces & (4 if s > 0.0 else 8):
					r.append([Vector3(0.0, s * e.y, 0.0), Vector3(0.0, s, 0.0), Vector3.ZERO])
		_:
			for a in 3:
				for s in [1.0, -1.0]:
					if not faces & (1 << (a * 2 + (0 if s > 0.0 else 1))):
						continue
					var n := Vector3.ZERO
					n[a] = s
					var center := q.clamp(-e, e)
					for o in 3:
						if o != a:
							center[o] = clampf(q[o], -maxf(e[o] - edge_margin, 0.0),
								maxf(e[o] - edge_margin, 0.0))
					center[a] = s * e[a]
					# The index along the face's longest side: the fingers wrap the narrow
					# side.
					var b := (a + 1) % 3
					var c := (a + 2) % 3
					var axis := Vector3.ZERO
					if maxf(e[b], e[c]) > 1.25 * minf(e[b], e[c]):
						axis[b if e[b] > e[c] else c] = 1.0
					r.append([center, n, axis])
	return r


# GXDKPickup passes its own position: it is the pickup of the hand that asks.
static func _pickup_at(pos: Vector3) -> GXDKPickup:
	for p: GXDKPickup in GXDKPickup._pickup_handlers:
		if is_instance_valid(p) and p.is_inside_tree() and p.global_position.is_equal_approx(pos):
			return p
	return null
#endregion
