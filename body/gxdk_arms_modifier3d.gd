#-------------------------------------------------------------------------------
# gxdk_arms_modifier3d.gd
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

class_name GXDKArmsModifier3D
extends SkeletonModifier3D

## GXDK Arms Modifier
##
## Brazos de cualquier humanoide siguiendo las manos XR de GXDK (DEC-101, DEC-108).
##
## Va como hijo del [Skeleton3D] del avatar (lo crea [GXDKPlayerAvatar]). Cada frame, por
## lado:[br]
## 1. Pone el hueso de la mano en la pose de su [GXDKCollisionHand], con la palma alineada con
##    la de la mano de GXDK, así que colisiones, agarre y puntero de GXDK siguen valiendo.[br]
## 2. Resuelve el codo con [GXDKTwoBoneIK]; si el mando queda más lejos de lo que alcanza el
##    brazo del avatar, el hombro se desliza hacia él. El antebrazo gira sobre su eje con parte
##    del giro de la mano (como el radio sobre el cúbito), así la muñeca no se retuerce.[br]
## 3. Copia los dedos de la mano de GXDK ([member copy_gxdk_fingers], DEC-204): cada falange del
##    avatar apunta hacia donde apunta la de GXDK respecto a su palma, así hereda el seguimiento
##    de manos, el gatillo y el agarre y las poses de dedos de los [GXDKGrabPoint], con cualquier
##    esqueleto. Sin seguimiento de manos añade la curva de reposo (más hacia el meñique) y la
##    quita al cerrar. Sin mano de GXDK, los cierra él con el gatillo (índice) y el agarre
##    (corazón, anular, meñique y algo de pulgar). Con [member fingers_touch], cada dedo se
##    cierra solo hasta tocar lo que tiene delante (el objeto agarrado, un asa, una pared).[br]
## 4. Gestos breves pedidos con [method gesture]: [code]&"recoil"[/code] (la palma se abre de
##    golpe y retrocede hacia el hombro, como un retroceso) y [code]&"press"[/code] (la palma se
##    abre y se adelanta un poco, como al apoyarla en una superficie).[br]
## 5. Pasa a la mano ([method GXDKAvatarCollisionHand.set_avatar_shapes]) la palma y las
##    falanges del avatar tal como han quedado, para que la mano física choque con la mano que se
##    ve.[br]
## 6. Si la mano está cubierta ([member GXDKAvatarCollisionHand.hand_covered]: una pieza la
##    envuelve), encoge el hueso de la mano a [member covered_hand_scale] para que los dedos no
##    asomen de la pieza.[br]
## 7. Si la mano trae guía de antebrazo ([member GXDKAvatarCollisionHand.forearm_guide]: una
##    pieza rígida que lleva mano y antebrazo), en vez del paso 2 pone la muñeca en la guía y el
##    antebrazo a lo largo de su eje; el brazo llega al codo deslizando el hombro y estirándose o
##    encogiéndose a lo largo ([member guided_stretch]).[br]
## 8. Si una pieza envuelve el antebrazo ([member GXDKAvatarCollisionHand.forearm_thickness]
##    < 1: una manga), lo estrecha alrededor de su eje para que la piel no la atraviese.[br]
## Los huesos salen de [GXDKBoneProfile], así que vale para VRM, Mixamo o el humanoide de Godot.
## Basta con brazo, antebrazo y mano: si faltan dedos (una manopla), se suplen los nudillos. En
## cuerpo completo va detrás de [GXDKFullBodyModifier3D], que ya ha colocado los hombros.


#region Constants
const TRIGGER_FINGERS := ["index"]
const GRIP_FINGERS := ["middle", "ring", "little"]
## Curva de reposo de cada dedo respecto a [member rest_curl] (en cascada hacia el meñique).
const REST_CASCADE := {"thumb": 0.6, "index": 0.8, "middle": 1.0, "ring": 1.25, "little": 1.5}
## Peso de la curva de reposo por falange (1 base, 2 media, 3 punta).
const REST_PHALANX := [0.0, 0.8, 1.0, 0.7]
const TRACKERS := ["left_hand", "right_hand"]
## Huesos de cada dedo en la mano de GXDK (sin "Left"/"Right"), en el orden de
## [constant GXDKBoneProfile.FINGERS], de la base a la punta.
const GXDK_FINGERS := [
	["ThumbMetacarpal", "ThumbProximal", "ThumbDistal", "ThumbTip"],
	["IndexProximal", "IndexIntermediate", "IndexDistal", "IndexTip"],
	["MiddleProximal", "MiddleIntermediate", "MiddleDistal", "MiddleTip"],
	["RingProximal", "RingIntermediate", "RingDistal", "RingTip"],
	["LittleProximal", "LittleIntermediate", "LittleDistal", "LittleTip"],
]
#endregion


#region Export variables
## Acción del gatillo (si la mano no da [method GXDKAvatarCollisionHand.get_finger_curl]).
@export var trigger_action := "trigger"
## Acción del agarre (si la mano no da [method GXDKAvatarCollisionHand.get_finger_curl]).
@export var grip_action := "grip"
## Curva del índice con el gatillo apretado (sin mano de GXDK que copiar).
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var trigger_curl := deg_to_rad(55.0)
## Curva del corazón, el anular y el meñique con el agarre apretado.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var grip_curl := deg_to_rad(75.0)
## Curva del pulgar con el agarre apretado.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var thumb_curl := deg_to_rad(30.0)
## Curva de cada falange con la mano suelta (sin gatillo ni agarre): mano relajada.
@export_range(0.0, 45.0, 1.0, "radians_as_degrees") var rest_curl := deg_to_rad(13.0)
## Parte del giro de la mano (respecto al antebrazo, sobre su eje) que se lleva el antebrazo.
## 0 = todo en la muñeca; 0.6 se parece a un brazo real.
@export_range(0.0, 1.0, 0.05) var twist_share := 0.6
## Hacia dónde apunta el codo en el marco del avatar: x = hacia fuera, y = arriba, z = adelante
## (se refleja por lado).
@export var elbow_direction := Vector3(0.6, -1.0, -0.4)
## Cuánto puede deslizarse el hombro hacia un mando fuera de alcance (m).
@export var shoulder_slide := 0.05
## Cuánto puede estirarse el brazo a lo largo si aun así no llega (1 = nada).
@export_range(1.0, 1.5, 0.01) var arm_stretch := 1.25
## Si es true, la mano física choca con la palma y los dedos del avatar en vez de con los de la
## mano genérica de GXDK (paso 5).
@export var avatar_shapes := true:
	set(value):
		avatar_shapes = value
		if not value:
			for m in hands:
				if m and m.has_method("clear_avatar_shapes"):
					m.clear_avatar_shapes()
## Radio de las falanges con colisión respecto a la separación entre nudillos.
@export_range(0.2, 0.8, 0.05) var finger_thickness := 0.45
## Radio mínimo de las falanges (m): con formas más finas, una mano rápida atraviesa las mallas
## de una cara ([ConcavePolygonShape3D]) de los interiores.
@export var min_finger_radius := 0.006
## Grosor mínimo de la palma (m), por lo mismo que [member min_finger_radius].
@export var min_palm_thickness := 0.025
## Largo de la punta (más allá del último hueso de cada dedo) respecto a la falange anterior.
@export_range(0.3, 1.2, 0.05) var tip_length := 0.75
## Si es true, los dedos del avatar copian los de la mano de GXDK (paso 3); si es false, o la
## mano no es [GXDKAvatarCollisionHand], se cierran con el gatillo y el agarre.
@export var copy_gxdk_fingers := true
## Si es true, cada dedo se cierra solo hasta tocar lo que tiene delante (rayos por las
## falanges, por el lado de la palma, contra lo que choca la mano).
@export var fingers_touch := true
## Pasos de la búsqueda del punto de contacto de cada dedo (más = más fino y más rayos).
@export_range(1, 8) var contact_steps := 6
## Cuánto se desplazan los rayos del contacto hacia la palma, respecto al radio del dedo. Con 1
## el dedo para justo al tocar con su piel, pero un nudillo a menos de un radio de la superficie
## dejaría el rayo dentro del objeto.
@export_range(0.0, 1.0, 0.05) var contact_offset := 0.6
## Cada cuántos frames se busca de nuevo el contacto (entre medias, cada dedo se cierra lo mismo
## que la última vez). 1 = cada frame; el coste son hasta ~40 rayos por dedo que toca.
@export_range(1, 6) var contact_refresh := 3
## Escala del hueso de la mano (y con él los dedos) mientras la mano está cubierta (paso 6).
@export_range(0.05, 1.0, 0.05) var covered_hand_scale := 0.1
## Con guía de antebrazo (paso 7), cuánto puede encogerse (x) o estirarse (y) el brazo a lo
## largo para llegar al codo, después de deslizar el hombro.
@export var guided_stretch := Vector2(0.6, 1.4)
## Retroceso del gesto [code]&"recoil"[/code] (m) con fuerza 0 y con fuerza 1.
@export var recoil := Vector2(0.035, 0.09)
## Cuánto se adelanta la mano en el gesto [code]&"press"[/code] (m).
@export var press_advance := 0.03
#endregion


#region Public variables
## Manos a seguir (0 izquierda, 1 derecha): [GXDKCollisionHand] o [GXDKAvatarCollisionHand].
var hands: Array[Node3D] = [null, null]
## Brazo y antebrazo alargados a lo largo, siempre, sin engordarlos ni agrandar la mano: así un
## avatar con las manos a escala llega al largo del brazo del jugador (DEC-143). Se fija antes de
## [method configure].
var lengthen := 1.0
## Microsegundos que tardó el último apoyo de los dedos de cada mano (para medir su coste).
var contact_cost_us: Array[int] = [0, 0]
#endregion


#region Private variables
var _configured := false
var _bones := {}                               # papel -> índice de hueso
var _length: Array[Vector2] = [Vector2(), Vector2()]
var _hand_offset: Array[Transform3D] = [Transform3D(), Transform3D()]
# Hueso de la mano en su marco de palma.
var _hand_in_frame: Array[Transform3D] = [Transform3D(), Transform3D()]
# Eje de cierre de los dedos, en el espacio del hueso de la mano.
var _curl_axis: Array[Vector3] = [Vector3.RIGHT, Vector3.RIGHT]
var _palm_refs := [[], []]       # por lado: corazón, índice y meñique (hueso o punto en la mano)
# Por lado: [[índice de hueso, 0 gatillo | 1 agarre | 2 pulgar, reposo (rad)]].
var _fingers := [[], []]
var _chains := [[], []]          # por lado: huesos de cada dedo, de la base a la punta
var _chain_finger := [[], []]    # por lado y cadena: índice del dedo en GXDKBoneProfile.FINGERS
var _tip_local := [[], []]       # por lado y cadena: de la última falange a la punta, en su espacio
var _palmar_local := [[], []]    # por lado y cadena: hacia la palma, en el espacio de cada falange
# Mano de GXDK de la que se copian los dedos: esqueleto e índices de sus huesos por lado.
var _gxdk_skel: Array[Skeleton3D] = [null, null]
var _gxdk_idx := [[], []]        # [mano, corazón, índice, meñique, cadenas de GXDK_FINGERS...]
var _ray := _new_ray()
var _finger_closure := [[], []]  # por lado y cadena: fracción del último contacto
var _contact_frames: Array[int] = [0, 0]
var _sides := [false, false]     # qué lados tienen brazo completo
var _up := Vector3.UP
var _forward := Vector3.BACK
var _left := Vector3.RIGHT
var _meter := 1.0
# Marco del antebrazo de cada lado (DEC-144): dorso en el espacio del hueso del antebrazo y
# último marco calculado en el espacio del esqueleto (origen en la muñeca, -Z hacia la mano,
# +Y hacia el dorso).
var _forearm_back: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _forearm_frame: Array[Transform3D] = [Transform3D(), Transform3D()]
var _forearm_frame_valid: Array[bool] = [false, false]
var _elbow: Array[Vector3] = [Vector3(), Vector3()]   # codo en el espacio del esqueleto
# Palma del avatar, en el espacio del esqueleto.
var _hand_frame: Array[Transform3D] = [Transform3D(), Transform3D()]
# Gesto en curso por lado: tipo, tiempo transcurrido, duración y fuerza (0..1).
var _gesture_type: Array[StringName] = [&"", &""]
var _gesture_t: Array[float] = [0.0, 0.0]
var _gesture_duration: Array[float] = [0.0, 0.0]
var _gesture_strength: Array[float] = [0.0, 0.0]
#endregion


#region Public functions
## Gesto breve de una mano ([param side]: 0 izquierda, 1 derecha): [code]&"recoil"[/code] o
## [code]&"press"[/code]. [param strength] (0..1) da la fuerza del retroceso.
func gesture(side: int, type: StringName, strength := 0.0) -> void:
	if side < 0 or side > 1:
		return
	_gesture_type[side] = type
	_gesture_t[side] = 0.0
	_gesture_strength[side] = clampf(strength, 0.0, 1.0)
	_gesture_duration[side] = (0.22 + 0.25 * strength) if type == &"recoil" else 0.6


## [param bones]: papel -> índice ([method GXDKBoneProfile.resolve]). [param references]: marco
## de la palma de cada mano de GXDK en el espacio de esa mano. [param forward] y [param up]: del
## avatar, en el espacio del esqueleto. [param meter]: un metro del mundo en unidades del
## esqueleto.
func configure(skel: Skeleton3D, bones: Dictionary, references: Array[Transform3D],
		forward: Vector3, up: Vector3, meter := 1.0) -> void:
	_bones = bones
	_meter = meter
	_up = up.normalized()
	_forward = forward.normalized()
	_left = _up.cross(_forward).normalized()
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		# Basta con brazo, antebrazo y mano: a una manopla (un solo índice) le faltan corazón y
		# meñique, y los puntos de la palma se suplen (_palm_references).
		var missing := ["upper_arm", "lower_arm", "hand"].filter(
			func(p: String) -> bool: return not _bones.has(p + suffix))
		if not missing.is_empty():
			push_warning("GXDKArmsModifier3D: sin brazo %s (faltan %s)" % [suffix, missing])
			continue
		_sides[s] = true
		var upper_arm: int = _bones["upper_arm" + suffix]
		var lower_arm: int = _bones["lower_arm" + suffix]
		var hand_bone: int = _bones["hand" + suffix]
		_length[s] = GXDKTwoBoneIK.lengths(skel, upper_arm, lower_arm, hand_bone) * lengthen
		_palm_refs[s] = _palm_references(skel, s)
		var wrist := skel.get_bone_global_rest(hand_bone)
		var frame := GXDKAvatarCollisionHand.palm_frame(wrist.origin, _palm_point(skel, s, 0, true),
			_palm_point(skel, s, 1, true), _palm_point(skel, s, 2, true))
		# Al poner el marco anatómico del avatar sobre el de la mano de GXDK, el hueso de la mano
		# cae en _hand_offset (en el espacio de la mano de GXDK).
		_hand_in_frame[s] = frame.affine_inverse() * wrist
		_hand_offset[s] = references[s] * _hand_in_frame[s]
		# Eje de cierre: gira los dedos (Y del marco) hacia la palma. En una mano derecha la palma
		# mira a X × Y; en la izquierda, al revés.
		var palm := frame.basis.z * (1.0 if s == 1 else -1.0)
		_forearm_back[s] = skel.get_bone_global_rest(lower_arm).basis.inverse() * -palm
		var axis := frame.basis.y.cross(palm).normalized()
		_curl_axis[s] = wrist.basis.orthonormalized().inverse() * axis
		_configure_fingers(skel, s, palm)
	_configured = true


## Marco del antebrazo [param side] (0 izquierda, 1 derecha) en el espacio del esqueleto: origen
## en la muñeca, -Z del codo hacia la muñeca y +Y hacia el dorso; null si ese brazo no se ha
## colocado aún.
func get_forearm_frame(side: int) -> Variant:
	if side < 0 or side > 1 or not _forearm_frame_valid[side]:
		return null
	return _forearm_frame[side]


## Marco de la palma del avatar [param side] (0 izquierda, 1 derecha) en el espacio del
## esqueleto, como el de [method GXDKAvatarCollisionHand.get_palm_frame] (origen en el centro
## de la palma, Y hacia los dedos, X hacia el índice), con los gestos ya aplicados; null si no se
## ha colocado aún.
func get_hand_frame(side: int) -> Variant:
	if side < 0 or side > 1 or not _forearm_frame_valid[side]:
		return null
	return _hand_frame[side]


## Codo [param side] (0 izquierda, 1 derecha) en el espacio del esqueleto, o null si ese brazo no
## se ha colocado aún.
func get_elbow(side: int) -> Variant:
	if side < 0 or side > 1 or not _forearm_frame_valid[side]:
		return null
	return _elbow[side]
#endregion


#region Private functions
## 0..1: cuánto pesa el gesto ahora (sube en 40 ms, se mantiene y se suelta).
func _gesture_weight(s: int, delta: float) -> float:
	if _gesture_type[s] == &"":
		return 0.0
	_gesture_t[s] += delta
	var t := _gesture_t[s]
	var d := _gesture_duration[s]
	if t >= d:
		_gesture_type[s] = &""
		return 0.0
	return smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(d * 0.45, d, t))


## Cadenas de dedos del lado [param s]: huesos, dedo de cada cadena, punta y lado de la palma de
## cada falange, y curva de reposo.
func _configure_fingers(skel: Skeleton3D, s: int, palm: Vector3) -> void:
	var suffix := "_l" if s == 0 else "_r"
	var list := []
	_chains[s] = []
	_chain_finger[s] = []
	_tip_local[s] = []
	_palmar_local[s] = []
	for d in GXDKBoneProfile.FINGERS.size():
		var finger: String = GXDKBoneProfile.FINGERS[d]
		var kind := 2 if finger == "thumb" else (0 if finger in TRIGGER_FINGERS else 1)
		var chain := PackedInt32Array()
		for k in range(1, 4):
			if _bones.has(finger + suffix + str(k)):
				chain.append(_bones[finger + suffix + str(k)])
				list.append([_bones[finger + suffix + str(k)], kind,
					rest_curl * REST_CASCADE.get(finger, 1.0) * REST_PHALANX[k]])
		if chain.size() < 2:
			continue
		_chains[s].append(chain)
		_chain_finger[s].append(d)
		var n := chain.size()
		var last := skel.get_bone_global_rest(chain[n - 1])
		var segment := last.origin - skel.get_bone_global_rest(chain[n - 2]).origin
		_tip_local[s].append(last.basis.orthonormalized().inverse() * segment * tip_length)
		var to_palm: Array[Vector3] = []
		var index_base := _palm_point(skel, s, 1, true)
		for k in n:
			var r := skel.get_bone_global_rest(chain[k])
			var toward := palm
			if finger == "thumb":
				# La yema del pulgar mira a la palma y hacia el índice.
				var next := skel.get_bone_global_rest(chain[k + 1]).origin if k + 1 < n \
					else r.origin + segment
				var phalanx_axis := (next - r.origin).normalized()
				var to_index := index_base - r.origin
				to_index = (to_index - phalanx_axis * to_index.dot(phalanx_axis)).normalized()
				toward = (palm + to_index).normalized()
			to_palm.append(r.basis.orthonormalized().inverse() * toward)
		_palmar_local[s].append(to_palm)
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_fingers[s] = list


## Corazón, índice y meñique de la palma del lado [param s]: el índice de su primer hueso o, si
## el modelo no lo tiene, un punto fijo en el espacio del hueso de la mano. Sin corazón, los
## nudillos caen en el primer dedo que haya (sin dedos, a 0,4 del antebrazo más allá de la
## muñeca); sin índice o sin meñique, los dos van a cada lado de los nudillos, con el índice
## hacia delante (la palma hacia abajo en la pose en T) y un ancho de 0,75 del largo de la palma.
func _palm_references(skel: Skeleton3D, s: int) -> Array:
	var suffix := "_l" if s == 0 else "_r"
	var r := []
	for finger in ["middle", "index", "little"]:
		r.append(_bones.get(finger + suffix + "1", -1))
	if r[0] >= 0 and r[1] >= 0 and r[2] >= 0:
		return r
	var wrist := skel.get_bone_global_rest(_bones["hand" + suffix])
	var knuckles := Vector3.INF
	for finger in ["middle", "ring", "index", "little"]:
		if _bones.has(finger + suffix + "1"):
			knuckles = skel.get_bone_global_rest(_bones[finger + suffix + "1"]).origin
			break
	if knuckles == Vector3.INF:
		knuckles = wrist.origin + (wrist.origin
			- skel.get_bone_global_rest(_bones["lower_arm" + suffix]).origin) * 0.4
	var palm_length := knuckles - wrist.origin
	var axis := palm_length.normalized()
	var to_index := _forward
	if r[1] >= 0 and r[2] >= 0:
		to_index = skel.get_bone_global_rest(r[1]).origin - skel.get_bone_global_rest(r[2]).origin
	to_index = (to_index - axis * to_index.dot(axis)).normalized() * palm_length.length() * 0.375
	var points := [knuckles, knuckles + to_index, knuckles - to_index]
	var to_hand := wrist.affine_inverse()
	var fill := [r[0] < 0, r[1] < 0 or r[2] < 0, r[1] < 0 or r[2] < 0]
	for k in 3:
		if fill[k]:
			r[k] = to_hand * (points[k] as Vector3)
	return r


## Punto [param k] de la palma del lado [param s] (0 corazón, 1 índice, 2 meñique) en el espacio
## del esqueleto, en la pose actual o en reposo.
func _palm_point(skel: Skeleton3D, s: int, k: int, rest := false) -> Vector3:
	var r: Variant = _palm_refs[s][k]
	if r is int:
		return (skel.get_bone_global_rest(r) if rest else skel.get_bone_global_pose(r)).origin
	var hb: int = _bones["hand_l" if s == 0 else "hand_r"]
	return (skel.get_bone_global_rest(hb) if rest else skel.get_bone_global_pose(hb)) \
		* (r as Vector3)


func _process_modification() -> void:
	var skel := get_skeleton()
	if not _configured or not skel:
		return
	var inv := skel.global_transform.affine_inverse()
	for s in 2:
		var hand := hands[s]
		if not _sides[s] or not hand or not hand.is_inside_tree():
			continue
		var suffix := "_l" if s == 0 else "_r"
		# Con seguimiento de manos, la palma real (de las articulaciones) manda sobre la del
		# reposo de la mano de GXDK.
		var offset := _hand_offset[s]
		if hand.has_method("get_live_palm_frame"):
			var live: Variant = hand.get_live_palm_frame()
			if live is Transform3D:
				offset = (live as Transform3D) * _hand_in_frame[s]
		var target: Transform3D = inv * hand.global_transform * offset
		var weight := _gesture_weight(s, get_process_delta_time())
		if weight > 0.0:
			var shoulder := skel.get_bone_global_pose(_bones["upper_arm" + suffix]).origin
			var to_shoulder := (shoulder - target.origin).normalized()
			if _gesture_type[s] == &"recoil":
				target.origin += to_shoulder * lerpf(recoil.x, recoil.y, _gesture_strength[s]) \
					* _meter * weight
			else:
				target.origin -= to_shoulder * press_advance * _meter * weight
		var outward := _left * (1.0 if s == 0 else -1.0)
		var pole := outward * elbow_direction.x + _up * elbow_direction.y \
			+ _forward * elbow_direction.z
		var hb: int = _bones["hand" + suffix]
		var lower_arm: int = _bones["lower_arm" + suffix]
		var bas := target.basis.orthonormalized()
		var guide: Variant = _forearm_guide(hand, inv)
		if guide != null:
			target.origin = _guided_arm(skel, s, guide as Transform3D)
		else:
			GXDKTwoBoneIK.solve(skel, _bones["upper_arm" + suffix], lower_arm, hb, _length[s],
				target.origin, pole, true, shoulder_slide * _meter, arm_stretch, lengthen)
			_share_twist(skel, lower_arm, hb, bas)
		_narrow_forearm(skel, lower_arm, hb, hand)
		skel.set_bone_global_pose(hb, Transform3D(bas, target.origin))
		_place_fingers(skel, s, hand, bas, weight)
		_store_forearm_frame(skel, s, lower_arm, hb)
		_hand_frame[s] = Transform3D(bas, target.origin) * _hand_in_frame[s].affine_inverse()
		_pass_shapes(skel, s, hand)
		if hand.get(&"hand_covered") == true:
			skel.set_bone_global_pose(hb,
				Transform3D(bas.scaled(Vector3.ONE * covered_hand_scale), target.origin))


## Paso 8: con [member GXDKAvatarCollisionHand.forearm_thickness] < 1 (una manga lo envuelve),
## estrecha el antebrazo alrededor de su eje, sin cambiar su largo ni su giro. La mano, hija
## suya, se fija después en espacio del esqueleto.
func _narrow_forearm(skel: Skeleton3D, lower_arm: int, hand_bone: int, hand: Node3D) -> void:
	var f: Variant = hand.get(&"forearm_thickness")
	if not (f is float) or (f as float) >= 0.999:
		return
	var g := skel.get_bone_global_pose(lower_arm)
	var axis := (g.basis * skel.get_bone_rest(hand_bone).origin).normalized()
	var k := clampf(f as float, 0.2, 1.0)
	var column := func(c: Vector3) -> Vector3:
		var a := axis * axis.dot(c)
		return a + (c - a) * k
	skel.set_bone_global_pose(lower_arm, Transform3D(Basis(column.call(g.basis.x),
		column.call(g.basis.y), column.call(g.basis.z)), g.origin))


## Guía de antebrazo de la mano (paso 7) en el espacio del esqueleto, o null si no hay.
func _forearm_guide(hand: Node3D, inv: Transform3D) -> Variant:
	var c: Variant = hand.get(&"forearm_guide")
	if not (c is Callable) or not (c as Callable).is_valid():
		return null
	var m: Variant = (c as Callable).call()
	if not (m is Transform3D):
		return null
	var g := inv * (m as Transform3D)
	return Transform3D(g.basis.orthonormalized(), g.origin)


## Paso 7: muñeca en la guía y antebrazo a lo largo de su +Z; el brazo, del hombro (deslizado
## hasta [member shoulder_slide]) al codo, encogido o estirado a lo largo. Devuelve dónde queda
## la muñeca.
func _guided_arm(skel: Skeleton3D, s: int, guide: Transform3D) -> Vector3:
	var suffix := "_l" if s == 0 else "_r"
	var upper_arm: int = _bones["upper_arm" + suffix]
	var lower_arm: int = _bones["lower_arm" + suffix]
	var wrist := guide.origin
	var elbow := wrist + guide.basis.z * _length[s].y
	var shoulder := skel.get_bone_global_pose(upper_arm).origin
	var v := elbow - shoulder
	var arm_length := _length[s].x
	if v.length() > arm_length * guided_stretch.y:
		shoulder += v.normalized() * minf(v.length() - arm_length * guided_stretch.y,
			shoulder_slide * _meter)
		v = elbow - shoulder
	elif v.length() < arm_length:
		# Encoger el brazo con el codo doblado cizalla el antebrazo: el hueso hijo hereda la
		# escala no uniforme del brazo y su pose (posición, giro y escala) no puede deshacerla,
		# así que la malla del antebrazo se aplasta y se sale de la pieza. El hombro, que no se ve,
		# se retira a lo largo del brazo hasta lo que antes se encogía (`guided_stretch.x`).
		shoulder -= v.normalized() * minf(arm_length - v.length(),
			arm_length * (1.0 - guided_stretch.x))
		v = elbow - shoulder
	var k := clampf(v.length() / maxf(arm_length, 1e-5), guided_stretch.x, guided_stretch.y)
	var real_elbow := shoulder + v.normalized() * arm_length * k
	var real_wrist := real_elbow - guide.basis.z * _length[s].y
	GXDKTwoBoneIK.aim_bone(skel, upper_arm, lower_arm, shoulder, real_elbow, k * lengthen)
	GXDKTwoBoneIK.aim_bone(skel, lower_arm, _bones["hand" + suffix], real_elbow, real_wrist,
		lengthen)
	return real_wrist


## Palma (caja de la muñeca a los nudillos) y falanges (cápsulas, con la punta alargada más allá
## del último hueso) del avatar, en el espacio de la mano, para su colisión.
func _pass_shapes(skel: Skeleton3D, s: int, hand: Node3D) -> void:
	if not avatar_shapes or not hand.has_method("set_avatar_shapes"):
		return
	var suffix := "_l" if s == 0 else "_r"
	var to_hand := hand.global_transform.affine_inverse() * skel.global_transform
	var pos := func(i: int) -> Vector3: return to_hand * skel.get_bone_global_pose(i).origin
	var wrist: Vector3 = pos.call(_bones["hand" + suffix])
	var middle: Vector3 = to_hand * _palm_point(skel, s, 0)
	var index: Vector3 = to_hand * _palm_point(skel, s, 1)
	var little: Vector3 = to_hand * _palm_point(skel, s, 2)
	var width := index.distance_to(little)
	var r := maxf(finger_thickness * width / 3.0, min_finger_radius)
	var frame := GXDKAvatarCollisionHand.palm_frame(wrist, middle, index, little)
	var palm_size := Vector3(width + 2.0 * r, wrist.distance_to(middle),
		maxf(3.0 * r, min_palm_thickness))
	var phalanges := []
	for c in _chains[s].size():
		var chain: PackedInt32Array = _chains[s][c]
		var p: Array[Vector3] = []
		for i in chain:
			p.append(pos.call(i))
		var n := p.size()
		# La punta gira con la última falange (no sigue la dirección de la anterior).
		var last := skel.get_bone_global_pose(chain[n - 1])
		p.append(to_hand * (last.origin + last.basis * (_tip_local[s][c] as Vector3)))
		for k in n:
			phalanges.append([p[k], p[k + 1], r])
	hand.set_avatar_shapes(frame, palm_size, phalanges)


## Marco del antebrazo en el espacio del esqueleto: origen en la muñeca, -Z del codo hacia la
## muñeca y +Y hacia el dorso, con el giro que lleva el antebrazo (DEC-144).
func _store_forearm_frame(skel: Skeleton3D, s: int, lower_arm: int, hand_bone: int) -> void:
	var g := skel.get_bone_global_pose(lower_arm)
	var wrist := skel.get_bone_global_pose(hand_bone).origin
	var f := wrist - g.origin
	if f.length_squared() < 1e-10:
		return
	f = f.normalized()
	var back := g.basis * _forearm_back[s]
	back = (back - f * f.dot(back))
	if back.length_squared() < 1e-10:
		return
	back = back.normalized()
	_forearm_frame[s] = Transform3D(Basis(back.cross(-f), back, -f), wrist)
	_elbow[s] = g.origin
	_forearm_frame_valid[s] = true


## Gira el antebrazo sobre su propio eje [member twist_share] del giro que le falta a la mano
## respecto a su postura de reposo encima del antebrazo. La pose final de la mano no cambia (se
## fija después en espacio del esqueleto); solo deja de retorcerse la muñeca.
func _share_twist(skel: Skeleton3D, lower_arm: int, hand_bone: int, hand_basis: Basis) -> void:
	if twist_share <= 0.0:
		return
	var g := skel.get_bone_global_pose(lower_arm)
	var ba := g.basis.orthonormalized()
	var rest := skel.get_bone_rest(hand_bone)
	var axis := (ba * rest.origin).normalized()
	var neutral := ba * rest.basis.orthonormalized()
	var q := (hand_basis * neutral.inverse()).get_rotation_quaternion()
	var twist := wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w), -PI, PI)
	# Sobre la base sin ortonormalizar: el alargado va a lo largo de `axis` y se conserva.
	skel.set_bone_global_pose(lower_arm,
		Transform3D(Basis(axis, twist * twist_share) * g.basis, g.origin))


## Paso 3: dedos copiados de la mano de GXDK (o cerrados con el gatillo y el agarre) y, con
## [member fingers_touch], apoyados en lo que tocan. [param open_amount] (0..1) los estira
## (gestos).
func _place_fingers(skel: Skeleton3D, s: int, hand: Node3D, bas: Basis,
		open_amount: float) -> void:
	# Dedos estirados a lo largo de la palma (el pulgar, como venga del modelo): de ahí parte el
	# contacto. La pose del modelo no vale: si trae los dedos curvados y ya tocan, el dedo se
	# quedaría metido en el objeto.
	if fingers_touch:
		_straighten_fingers(skel, s)
	var open_poses := []
	for chain: PackedInt32Array in _chains[s]:
		var rot: Array[Quaternion] = []
		for i in chain:
			rot.append(skel.get_bone_pose_rotation(i))
		open_poses.append(rot)
	if not (copy_gxdk_fingers and _copy_gxdk_fingers(skel, s, hand, bas * _curl_axis[s],
			open_amount, open_poses)):
		_move_fingers(skel, s, bas * _curl_axis[s], open_amount)
	if fingers_touch and hand is CollisionObject3D:
		_contact_frames[s] -= 1
		if _contact_frames[s] <= 0 or _finger_closure[s].size() != _chains[s].size():
			_contact_frames[s] = contact_refresh
			var t0 := Time.get_ticks_usec()
			_rest_fingers(skel, s, hand as CollisionObject3D, open_poses)
			contact_cost_us[s] = Time.get_ticks_usec() - t0
		else:
			for c in _chains[s].size():
				_close_finger(skel, s, c, open_poses[c], _finger_closure[s][c])


## Cada falange de los dedos gira lo mínimo para apuntar a lo largo de la palma, de la muñeca a
## los nudillos; el pulgar, para quedar en el plano de la palma (en reposo su yema cae por
## delante de ella, dentro de lo que la palma toca).
func _straighten_fingers(skel: Skeleton3D, s: int) -> void:
	var suffix := "_l" if s == 0 else "_r"
	var wrist := skel.get_bone_global_pose(_bones["hand" + suffix]).origin
	var middle := _palm_point(skel, s, 0)
	var along := middle - wrist
	if along.length_squared() < 1e-12:
		return
	along = along.normalized()
	var frame := GXDKAvatarCollisionHand.palm_frame(wrist, middle, _palm_point(skel, s, 1),
		_palm_point(skel, s, 2))
	var palm := frame.basis.z * (1.0 if s == 1 else -1.0)
	for c in _chains[s].size():
		var chain: PackedInt32Array = _chains[s][c]
		var thumb: bool = _chain_finger[s][c] == 0
		var n := chain.size()
		for k in n:
			var t := skel.get_bone_global_pose(chain[k])
			var now: Vector3 = (skel.get_bone_global_pose(chain[k + 1]).origin - t.origin) \
				if k + 1 < n else t.basis * (_tip_local[s][c] as Vector3)
			if now.length_squared() < 1e-12:
				continue
			var toward := along
			if thumb:
				toward = now - palm * now.dot(palm)
				if toward.length_squared() < 1e-12:
					continue
				toward = toward.normalized()
			var turn := Quaternion(now.normalized(), toward)
			_rotate_bone_global(skel, chain[k], Basis(turn))


## Índices en la mano de GXDK: [mano, corazón, índice, meñique] y una cadena por dedo
## ([constant GXDK_FINGERS]; vacía si falta algún hueso). Vacío si no es una mano humanoide de
## GXDK.
func _gxdk_indices(g: Skeleton3D, s: int) -> Array:
	var prefix := "Left" if s == 0 else "Right"
	var r := []
	for n in ["Hand", "MiddleProximal", "IndexProximal", "LittleProximal"]:
		var i := g.find_bone(prefix + n)
		if i < 0:
			return []
		r.append(i)
	for bone_names: Array in GXDK_FINGERS:
		var chain := PackedInt32Array()
		for n: String in bone_names:
			var i := g.find_bone(prefix + n)
			if i < 0:
				chain.clear()
				break
			chain.append(i)
		r.append(chain)
	return r


## Cada falange del avatar gira (lo mínimo) hasta apuntar, respecto a la palma del avatar, hacia
## donde apunta la de GXDK respecto a la suya. false si no hay mano de GXDK que copiar.
func _copy_gxdk_fingers(skel: Skeleton3D, s: int, hand: Node3D, axis: Vector3,
		open_amount: float, open_poses: Array) -> bool:
	var avatar_hand := hand as GXDKAvatarCollisionHand
	if avatar_hand == null:
		return false
	var g := avatar_hand.get_hand_skeleton()
	if g == null or not g.is_inside_tree():
		return false
	if g != _gxdk_skel[s]:
		_gxdk_skel[s] = g
		_gxdk_idx[s] = _gxdk_indices(g, s)
	var idx: Array = _gxdk_idx[s]
	if idx.is_empty():
		return false
	var suffix := "_l" if s == 0 else "_r"
	var frame_g := GXDKAvatarCollisionHand.palm_frame(g.get_bone_global_pose(idx[0]).origin,
		g.get_bone_global_pose(idx[1]).origin, g.get_bone_global_pose(idx[2]).origin,
		g.get_bone_global_pose(idx[3]).origin)
	var frame_a := GXDKAvatarCollisionHand.palm_frame(
		skel.get_bone_global_pose(_bones["hand" + suffix]).origin,
		_palm_point(skel, s, 0), _palm_point(skel, s, 1), _palm_point(skel, s, 2))
	# De direcciones del esqueleto de GXDK a direcciones del esqueleto del avatar.
	var to_avatar := frame_a.basis * frame_g.basis.inverse()
	for c in _chains[s].size():
		var chain: PackedInt32Array = _chains[s][c]
		var cg: PackedInt32Array = idx[4 + _chain_finger[s][c]]
		if cg.is_empty():
			continue
		var n := chain.size()
		for k in n:
			var kg := mini(k, cg.size() - 2)
			var toward := to_avatar * (g.get_bone_global_pose(cg[kg + 1]).origin
				- g.get_bone_global_pose(cg[kg]).origin)
			var t := skel.get_bone_global_pose(chain[k])
			var now: Vector3 = (skel.get_bone_global_pose(chain[k + 1]).origin - t.origin) \
				if k + 1 < n else t.basis * (_tip_local[s][c] as Vector3)
			if toward.length_squared() < 1e-12 or now.length_squared() < 1e-12:
				continue
			var turn := Quaternion(now.normalized(), toward.normalized())
			_rotate_bone_global(skel, chain[k], Basis(turn))
	# Sin seguimiento de manos ni pose del objeto agarrado, la mano relajada del modelo de GXDK
	# queda casi recta: se le añade la curva de reposo, que se va al cerrar. Con
	# GXDKControllerFingersModifier3D la mano de GXDK ya trae su pose con mandos (DEC-206).
	if not avatar_hand.get_is_hand_tracking() and avatar_hand.get_current_finger_poses() == null \
			and avatar_hand.get_controller_fingers_modifier() == null:
		var curl := avatar_hand.get_finger_curl().clamp(Vector2.ZERO, Vector2.ONE)
		var curls := [curl.x, curl.y, curl.y]
		axis = axis.normalized()
		for e in _fingers[s]:
			var ang: float = e[2] * (1.0 - curls[e[1]])
			if absf(ang) < 1e-4:
				continue
			_rotate_bone_global(skel, e[0], Basis(axis, ang))
	if open_amount > 0.0:
		for c in _chains[s].size():
			var chain: PackedInt32Array = _chains[s][c]
			for k in chain.size():
				var q: Quaternion = open_poses[c][k]
				skel.set_bone_pose_rotation(chain[k],
					skel.get_bone_pose_rotation(chain[k]).slerp(q, open_amount))
	return true


# Rayo del contacto: cuenta también si empieza dentro de algo (un dedo que ya está metido no debe
# cerrarse más).
static func _new_ray() -> PhysicsRayQueryParameters3D:
	var r := PhysicsRayQueryParameters3D.new()
	r.hit_from_inside = true
	return r


## Cada dedo se cierra (desde su pose [param open_poses] hasta la que lleva) solo hasta tocar lo
## que choca con la mano: primero se mira la pose entera y, si toca, se busca la fracción.
func _rest_fingers(skel: Skeleton3D, s: int, hand: CollisionObject3D,
		open_poses: Array) -> void:
	if not skel.is_inside_tree():
		return
	var space := skel.get_world_3d().direct_space_state
	if space == null:
		return
	_ray.collision_mask = hand.collision_mask
	var excluded: Array[RID] = [hand.get_rid()]
	if hand.has_method("get_collision_parent"):
		var parent: CollisionObject3D = hand.get_collision_parent()
		if parent:
			excluded.append(parent.get_rid())
	_ray.exclude = excluded
	var width := _palm_point(skel, s, 1).distance_to(_palm_point(skel, s, 2))
	var sc := skel.global_basis.get_scale().x
	var r := maxf(finger_thickness * width / 3.0, min_finger_radius / maxf(sc, 1e-4)) \
		* contact_offset
	# Lo cogido con un GXDKShapeGrabPoint blando deja hundirse los dedos: los rayos van por el
	# dorso.
	var pickup := hand.get("_pickup") as GXDKPickup
	var point := pickup.get_picked_up_grab_point() as GXDKShapeGrabPoint if pickup else null
	if point:
		r -= point.finger_sink / maxf(sc, 1e-4)
	_finger_closure[s].resize(_chains[s].size())
	for c in _chains[s].size():
		_finger_closure[s][c] = 1.0
		if not _finger_hits(skel, s, c, space, r):
			continue
		var chain: PackedInt32Array = _chains[s][c]
		var closed: Array[Quaternion] = []
		for i in chain:
			closed.append(skel.get_bone_pose_rotation(i))
		# Si también toca estirado: con los dedos apuntando a una pared (el eje del dedo la
		# cruza) se deja como venía, que curvado retrasa la punta; con la palma plana sobre ella
		# (solo la roza por el lado de la palma) se queda estirado, que curvado la punta entraría
		# (DEC-206).
		_close_finger(skel, s, c, open_poses[c], 0.0, closed)
		if _finger_hits(skel, s, c, space, r):
			if _finger_hits(skel, s, c, space, 0.0):
				_close_finger(skel, s, c, open_poses[c], 1.0, closed)
			else:
				_finger_closure[s][c] = 0.0
			continue
		var lo := 0.0
		var hi := 1.0
		for _step in contact_steps:
			var f := (lo + hi) * 0.5
			_close_finger(skel, s, c, open_poses[c], f, closed)
			if _finger_hits(skel, s, c, space, r):
				hi = f
			else:
				lo = f
		_close_finger(skel, s, c, open_poses[c], lo, closed)
		_finger_closure[s][c] = lo


## Deja el dedo [param c] a la fracción [param f] entre [param open_pose] y [param closed] (por
## defecto, la pose que lleva ahora).
func _close_finger(skel: Skeleton3D, s: int, c: int, open_pose: Array, f: float,
		closed: Array[Quaternion] = []) -> void:
	if f >= 1.0 and closed.is_empty():
		return
	var chain: PackedInt32Array = _chains[s][c]
	for k in chain.size():
		var end: Quaternion = closed[k] if not closed.is_empty() \
			else skel.get_bone_pose_rotation(chain[k])
		skel.set_bone_pose_rotation(chain[k], (open_pose[k] as Quaternion).slerp(end, f))


## true si alguna falange del dedo [param c] (con su punta), desplazada [param r] hacia la
## palma, cruza algo.
func _finger_hits(skel: Skeleton3D, s: int, c: int, space: PhysicsDirectSpaceState3D,
		r: float) -> bool:
	var chain: PackedInt32Array = _chains[s][c]
	var n := chain.size()
	var to_world := skel.global_transform
	var previous := Vector3()
	var side := Vector3()
	for k in n + 1:
		var point: Vector3
		if k < n:
			var t := skel.get_bone_global_pose(chain[k])
			point = t.origin
			if k > 0:
				_ray.from = to_world * (previous + side * r)
				_ray.to = to_world * (point + side * r)
				if not space.intersect_ray(_ray).is_empty():
					return true
			side = (t.basis.orthonormalized() * _palmar_local[s][c][k]).normalized()
		else:
			var t := skel.get_bone_global_pose(chain[n - 1])
			point = t.origin + t.basis * _tip_local[s][c]
			_ray.from = to_world * (previous + side * r)
			_ray.to = to_world * (point + side * r)
			if not space.intersect_ray(_ray).is_empty():
				return true
		previous = point
	return false


## [param open_amount] (0..1) lleva los dedos hacia estirados y algo abiertos (gestos).
func _move_fingers(skel: Skeleton3D, s: int, axis: Vector3, open_amount := 0.0) -> void:
	var curl := Vector2()
	var hand := hands[s]
	if hand and hand.has_method("get_finger_curl"):
		curl = hand.get_finger_curl()
	else:
		var tracker := XRServer.get_tracker(TRACKERS[s]) as XRControllerTracker
		if tracker:
			var g: Variant = tracker.get_input(trigger_action)
			var r: Variant = tracker.get_input(grip_action)
			curl = Vector2(g if g is float else 0.0, r if r is float else 0.0)
	curl = curl.clamp(Vector2.ZERO, Vector2.ONE)
	open_amount = clampf(open_amount, 0.0, 1.0)
	var curves := [trigger_curl, grip_curl, thumb_curl]
	var curls := [curl.x, curl.y, curl.y]
	axis = axis.normalized()
	for e in _fingers[s]:
		# Desde la curva de reposo hasta la de cerrar; el gesto abre los dedos de más.
		var ang := lerpf(e[2], maxf(curves[e[1]], e[2]), curls[e[1]])
		ang = lerpf(ang, -deg_to_rad(6.0), open_amount)
		if absf(ang) < 1e-4:
			continue
		var i: int = e[0]
		_rotate_bone_global(skel, i, Basis(axis, ang))


## Gira el hueso [param bone] (un dedo) [param turn] en el espacio del esqueleto fijando solo su
## rotación local. Con el brazo del avatar alargado (escala no uniforme, DEC-143) la pose global
## hereda un error numérico y [code]set_bone_global_pose[/code] no la puede pasar a cuaternión:
## sale «must be normalized», el dedo cae a la identidad (salta) y el log se llena cada fotograma
## (pasaba al agarrar algo con el brazo estirado).
static func _rotate_bone_global(skel: Skeleton3D, bone: int, turn: Basis) -> void:
	var parent := skel.get_bone_parent(bone)
	var parent_basis := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	var local := parent_basis.inverse() * (turn * skel.get_bone_global_pose(bone).basis)
	skel.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
#endregion
