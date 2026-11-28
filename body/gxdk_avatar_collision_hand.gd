#-------------------------------------------------------------------------------
# gxdk_avatar_collision_hand.gd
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
class_name GXDKAvatarCollisionHand
extends GXDKCollisionHand

## GXDK Avatar Collision Hand
##
## [GXDKCollisionHand] que puede ceder su aspecto a un avatar (brazos o cuerpo completo,
## DEC-108).
##
## Hereda la mano de GXDK sin tocar el núcleo: la física, la colisión, el agarre
## ([GXDKPickup]), el puntero y las señales de botones siguen siendo las de GXDK. Añade:[br]
## - [member external_representation]: oculta la malla de mano y la mano fantasma de GXDK porque
##   las dibuja otro modelo ([GXDKPlayerAvatar]). Al desactivarla vuelven los valores previos.[br]
## - [method get_palm_frame]: dónde cae la palma de la mano de GXDK en el espacio de esta mano,
##   para que la mano del avatar se ponga en el mismo sitio que las colisiones.[br]
## - [method get_live_palm_frame]: el mismo marco sacado de las articulaciones del seguimiento
##   de manos, si hay datos.[br]
## - [method get_finger_curl]: gatillo y agarre (0..1) para cerrar los dedos del avatar.[br]
## - [member forearm]: si lo tiene ([GXDKForearmCollision]), el objetivo de la mano se desplaza
##   lo que el antebrazo se haya quedado atrás al chocar, así el brazo del avatar no atraviesa
##   nada.[br]
## - [method set_avatar_shapes]: mientras manda el avatar, las falanges de GXDK (las de su mano
##   genérica) se apagan y la mano choca con la palma y los dedos del avatar, que pone
##   [GXDKArmsModifier3D] cada frame; así los dedos que se ven no entran en las paredes. La
##   palma de GXDK se queda: cae donde la del avatar y, como apenas cambia, mantiene la colisión
##   continua (sin ella, una mano a más de ~10 m/s atraviesa las mallas de una cara).[br]
## - [method get_hand_skeleton]: el esqueleto de la mano de GXDK (oculto pero vivo), del que el
##   avatar copia los dedos: seguimiento de manos, gatillo y agarre, y las poses de dedos de los
##   [GXDKGrabPoint] (DEC-204).[br]
## - [method attach_palm_to] / [method detach_palm]: deja la palma sobre un asa, pomo o tirador
##   mientras se agarra (target override de GXDK), para agarres propios que no pasan por
##   [GXDKPickup]. Quien mueve la pieza debe leer el mando con
##   [method get_tracked_transform], no la mano.[br]
## - [member hand_covered]: una pieza envuelve la mano (un guante, una carcasa, DEC-208). Se
##   oculta la malla de GXDK y el avatar encoge su mano dentro ([GXDKArmsModifier3D]); la
##   colisión y el agarre no cambian. [method is_holding] dice si la mano sujeta algo o está
##   encajada.[br]
## - [member forearm_guide]: una pieza rígida que lleva la mano y el antebrazo (un arma o una
##   herramienta montada en el brazo) da dónde va la muñeca y hacia dónde el antebrazo;
##   [GXDKArmsModifier3D] los pone ahí en vez de resolver el codo libre.[br]
## - [member forearm_thickness]: la pieza que envuelve el antebrazo pide estrecharlo para que no
##   asome.


#region Signals
## Emitido al pasar de la mano de GXDK a la del avatar o al revés.
signal representation_changed(external: bool)
#endregion


#region Export variables
## Si es true, otro modelo dibuja esta mano: se ocultan la malla y la mano fantasma de GXDK
## (la colisión y el agarre no cambian).
@export var external_representation := false:
	set(value):
		if value == external_representation:
			return
		external_representation = value
		_apply_representation()
		representation_changed.emit(value)

## Al coger algo por su superficie (sin [GXDKGrabPoint]), centro de la palma a esta distancia de
## la superficie (m): GXDK la deja unos milímetros dentro y la palma y los dedos se veían metidos
## en el objeto (DEC-204). Negativo = como lo deja GXDK.
@export var palm_clearance := 0.015

## Con mandos, los dedos de la mano de GXDK los pone [GXDKControllerFingersModifier3D] (toque
## del gatillo y del pulgar, y todos los dedos rodeando lo cogido) en vez de solo el gatillo y el
## agarre.
@export var controller_fingers := true
#endregion


#region Public variables
## Si es true, una pieza envuelve esta mano: se oculta su malla (la de GXDK o, con avatar, el
## avatar la encoge dentro de la pieza). La colisión y el agarre no cambian.
var hand_covered := false:
	set(value):
		if value == hand_covered:
			return
		hand_covered = value
		_apply_mesh()

## Guía del antebrazo del avatar mientras una pieza rígida lo lleva: devuelve un
## [Transform3D] en el mundo (origen en la muñeca, +Z hacia el codo a lo largo del antebrazo) o
## null para dejarlo libre. [code]Callable()[/code] = sin guía.
var forearm_guide := Callable()

## Grosor del antebrazo del avatar respecto al suyo (1 = sin tocar) mientras una pieza lo
## envuelve (una manga): [GXDKArmsModifier3D] lo estrecha alrededor de su eje para que la piel
## no atraviese la pieza. Lo pone la pieza; no cambia el largo ni la colisión.
var forearm_thickness := 1.0

## Antebrazo con colisión de esta mano; se asigna solo ([GXDKForearmCollision]).
var forearm: GXDKForearmCollision
#endregion


#region Private variables
# Valores de GXDK guardados mientras manda el avatar.
var _previous_mesh := true
var _mesh_hidden := false
var _previous_ghost := true
var _frame_cache := Transform3D()
var _frame_of: Skeleton3D
# Formas del avatar: [0] la palma (caja), el resto las falanges (cápsulas).
var _avatar_shapes: Array[CollisionShape3D] = []
#endregion


#region Public functions
## Modificador de dedos con mandos del esqueleto de la mano de GXDK (null si no hay).
func get_controller_fingers_modifier() -> GXDKControllerFingersModifier3D:
	if _ghost_skeleton == null:
		return null
	return _ghost_skeleton.get_node_or_null("GXDKControllerFingersModifier3D") \
		as GXDKControllerFingersModifier3D


## true si el [XRHandTracker] de esta mano trae la mano que el Meta Quest saca del mando
## (hand_tracking_controller_data_source): una pose fija alrededor del mando que no se entera
## del toque de los botones, con la palma en otro sitio y girada respecto a la del modo con
## mandos de GXDK. Esa mano se ignora y se usan los mandos, como en el PC: así el snap
## ([GXDKShapeGrabPoint], [method get_palm_pose_on]), la mano del avatar y los dedos con mandos
## ([GXDKControllerFingersModifier3D]) cuentan con la misma palma.
func is_controller_hand() -> bool:
	return _hand_tracker != null and _hand_tracker.has_tracking_data \
		and _hand_tracker.hand_tracking_source == XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER


func get_is_hand_tracking() -> bool:
	return super() and not is_controller_hand()


func get_hand_tracker() -> XRHandTracker:
	return null if is_controller_hand() else super()


func get_pose() -> XRPose:
	if is_controller_hand() and _controller_tracker:
		for action in fallback_pose_actions:
			var pose := _controller_tracker.get_pose(action)
			if pose:
				return pose
	return super()


## Pose del mando con el desvío del antebrazo: si el antebrazo ha chocado, la mano se queda
## donde el antebrazo la deja llegar. GXDK la usa como objetivo en cada paso de física.
func get_tracked_transform(as_global: bool = true) -> Transform3D:
	var t := _followed_transform(as_global)
	if forearm == null or t == Transform3D() or _target_override != null:
		return t
	var offset := forearm.get_offset()
	if offset == Vector3.ZERO:
		return t
	if not as_global:
		var parent := get_parent() as Node3D
		if parent:
			offset = parent.global_basis.inverse() * offset
	t.origin += offset
	return t


## Pose del mando sin el desvío del antebrazo (la que sigue el antebrazo).
func get_raw_tracked_transform(as_global: bool = true) -> Transform3D:
	return _followed_transform(as_global)


## true mientras otra cosa (un agarre de GXDK) coloca la mano en lugar del mando.
func has_external_target() -> bool:
	return _target_override != null


## true si la mano sujeta algo ([GXDKPickup]) o está encajada en un asa
## ([method attach_palm_to]).
func is_holding() -> bool:
	return (_pickup != null and _pickup.has_picked_up()) or _target_override != null


## Marco anatómico de la palma de la mano de GXDK en el espacio de esta mano (origen en el
## centro de la palma, Y hacia los dedos, X hacia el índice). Incluye el desplazamiento de palma
## del modo sin seguimiento de manos de [GXDKHandModifier3D].
func get_palm_frame() -> Transform3D:
	if _hand_skeleton and _frame_of != _hand_skeleton:
		_frame_of = _hand_skeleton
		_frame_cache = GXDKAvatarCollisionHand.palm_frame_from_skeleton(_hand_skeleton, self, hand)
	return _frame_cache


## Marco anatómico de la palma sacado de las articulaciones del [XRHandTracker], en el espacio
## de esta mano; null si no hay datos de seguimiento. Con seguimiento la mano de GXDK sigue la
## pose del tracker de mano y no la de la palma del mando, y sus ejes no coinciden con los del
## reposo (en el Meta Quest, 90° de giro en la muñeca, al revés en cada lado): por eso el avatar
## debe usar este marco cuando exista.
func get_live_palm_frame() -> Variant:
	var tracker := get_hand_tracker()
	var origin := get_parent() as Node3D
	if tracker == null or origin == null:
		return null
	var joints := [XRHandTracker.HAND_JOINT_WRIST,
		XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL,
		XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL,
		XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL]
	var to_local := global_transform.affine_inverse() * origin.global_transform
	var p: Array[Vector3] = []
	for j in joints:
		if not (tracker.get_hand_joint_flags(j) & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID):
			return null
		p.append(to_local * tracker.get_hand_joint_transform(j).origin)
	return GXDKAvatarCollisionHand.palm_frame(p[0], p[1], p[2], p[3])


## Esqueleto de la mano de GXDK: lleva la pose de los dedos que calcula GXDK (seguimiento de
## manos o gatillo y agarre, más las poses de dedos del objeto agarrado). Está oculto mientras
## dibuja el avatar, pero se sigue actualizando. Null hasta que GXDK crea la mano.
func get_hand_skeleton() -> Skeleton3D:
	return _hand_skeleton


## Coloca la palma sobre un asa o un pomo hasta [code]detach_palm(anchor)[/code]: la mano sigue
## a [param anchor] (que puede moverse con la pieza). En global: [param center] del asa,
## [param normal] hacia donde sale de su superficie (la palma mira al revés), [param axis] de la
## barra (el índice corre por él; cero en un pomo: se queda el giro que traía la mano) y
## [param clearance] del centro del asa al centro de la palma.
func attach_palm_to(anchor: Node3D, center: Vector3, normal: Vector3, axis := Vector3.ZERO,
		clearance := 0.03, priority := 1) -> void:
	var palm := get_palm_pose_on(center, normal, axis, clearance)
	if palm == Transform3D():
		return
	add_target_override(anchor, priority, anchor.global_transform.affine_inverse() * palm)


## Deja de encajar la mano en [param anchor]: vuelve a seguir al mando.
func detach_palm(anchor: Node3D) -> void:
	remove_target_override(anchor)


## Encaja la mano que agarra con [param pickup] en el [GXDKGrabPoint] que ha cogido, con la
## palma hacia la cara de [param body] más cercana al punto (ver [method nearest_face_normal]).
## Para los cuerpos con agarre propio ([code]_xr_custom_pickup_handler[/code]) cuyo punto no
## lleva un giro por mano: GXDK pondría las dos manos con el mismo giro y una quedaría con el
## dorso hacia la pieza.
static func attach_pickup_palm(pickup: GXDKPickup, body: CollisionObject3D,
		clearance := 0.0) -> void:
	var avatar_hand := pickup.get_xr_collision_hand() as GXDKAvatarCollisionHand
	var point := pickup.get_picked_up_grab_point()
	if avatar_hand == null or point == null:
		return
	var n := nearest_face_normal(body, point.global_position)
	if n != Vector3.ZERO:
		avatar_hand.attach_palm_to(body, point.global_position, n, Vector3.ZERO, clearance)


## Normal (global) de la cara de las formas de colisión de [param body] (sus cajas envolventes)
## que queda más cerca de [param point]; cero si no tiene formas.
static func nearest_face_normal(body: CollisionObject3D, point: Vector3) -> Vector3:
	var box := AABB()
	var found := false
	for cs in body.find_children("*", "CollisionShape3D", true, false):
		var shape := (cs as CollisionShape3D).shape
		if shape == null or (cs as CollisionShape3D).disabled:
			continue
		var t := body.global_transform.affine_inverse() * (cs as Node3D).global_transform
		var b := t * shape.get_debug_mesh().get_aabb()
		box = b if not found else box.merge(b)
		found = true
	if not found:
		return Vector3.ZERO
	var q := body.to_local(point)
	var outside := q - q.clamp(box.position, box.end)
	var n := Vector3.ZERO
	if outside.length_squared() > 1e-10:
		n = outside.normalized()
	else:
		var lo := q - box.position
		var hi := box.end - q
		var best := INF
		for e in 3:
			if lo[e] < best:
				best = lo[e]
				n = Vector3.ZERO
				n[e] = -1.0
			if hi[e] < best:
				best = hi[e]
				n = Vector3.ZERO
				n[e] = 1.0
	return (body.global_basis * n).normalized()


## Pose global de esta mano (no del marco de palma) con la palma sobre un asa; ver
## [method attach_palm_to]. [code]Transform3D()[/code] si aún no hay mano de GXDK.
func get_palm_pose_on(center: Vector3, normal: Vector3, axis := Vector3.ZERO,
		clearance := 0.03) -> Transform3D:
	var frame := get_palm_frame()
	if frame.basis == Basis() or normal.length_squared() < 1e-8:
		return Transform3D()
	var n := normal.normalized()
	# El índice, por la barra o como venía la mano, en el plano de la superficie.
	var current := (global_transform * frame).basis.x
	var x := axis if axis != Vector3.ZERO else current
	x -= n * x.dot(n)
	if x.length_squared() < 1e-6:
		x = Vector3.UP - n * n.y
	x = x.normalized()
	if x.dot(current) < 0.0:
		x = -x
	# Marco de palma: la palma de la derecha mira a X × Y, la de la izquierda al revés.
	var z := -n if hand == 1 else n
	var palm := Transform3D(Basis(x, z.cross(x), z), center + n * clearance)
	return palm * frame.affine_inverse()


## Gatillo (x) y agarre (y) del mando, de 0 a 1.
func get_finger_curl() -> Vector2:
	var g: Variant = get_input(trigger_action)
	var r: Variant = get_input(grip_action)
	return Vector2(g if g is float else 0.0, r if r is float else 0.0)


## Marco de palma de una escena de mano humanoide de GXDK ([code]LeftHandHumanoid.gltf[/code]...)
## colocada en el origen. Sirve para manos que no son [GXDKAvatarCollisionHand].
static func palm_frame_from_scene(scene: PackedScene, side: int) -> Transform3D:
	var root := scene.instantiate() as Node3D
	var skel := _find_skeleton(root)
	var frame := palm_frame_from_skeleton(skel, root, side) if skel else Transform3D()
	root.free()
	return frame


## Marco de palma de un esqueleto de mano de GXDK, expresado en el espacio de
## [param relative_to] (un ancestro del esqueleto). No hace falta que estén en el árbol.
static func palm_frame_from_skeleton(skel: Skeleton3D, relative_to: Node,
		side: int) -> Transform3D:
	var prefix := "Left" if side == 0 else "Right"
	var to_root := Transform3D()
	var n: Node = skel
	while n and n != relative_to:
		if n is Node3D:
			to_root = (n as Node3D).transform * to_root
		n = n.get_parent()
	# Mismo desplazamiento de palma que GXDKHandModifier3D._update_on_fallback.
	var palm_offset := Vector3(-0.015 if side == 0 else 0.015, 0.0, 0.04)
	var pos := func(bone_name: String) -> Vector3:
		var i := skel.find_bone(prefix + bone_name)
		if i < 0:
			return Vector3.ZERO
		return to_root * (skel.get_bone_global_rest(i).origin + palm_offset)
	return palm_frame(pos.call("Hand"), pos.call("MiddleProximal"), pos.call("IndexProximal"),
		pos.call("LittleProximal"))


## Marco anatómico común a cualquier mano: origen en el centro de la palma, Y hacia los dedos,
## X hacia el lado del índice. Sirve para casar dos esqueletos de mano distintos.
static func palm_frame(wrist: Vector3, middle: Vector3, index: Vector3,
		little: Vector3) -> Transform3D:
	var y := (middle - wrist).normalized()
	var x := index - little
	x = (x - y * x.dot(y)).normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, y, z), (wrist + middle) * 0.5)


## Solo en el editor: oculta la malla de mano de GXDK cuando otro modelo (brazos o cuerpo)
## dibuja la mano, sin tocar [code]show_hand_mesh[/code] ni [member external_representation],
## para que la escena no guarde nada distinto. En juego manda
## [member external_representation].
func preview_external(hide_mesh: bool) -> void:
	if _hand_mesh != null:
		_hand_mesh.visible = show_hand_mesh and not hide_mesh


## Palma y falanges del avatar como formas de colisión de esta mano, en su espacio:
## [param palm] es la caja (centro y ejes) de tamaño [param palm_size]; [param phalanges], una
## lista de [code][a: Vector3, b: Vector3, radio: float][/code]. Solo con
## [member external_representation].
func set_avatar_shapes(palm: Transform3D, palm_size: Vector3, phalanges: Array) -> void:
	if not external_representation or Engine.is_editor_hint():
		return
	_set_gxdk_shapes_enabled(false)
	while _avatar_shapes.size() < phalanges.size() + 1:
		var cs := CollisionShape3D.new()
		cs.name = "AvatarPalm" if _avatar_shapes.is_empty() \
			else "AvatarPhalanx%d" % _avatar_shapes.size()
		cs.shape = BoxShape3D.new() if _avatar_shapes.is_empty() else CapsuleShape3D.new()
		cs.debug_color = debug_color
		add_child(cs, false, Node.INTERNAL_MODE_BACK)
		_avatar_shapes.append(cs)
	# `disabled` y el tamaño solo se tocan si cambian: cada cambio rehace la forma del cuerpo
	# en el servidor de física y, si pasa cada frame, la mano rápida atraviesa las mallas.
	for i in _avatar_shapes.size():
		var off := i > phalanges.size()
		if _avatar_shapes[i].disabled != off:
			_avatar_shapes[i].disabled = off
	var box := _avatar_shapes[0].shape as BoxShape3D
	var dif := (box.size - palm_size).abs()
	if maxf(dif.x, maxf(dif.y, dif.z)) > 1e-3:
		box.size = palm_size
	_avatar_shapes[0].transform = palm
	for i in phalanges.size():
		var a: Vector3 = phalanges[i][0]
		var b: Vector3 = phalanges[i][1]
		var r: float = phalanges[i][2]
		var axis := b - a
		var length := axis.length()
		if length < 1e-4:
			if not _avatar_shapes[i + 1].disabled:
				_avatar_shapes[i + 1].disabled = true
			continue
		var capsule := _avatar_shapes[i + 1].shape as CapsuleShape3D
		# Solo se cambia el recurso si varía de verdad (cambiarlo reconstruye la forma).
		if absf(capsule.radius - r) > 5e-4:
			capsule.radius = r
		if absf(capsule.height - (length + 2.0 * r)) > 1e-3:
			capsule.height = length + 2.0 * r
		var y := axis / length
		var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
		_avatar_shapes[i + 1].transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)


## Quita las formas del avatar y vuelven las falanges de GXDK.
func clear_avatar_shapes() -> void:
	for cs in _avatar_shapes:
		cs.queue_free()
	_avatar_shapes.clear()
	_set_gxdk_shapes_enabled(true)
#endregion


#region Private functions
func _ready() -> void:
	super()
	if not Engine.is_editor_hint():
		if _pickup:
			_pickup.picked_up.connect(_on_picked_up)
		hand_mesh_changed.connect(_add_controller_fingers)
		_add_controller_fingers()


# Con mandos, los dedos de la mano de GXDK los coloca GXDKControllerFingersModifier3D
# (DEC-206), detrás de los modificadores de GXDK en su esqueleto fantasma (el que se copia a la
# mano y al avatar).
func _add_controller_fingers() -> void:
	if not controller_fingers or _ghost_skeleton == null \
			or get_controller_fingers_modifier() != null:
		return
	var mod := GXDKControllerFingersModifier3D.new()
	mod.name = "GXDKControllerFingersModifier3D"
	mod.hand = self
	_ghost_skeleton.add_child(mod)


# Agarre por la superficie: GXDK pone la palma en el punto de contacto de su detección, unos
# milímetros dentro del objeto. Se separa a lo largo de la palma hasta `palm_clearance` de la
# superficie (rayo solo contra el objeto). Los cuerpos con agarre propio colocan la mano ellos.
func _on_picked_up(by: GXDKPickup, what: PhysicsBody3D) -> void:
	if palm_clearance < 0.0 or by.get_picked_up_grab_point() != null \
			or _target_override != what or what.has_method("_xr_custom_pickup_handler"):
		return
	var frame := get_palm_frame()
	if frame.basis == Basis():
		return
	var target := what.global_transform * _target_offset
	var palm := target * frame
	var n := (palm.basis.z * (1.0 if hand == 1 else -1.0)).normalized()
	var ray := PhysicsRayQueryParameters3D.create(palm.origin - n * 0.06, palm.origin + n * 0.1,
		what.collision_layer)
	var excluded: Array[RID] = [get_rid()]
	for i in 4:
		ray.exclude = excluded
		var r := get_world_3d().direct_space_state.intersect_ray(ray)
		if r.is_empty():
			return
		if r.collider == what:
			var shift := n * n.dot(r.position - n * palm_clearance - palm.origin)
			target.origin += shift
			add_target_override(what, 1, what.global_transform.affine_inverse() * target)
			return
		excluded.append(r.rid)


# La de GXDK, salvo con la mano del mando: entonces la del mando con el desvío de GXDK
# (fallback_offset_*), como si no hubiera XRHandTracker.
func _followed_transform(as_global: bool) -> Transform3D:
	if is_controller_hand() and _controller_tracker:
		var parent := get_parent() as Node3D
		var to_global := parent.global_transform if as_global and parent else Transform3D()
		var offset := Transform3D(Basis.from_euler(fallback_offset_rotation),
			fallback_offset_position)
		for action in fallback_pose_actions:
			var pose := _controller_tracker.get_pose(action)
			if pose and pose.has_tracking_data:
				return to_global * pose.get_adjusted_transform() * offset
	return super.get_tracked_transform(as_global)


# Falanges de GXDK (la palma no se apaga). GXDK las crea al actualizar su esqueleto: se
# repasan todas cada vez.
func _set_gxdk_shapes_enabled(enabled: bool) -> void:
	var shapes: Array[CollisionShape3D] = []
	shapes.append_array(_digit_collision_shapes.values())
	for cs in shapes:
		if cs and cs.disabled == enabled:
			cs.disabled = not enabled


func _apply_representation() -> void:
	_apply_mesh()
	if not external_representation:
		clear_avatar_shapes()


# La malla y la mano fantasma de GXDK se ocultan si las dibuja otro modelo o si la mano está
# cubierta; al dejar de estarlo vuelven los valores previos.
func _apply_mesh() -> void:
	var hide_mesh := external_representation or hand_covered
	if hide_mesh == _mesh_hidden:
		return
	_mesh_hidden = hide_mesh
	if hide_mesh:
		_previous_mesh = show_hand_mesh
		_previous_ghost = enable_ghost_hand
		show_hand_mesh = false
		enable_ghost_hand = false
	else:
		show_hand_mesh = _previous_mesh
		enable_ghost_hand = _previous_ghost


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null
#endregion
