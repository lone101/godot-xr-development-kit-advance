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
## GXDK (lo pone [GXDKAvatarCollisionHand]) y mueve cada dedo según su sensor del mando:[br]
## - [b]pulgar:[/b] se cierra a medias ([member thumb_closure]) al tocar el stick, los botones o
##   el reposapulgar ([member thumb_touch_actions]); solo con acercarse
##   ([member thumb_proximity_action]), menos.[br]
## - [b]índice:[/b] va al gatillo al tocarlo o acercarse y se pliega en proporción a lo que se
##   apriete ([member trigger_action]).[br]
## - [b]corazón, anular y meñique:[/b] se pliegan en proporción al agarre
##   ([member grip_action]).[br]
## Cada dedo tiene un [b]cierre[/b] de 0 a 1 que recorre tres [GXDKFingerPoses] (editables en el
## inspector): [member relaxed_pose] (0), [member controller_pose] (0,5, los dedos sobre el mando)
## y [member closed_pose] (1). El cierre se suaviza en el tiempo ([member blend_speed],
## [member thumb_blend_speed]), así que no hay saltos aunque las señales capacitivas sean de sí o
## no. Con algo cogido, todos los dedos van a [member grab_pose] y los del avatar se paran al
## tocarlo ([member GXDKArmsModifier3D.fingers_touch]). Si la mano lleva poses de dedos
## ([method GXDKCollisionHand.get_current_finger_poses]: las del [GXDKGrabPoint] agarrado, las de
## un override de destino o las suyas), mandan las de GXDK.[br]
## No depende de que se vea o no un modelo del mando: los dedos son los mismos con él y sin él,
## en la mano de GXDK y en la del avatar (que los copia de este esqueleto). Con seguimiento de
## manos no hace nada (la mano que el Meta Quest saca del mando cuenta como mandos,
## [method GXDKAvatarCollisionHand.is_controller_hand]). Una acción que no está en el action map
## vale 0.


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
## Cierre en el que un dedo está en [member controller_pose].
const ON_CONTROLLER := 0.5
#endregion


#region Export variables
@export_group("Poses")
## Mano relajada, sin tocar nada (cierre 0).
@export var relaxed_pose: GXDKFingerPoses = preload(
		"res://addons/godot-xr-development-kit/body/poses/gxdk_fingers_relaxed.tres")
## Dedos apoyados en el mando (cierre 0,5).
@export var controller_pose: GXDKFingerPoses = preload(
		"res://addons/godot-xr-development-kit/body/poses/gxdk_fingers_on_controller.tres")
## Gatillo y agarre apretados del todo (cierre 1).
@export var closed_pose: GXDKFingerPoses = preload(
		"res://addons/godot-xr-development-kit/body/poses/gxdk_fingers_closed.tres")
## Todos los dedos rodeando lo cogido.
@export var grab_pose: GXDKFingerPoses = preload(
		"res://addons/godot-xr-development-kit/body/poses/gxdk_fingers_grab.tres")

@export_group("Actions")
## Gatillo (float 0..1): pliega el índice.
@export var trigger_action := "trigger"
## Agarre (float 0..1): pliega corazón, anular y meñique.
@export var grip_action := "grip"
## Toque capacitivo del gatillo (bool): el índice va al gatillo.
@export var trigger_touch_action := "trigger_touch"
## Proximidad del índice al gatillo (bool; [code]/input/trigger/proximity_fb[/code] del Touch o
## [code]/input/trigger/proximity[/code] del Touch Plus).
@export var trigger_proximity_action := "trigger_proximity"
## Índice doblado sobre el gatillo sin apretarlo (float; [code]/input/trigger_curl/value[/code]
## del Touch Plus y el Touch Pro).
@export var trigger_curl_action := "trigger_curl"
## Toques capacitivos del pulgar (bool): basta uno. Valen el [code]thumb_touch[/code] de un
## action map que lo junte todo y los del action map por defecto de Godot.
@export var thumb_touch_actions: PackedStringArray = [
	"thumb_touch", "thumbrest_touch", "primary_touch", "ax_touch", "by_touch"]
## Proximidad del pulgar a la cara del mando (bool; [code]/input/thumb_fb/proximity_fb[/code]
## del Touch o [code]/input/thumb_resting_surfaces/proximity[/code] del Touch Plus).
@export var thumb_proximity_action := "thumb_proximity"

@export_group("Response")
## Respuesta del gatillo (entrada 0..1 en X, salida 0..1 en Y). Sin curva, lineal.
@export var trigger_curve: Curve
## Respuesta del agarre (entrada 0..1 en X, salida 0..1 en Y). Sin curva, lineal.
@export var grip_curve: Curve
## Cierre del pulgar al tocar el mando: 0,5 es [member controller_pose] (a medias); más allá va
## hacia [member closed_pose].
@export_range(0.0, 1.0, 0.01) var thumb_closure := ON_CONTROLLER
## Fracción de [member thumb_closure] con el pulgar solo cerca del mando.
@export_range(0.0, 1.0, 0.01) var thumb_proximity_weight := 0.5
## Fracción de [member thumb_closure] con el agarre a fondo y el pulgar sin tocar nada (el
## pulgar se apoya en el lado del mando).
@export_range(0.0, 1.0, 0.01) var thumb_grip_weight := 0.5
## Fracción del camino al gatillo del índice solo cerca de él.
@export_range(0.0, 1.0, 0.01) var trigger_proximity_weight := 0.5
## Mientras el mando no haya dado nunca el toque del gatillo (no tiene sensor o la acción no
## está en el action map), fracción del camino al gatillo del índice con el agarre a fondo.
@export_range(0.0, 1.0, 0.01) var grip_index_fallback := 0.7
## Rapidez (1/s) con que el índice, el corazón, el anular y el meñique siguen a su cierre.
## 0 = sin suavizar.
@export_range(0.0, 60.0, 0.1) var blend_speed := 18.0
## Rapidez (1/s) del pulgar, más lenta: sus señales son de sí o no.
@export_range(0.0, 60.0, 0.1) var thumb_blend_speed := 10.0
#endregion


#region Public variables
## Mano de GXDK de la que se leen los botones y lo agarrado.
var hand: GXDKCollisionHand
#endregion


#region Private variables
var _bones := {}                   # dedo -> [índices de hueso]
var _bones_of: Skeleton3D
var _target := {}                  # dedo -> cierre pedido por los mandos (0..1)
var _closure := {}                 # dedo -> cierre suavizado
var _held := 0.0                   # peso de grab_pose, suavizado
var _trigger_touch_seen := false
var _last_us := 0
#endregion


#region Public functions
## Cierre suavizado de [param finger] ([code]thumb[/code], [code]index[/code],
## [code]middle[/code], [code]ring[/code], [code]little[/code]): 0 relajado,
## [constant ON_CONTROLLER] sobre el mando, 1 cerrado. Sin contar [member grab_pose].
func get_finger_closure(finger: String) -> float:
	return _closure.get(finger, 0.0)


## Cierre que piden ahora los mandos para [param finger], antes de suavizar.
func get_target_closure(finger: String) -> float:
	return _target.get(finger, 0.0)


## Peso suavizado de [member grab_pose] (1 con algo cogido).
func get_held_weight() -> float:
	return _held


## Cierres que piden los mandos (dedo -> 0..1) para estas entradas, ya pasadas por las curvas.
## [param trigger_on] es lo cerca que está el índice del gatillo (toque, proximidad, curva del
## Touch Plus); [param thumb_on], lo mismo para el pulgar.
func compute_closures(trigger: float, grip: float, trigger_on: float,
		thumb_on: float) -> Dictionary:
	trigger = clampf(trigger, 0.0, 1.0)
	grip = clampf(grip, 0.0, 1.0)
	var on := clampf(maxf(trigger_on, trigger), 0.0, 1.0)
	var thumb := maxf(clampf(thumb_on, 0.0, 1.0), thumb_grip_weight * grip)
	var three := grip
	return {
		"thumb": thumb_closure * thumb,
		"index": ON_CONTROLLER * on + (1.0 - ON_CONTROLLER) * trigger,
		"middle": three,
		"ring": three,
		"little": three,
	}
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
	# Con poses de dedos en la mano (las del GXDKGrabPoint agarrado, las de otro override o las
	# suyas), mandan las de GXDK.
	if hand.get_current_finger_poses():
		return
	_target = _read_targets()
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_us) / 1e6, 0.0, 0.1) if _last_us != 0 else -1.0
	_last_us = now
	var held := 1.0 if pickup and pickup.has_picked_up() else 0.0
	_held = _smooth(_held, held, blend_speed, dt)
	for d: String in FINGERS:
		var speed := thumb_blend_speed if d == "thumb" else blend_speed
		_closure[d] = _smooth(_closure.get(d, _target[d]), _target[d], speed, dt)
		var v := _path(d, _closure[d]).lerp(_pose(grab_pose, d), _held)
		_apply(skel, d, v)


# Lee los mandos y devuelve el cierre pedido de cada dedo.
func _read_targets() -> Dictionary:
	var trigger := _response(trigger_curve, _value(trigger_action))
	var grip := _response(grip_curve, _value(grip_action))
	var touch := _value(trigger_touch_action)
	if touch > 0.0:
		_trigger_touch_seen = true
	var trigger_on := maxf(touch, _value(trigger_curl_action))
	trigger_on = maxf(trigger_on, trigger_proximity_weight * _value(trigger_proximity_action))
	if not _trigger_touch_seen:
		trigger_on = maxf(trigger_on, grip_index_fallback * grip)
	var thumb_on := thumb_proximity_weight * _value(thumb_proximity_action)
	for a: String in thumb_touch_actions:
		thumb_on = maxf(thumb_on, _value(a))
	return compute_closures(trigger, grip, trigger_on, thumb_on)


func _value(action: String) -> float:
	if action == "":
		return 0.0
	var v: Variant = hand.get_input(action)
	if v is float:
		return clampf(v, 0.0, 1.0)
	if v is bool:
		return 1.0 if v else 0.0
	return 0.0


static func _response(curve: Curve, v: float) -> float:
	return clampf(curve.sample_baked(v), 0.0, 1.0) if curve else v


# Acerca [param current] a [param target] con rapidez [param speed]; dt < 0 = de golpe.
static func _smooth(current: float, target: float, speed: float, dt: float) -> float:
	if dt < 0.0 or speed <= 0.0:
		return target
	return lerpf(current, target, 1.0 - exp(-speed * dt))


# Pose de [param d] con cierre [param c]: de relaxed a controller hasta ON_CONTROLLER y de
# controller a closed después.
func _path(d: String, c: float) -> Vector4:
	if c <= ON_CONTROLLER:
		return _pose(relaxed_pose, d).lerp(_pose(controller_pose, d), c / ON_CONTROLLER)
	return _pose(controller_pose, d).lerp(_pose(closed_pose, d),
		(c - ON_CONTROLLER) / (1.0 - ON_CONTROLLER))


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
