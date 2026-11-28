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
## [GXDKGrabPoint] que encaja la mano en la forma del objeto (snap, DEC-206).
##
## Un [GXDKGrabPoint] de GXDK pone la palma siempre en su transform: un solo giro, sea cual sea
## la mano y por donde llegue. Este calcula, al acercarse cada mano, dónde y cómo se apoya la
## palma sobre una forma sencilla centrada en el nodo (caja, cilindro sobre su Y o esfera): en la
## cara más cercana a la palma, separada [member clearance], con los dedos rodeando lo estrecho
## (el índice a lo largo de lo largo) y el giro de la mano que venía. Al coger, GXDK lleva la mano
## ahí (target override) y el objeto queda pegado a la mano en esa pose; los dedos lo rodean
## ([GXDKControllerFingersModifier3D]) y se paran al tocarlo
## ([member GXDKArmsModifier3D.fingers_touch]).
##
## Vale para las dos manos ([code]left_hand[/code] / [code]right_hand[/code]) y se ve y se ajusta
## en el editor (el gizmo de la forma lo da la [CollisionShape3D] del cuerpo, que debe
## coincidir). Necesita que la mano sea [GXDKAvatarCollisionHand]; si no, se comporta como un
## [GXDKGrabPoint] normal.


#region Enums
## Forma sobre la que se apoya la palma.
enum GrabShape { BOX, CYLINDER, SPHERE }
#endregion


#region Export variables
## Forma sobre la que se apoya la palma, centrada en este nodo.
@export var grab_shape: GrabShape = GrabShape.BOX
## Tamaño total: caja = ancho, alto y fondo; cilindro = diámetro (x) y alto (y); esfera =
## diámetro (x).
@export var size := Vector3(0.1, 0.1, 0.1)
## Caras por las que se puede coger. En el cilindro, ±Y son las tapas y cualquiera de X o Z el
## costado.
@export_flags("+X", "-X", "+Y", "-Y", "+Z", "-Z") var faces := 63
## Del centro de la palma a la superficie (m).
@export var clearance := 0.015
## La palma no se acerca más que esto a los bordes de la cara (m).
@export var edge_margin := 0.03
## Cuánto pueden hundirse los dedos más allá de la forma (m): en los objetos blandos (peluches,
## toallas) la caja de colisión es más grande que lo que se ve y los dedos se quedaban en el aire.
@export var finger_sink := 0.0
#endregion


#region Public functions
## Pose (global) en la que [GXDKPickup] pone su nodo para que la palma de la mano que está en
## [param hand_position] quede sobre la forma.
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
	# GXDKPickup guarda la mano respecto a su propio nodo: de la mano a donde va el pickup.
	var target := hand.get_tracked_transform()
	return h * target.affine_inverse() * pickup.global_transform


## Apoyo de la palma en el espacio de este nodo para una palma en [param palm] que mira hacia
## [param facing]: [centro en la superficie, normal hacia fuera, eje del índice (cero = el de la
## mano)], o vacío si ninguna cara vale.
func get_support(palm: Vector3, facing: Vector3) -> Array:
	var best := []
	var score := INF
	for c in _candidates(palm):
		var n: Vector3 = c[1]
		# Lo que cuenta es lo lejos que queda la palma; a igualdad, la cara a la que ya mira.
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
					# El índice a lo largo de lo más largo de la cara: los dedos rodean lo
					# estrecho.
					var b := (a + 1) % 3
					var c := (a + 2) % 3
					var axis := Vector3.ZERO
					if maxf(e[b], e[c]) > 1.25 * minf(e[b], e[c]):
						axis[b if e[b] > e[c] else c] = 1.0
					r.append([center, n, axis])
	return r


# GXDKPickup pasa su propia posición: es el pickup de la mano que pregunta.
static func _pickup_at(pos: Vector3) -> GXDKPickup:
	for p: GXDKPickup in GXDKPickup._pickup_handlers:
		if is_instance_valid(p) and p.is_inside_tree() and p.global_position.is_equal_approx(pos):
			return p
	return null
#endregion
