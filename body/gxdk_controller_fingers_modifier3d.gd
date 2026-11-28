#-------------------------------------------------------------------------------
# gxdk_controller_fingers_modifier3d.gd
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

class_name GXDKControllerFingersModifier3D
extends SkeletonModifier3D

## GXDK Controller Fingers Modifier
##
## Dedos de la mano de GXDK cuando se juega con mandos (sin seguimiento de manos, DEC-206).
##
## GXDK, con mandos, solo dobla el índice con el gatillo y los otros tres con el agarre: el
## pulgar no se mueve nunca y, al agarrar algo con el botón de agarre, el índice se queda
## estirado apuntando. Este modificador va en el esqueleto de la mano de GXDK detrás de los de
## GXDK (lo pone [GXDKAvatarCollisionHand]) y coloca los dedos mezclando poses de dedos de GXDK
## ([GXDKFingerPoses], editables en el inspector):[br]
## - [member relaxed_pose]: la mano relajada, sin tocar nada.[br]
## - [member controller_pose]: los dedos sobre el mando (el índice apoyado en el gatillo, el
##   pulgar sobre los botones). El índice va a ella al tocar el gatillo (o al apretar el agarre
##   si el mando no da el toque) y el pulgar al tocar el stick, los botones o el reposapulgar.[br]
## - [member closed_pose]: el gatillo y el agarre apretados del todo.[br]
## - [member grab_pose]: con algo cogido, todos los dedos (también el índice y el pulgar) lo
##   rodean; los dedos del avatar se paran al tocarlo
##   ([member GXDKArmsModifier3D.fingers_touch]).[br]
## Si el [GXDKGrabPoint] agarrado trae sus propias [code]finger_poses[/code], mandan las de GXDK.
## Con seguimiento de manos no hace nada (la mano que el Meta Quest saca del mando cuenta como
## mandos, [method GXDKAvatarCollisionHand.is_controller_hand]). Los dedos del avatar se copian
## de este esqueleto.


#region Constants
const PREFIXES := ["Left", "Right"]
const FINGERS := ["thumb", "index", "middle", "ring", "little"]
## Huesos de GXDK de cada dedo (sin lado): el primero lleva la separación.
const BONES := {
	"thumb": ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"],
	"index": ["IndexProximal", "IndexIntermediate", "IndexDistal"],
	"middle": ["MiddleProximal", "MiddleIntermediate", "MiddleDistal"],
	"ring": ["RingProximal", "RingIntermediate", "RingDistal"],
	"little": ["LittleProximal", "LittleIntermediate", "LittleDistal"],
}
#endregion


#region Export variables
## Mano relajada, sin tocar nada.
@export var relaxed_pose: GXDKFingerPoses = preload(
		"res://addons/godot-xr-development-kit/body/poses/gxdk_fingers_relaxed.tres")
## Dedos apoyados en el mando.
@export var controller_pose: GXDKFingerPoses = preload(
		"res://addons/godot-xr-development-kit/body/poses/gxdk_fingers_on_controller.tres")
## Gatillo y agarre apretados del todo.
@export var closed_pose: GXDKFingerPoses = preload(
		"res://addons/godot-xr-development-kit/body/poses/gxdk_fingers_closed.tres")
## Todos los dedos rodeando lo cogido.
@export var grab_pose: GXDKFingerPoses = preload(
		"res://addons/godot-xr-development-kit/body/poses/gxdk_fingers_grab.tres")
## Acción del gatillo.
@export var trigger_action := "trigger"
## Acción del agarre.
@export var grip_action := "grip"
## Acción de toque (capacitiva) del gatillo del mando de Meta Quest; si no existe, vale 0.
@export var trigger_touch_action := "trigger_touch"
## Acción de toque (capacitiva) del pulgar del mando de Meta Quest; si no existe, vale 0.
@export var thumb_touch_action := "thumb_touch"
## Rapidez con que los dedos llegan a su pose (1/s): evita saltos al tocar o soltar.
@export var blend_speed := 18.0
#endregion


#region Public variables
## Mano de GXDK de la que se leen los botones y lo agarrado.
var hand: GXDKCollisionHand
#endregion


#region Private variables
var _bones := {}                   # dedo -> [índices de hueso]
var _bones_of: Skeleton3D
var _current := {}                 # dedo -> Vector4 (separación y tres curvas), suavizado
var _last_us := 0
#endregion


#region Private functions
func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null or hand == null or hand.get_is_hand_tracking():
		_last_us = 0
		return
	if _bones_of != skel:
		_bones_of = skel
		_bones.clear()
		for d: String in FINGERS:
			var list: Array[int] = []
			for b: String in BONES[d]:
				list.append(skel.find_bone(PREFIXES[hand.hand] + b))
			_bones[d] = list
	var pickup := hand.get("_pickup") as GXDKPickup
	var point := pickup.get_picked_up_grab_point() if pickup else null
	if point and point.finger_poses:
		return
	var held := 1.0 if pickup and pickup.has_picked_up() else 0.0
	var trigger := _value(trigger_action)
	var grip := _value(grip_action)
	var on_trigger := maxf(_value(trigger_touch_action), maxf(trigger, 0.7 * grip))
	var on_thumb := _value(thumb_touch_action)
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_us) / 1e6, 0.0, 0.1) if _last_us != 0 else 1.0
	_last_us = now
	var step := 1.0 - exp(-blend_speed * dt)
	for d: String in FINGERS:
		var v := _pose(relaxed_pose, d)
		match d:
			"thumb":
				v = v.lerp(_pose(controller_pose, d), on_thumb)
				v = v.lerp(_pose(closed_pose, d), grip * (1.0 - on_thumb))
			"index":
				v = v.lerp(_pose(controller_pose, d), on_trigger)
				v = v.lerp(_pose(closed_pose, d), trigger)
			_:
				v = v.lerp(_pose(controller_pose, d), minf(grip * 2.0, 1.0))
				v = v.lerp(_pose(closed_pose, d), maxf(grip * 2.0 - 1.0, 0.0))
		v = v.lerp(_pose(grab_pose, d), held)
		var previous: Vector4 = _current.get(d, v)
		v = previous.lerp(v, step)
		_current[d] = v
		_apply(skel, d, v)


func _value(action: String) -> float:
	var v: Variant = hand.get_input(action)
	if v is float:
		return clampf(v, 0.0, 1.0)
	if v is bool:
		return 1.0 if v else 0.0
	return 0.0


## Separación y tres curvas de un dedo de una pose (como las lee
## [GXDKFingerPosesModifier3D]).
static func _pose(p: GXDKFingerPoses, d: String) -> Vector4:
	if p == null:
		return Vector4()
	if d == "thumb":
		return Vector4(p.thumb_spread, p.thumb_metacarpal_curl, p.thumb_proximal_curl,
			p.thumb_distal_curl)
	return Vector4(p.get(d + "_spread"), p.get(d + "_proximal_curl"),
		p.get(d + "_intermediate_curl"), p.get(d + "_distal_curl"))


## Igual que [GXDKFingerPosesModifier3D]: desde el reposo, giros sobre X (curva) y la
## separación sobre X (pulgar) o Z (resto), con el signo de cada mano.
func _apply(skel: Skeleton3D, d: String, v: Vector4) -> void:
	var side := 1.0 if hand.hand == 1 else -1.0
	var bones: Array[int] = _bones[d]
	for k in bones.size():
		var i := bones[k]
		if i < 0:
			continue
		var b := skel.get_bone_rest(i).basis
		if k == 0:
			if d == "thumb":
				b = b.rotated(Vector3(1.0, 0.0, 0.0), v.x)
				b = b.rotated(Vector3(0.0, 0.0, 1.0), v.y * side)
			else:
				b = b.rotated(Vector3(0.0, 0.0, 1.0), v.x * side)
				b = b.rotated(Vector3(1.0, 0.0, 0.0), v.y)
		else:
			b = b.rotated(Vector3(1.0, 0.0, 0.0), v[k + 1])
		skel.set_bone_pose_rotation(i, b.get_rotation_quaternion())
#endregion
