#-------------------------------------------------------------------------------
# gxdk_player_avatar.gd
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
class_name GXDKPlayerAvatar
extends Node3D

## GXDK Player Avatar
##
## Cómo se ve el jugador en el rig XR de GXDK: solo manos, brazos con IK o cuerpo completo
## (DEC-108).
##
## Va como hijo del [XROrigin3D] del rig de GXDK (ya viene en
## [code]body/gxdk_avatar_character_body_3d.tscn[/code]). Vale para cualquier humanoide: los
## huesos se detectan con [GXDKBoneProfile] y el frente del modelo, por los pies.[br]
## - [code]GXDK_HANDS[/code]: no hay modelo; se ven las manos de GXDK como siempre.[br]
## - [code]IK_ARMS[/code]: [member arms_scene] en un torso virtual bajo la cámara (hombros a
##   [member shoulder_drop] de los ojos, girando con la cabeza) y [GXDKArmsModifier3D].[br]
## - [code]FULL_BODY[/code]: [member body_scene] de pie en el suelo del jugador, escalado a su
##   altura de ojos; [GXDKFullBodyModifier3D] (tronco, cabeza y piernas) y después
##   [GXDKArmsModifier3D].[br]
## Fuera de [code]GXDK_HANDS[/code] las manos de GXDK se ocultan pero mantienen colisión, agarre y
## puntero ([member GXDKAvatarCollisionHand.external_representation]). Se puede cambiar de modo
## en juego con [member mode]. En el editor ([code]@tool[/code]) solo enseña el modelo en reposo;
## el modelo no tiene owner, así que no se guarda en la escena.


#region Signals
## Emitido al aplicar un modo (el que de verdad queda: sin modelo, [code]GXDK_HANDS[/code]).
signal mode_changed(mode: Mode)
## Los brazos del avatar ya están colocados en este frame (tras el IK): es el momento de leer
## [method get_forearm_frame] para montar algo encima.
signal forearms_placed
## El cuerpo completo se ha sentado ([param seated] true) o levantado ([member posture]).
signal seated_changed(seated: bool)
#endregion


#region Enums
## Cómo se ve el jugador.
enum Mode { GXDK_HANDS, IK_ARMS, FULL_BODY }
## Postura del cuerpo completo: de pie (se agacha si baja la cabeza), sentado, o según la altura
## de la cabeza respecto a la de pie.
enum Posture { STANDING, SEATED, AUTO }
#endregion


#region Constants
const GXDK_HAND_SCENES := [
	"res://addons/godot-xr-development-kit/hands/gltf/LeftHandHumanoid.gltf",
	"res://addons/godot-xr-development-kit/hands/gltf/RightHandHumanoid.gltf"]
#endregion


#region Export variables
## Cómo se ve el jugador (ver la descripción de la clase).
@export var mode := Mode.GXDK_HANDS:
	set(value):
		mode = value
		_request_rebuild()
## Modelo solo de brazos (con su esqueleto humanoide) para [code]IK_ARMS[/code].
@export var arms_scene: PackedScene:
	set(value):
		arms_scene = value
		_request_rebuild()
## Modelo de cuerpo entero (humanoide con piernas) para [code]FULL_BODY[/code].
@export var body_scene: PackedScene:
	set(value):
		body_scene = value
		_request_rebuild()
## Opcional: fija a mano qué hueso hace cada papel. Sin perfil se detectan solos.
@export var bone_profile: GXDKBoneProfile
## Cámara XR del jugador.
@export var camera_path: NodePath = ^"../XRCamera3D"
## Mano izquierda de GXDK.
@export var left_hand_path: NodePath = ^"../LeftCollisionHand"
## Mano derecha de GXDK.
@export var right_hand_path: NodePath = ^"../RightCollisionHand"
## Frente del modelo en su propio espacio. (0, 0, 0) = detectarlo por los pies (o +Z).
@export var model_forward := Vector3.ZERO
## Si el cuerpo o los brazos del avatar proyectan sombra (se puede cambiar en juego). La cabeza
## oculta de [member hide_head] también la proyecta: su malla aparte pasa a
## [constant GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY] (KIT-13). Apagado por
## defecto por el coste del pase de sombras en el Quest. Lo que el modelo trae sin sombra sigue
## sin ella.
@export var cast_shadows := false:
	set(value):
		cast_shadows = value
		if _model != null and is_instance_valid(_model):
			_apply_shadows()

@export_group("Arms")
## Distancia vertical de los ojos a los hombros (m).
@export var shoulder_drop := 0.27
## Cuánto quedan los hombros por detrás de los ojos (m).
@export var shoulder_back := 0.07
## Escala del modelo de brazos (brazos de un avatar más bajo o estilizado que el jugador).
@export_range(0.5, 2.0, 0.01) var arms_scale := 1.0:
	set(value):
		arms_scale = value
		_request_rebuild()
## Largo real del brazo del jugador, del hombro a la muñeca (m), medido con una calibración. Con
## > 0 sustituye a [member arms_scale]: el modelo se escala para que su brazo mida lo mismo y no
## haga falta estirarlo al extender el brazo del todo. 0 = usar [member arms_scale].
@export_range(0.0, 1.0, 0.005, "suffix:m") var player_arm_length := 0.0:
	set(value):
		player_arm_length = value
		_request_rebuild()
## Si [member player_arm_length] escala el modelo de brazos. Apagado, los brazos usan solo
## [member arms_scale], como el cuerpo completo: para modelos estilizados de brazo corto y mano
## grande, que no llegan al brazo real sin manos gigantes ni brazos estirados y finos (DEC-213).
@export var scale_by_arm_length := true:
	set(value):
		scale_by_arm_length = value
		_request_rebuild()
## Largo de la mano del jugador, de la muñeca a la punta del dedo corazón (m). 0 = estimarlo del
## brazo con [member hand_ratio].
@export_range(0.0, 0.3, 0.005, "suffix:m") var player_hand_length := 0.0:
	set(value):
		player_hand_length = value
		_request_rebuild()
## Mano / brazo (muñeca→punta del corazón entre hombro→muñeca) del jugador cuando no hay
## [member player_hand_length]; en un adulto ronda 0,30 (menos deja la mano más fina). Con
## escalas de brazo grandes, el modelo se escala para que la mano mida eso y el brazo y el
## antebrazo se alargan a lo largo hasta el largo pedido, sin engordar (DEC-143). 0 = escalar el
## modelo entero (manos incluidas).
@export_range(0.0, 0.5, 0.01) var hand_ratio := 0.30:
	set(value):
		hand_ratio = value
		_request_rebuild()
## Cuánto pueden alargarse como mucho el brazo y el antebrazo para dejar la mano a escala.
@export_range(1.0, 2.0, 0.01) var max_arm_lengthen := 1.6:
	set(value):
		max_arm_lengthen = value
		_request_rebuild()
## Rapidez con que el torso virtual sigue la guiñada de la cabeza (1/s).
@export var yaw_follow_speed := 6.0

@export_group("Full body")
## Escala el avatar para que sus ojos queden a la altura de los del jugador.
@export var match_eye_height := true
## Altura de los ojos del jugador (m). 0 = la que fuerce GXDK o la máxima medida en juego.
@export var player_eye_height := 0.0
## Giro de la cabeza respecto al torso a partir del cual el torso la sigue.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var torso_turn_threshold := deg_to_rad(40.0)
## Rapidez con que el torso se recentra hacia la cabeza dentro del umbral (1/s).
@export var torso_recenter_speed := 0.6
## Oculta la cabeza del avatar para que no tape la vista: sus triángulos pasan a una malla
## aparte que no se dibuja ([GXDKHeadMeshSplitter], KIT-13). El hueso no se escala.
@export var hide_head := true
## Oculta también el cuello (corte al ras de los hombros, como DEC-213): desde los ojos se veía
## por dentro al mirar abajo.
@export var hide_neck := true
## Peso medio en los huesos de cabeza (y cuello) a partir del cual un triángulo se oculta (0..1).
## Menos se lleva más piel del cuello y los hombros.
@export_range(0.05, 1.0, 0.05) var head_cut_weight := 0.5
## Capas del suelo sobre el que se apoya el cuerpo.
@export_flags_3d_physics var floor_mask := 1
## De pie, sentado o automático. En [code]AUTO[/code] se sienta cuando los ojos se quedan
## [member seated_detect_time] entre [member seated_min_ratio] y [member seated_eye_ratio] de la
## altura de pie ([member player_eye_height], la de GXDK o la máxima medida), y se levanta al
## pasar de ahí. Asiento y piernas: grupo «Seated» de [GXDKFullBodyModifier3D].
@export var posture := Posture.STANDING
## AUTO: por debajo de esta fracción de la altura de ojos de pie, sentado.
@export_range(0.5, 1.0, 0.01) var seated_eye_ratio := 0.85
## AUTO: por debajo de esta fracción, agachado (no sentado).
@export_range(0.2, 0.9, 0.01) var seated_min_ratio := 0.55
## AUTO: tiempo con la cabeza a altura de sentado antes de sentarse (s); evita sentarse al
## agacharse un momento.
@export var seated_detect_time := 1.5
## Sentado, el asiento queda fijo hasta que la cabeza se aleja de él más que esto en horizontal
## (m): inclinarse no mueve la silla.
@export var seat_recenter_distance := 0.45
#endregion


#region Private variables
var _camera: Node3D
var _hands: Array[Node3D] = [null, null]
var _model: Node3D
var _skeleton: Skeleton3D
var _body_mod: GXDKFullBodyModifier3D
var _head_meshes: Array[GeometryInstance3D] = []
var _shadow_settings := {}        # geometría -> cast_shadow que traía el modelo
var _arms_mod: GXDKArmsModifier3D
var _active_mode := Mode.GXDK_HANDS
var _model_angle := 0.0           # guiñada del frente del modelo en su espacio
var _model_shoulders := Vector3(0.0, 1.18, 0.0)
var _model_eyes := 1.45           # altura de ojos del modelo en reposo (m, espacio del modelo)
var _yaw := 0.0
var _yaw_started := false
var _auto_height := 0.0
var _scale := 1.0
var _arms_scale := 1.0            # arms_scale o la que sale de player_arm_length
var _hands_scale := 1.0           # escala del modelo de brazos (la de las manos)
var _lengthen := 1.0              # _arms_scale / _hands_scale: alargado de brazo y antebrazo
var _scale_started := false
var _seated := false
var _seated_time := 0.0
var _seat_anchor := Vector3()
var _seat_anchored := false
var _rebuild_pending := false
# Mano -> [show_hand_mesh, enable_ghost_hand] (manos que no son GXDKAvatarCollisionHand).
var _previous_meshes := {}
var _bones := {}                  # papeles del modelo actual (GXDKBoneProfile)
var _meter := 1.0                 # un metro del modelo en espacio del esqueleto
# Por lado: PackedVector2Array (t de la muñeca 0 al codo 1, radio en m del modelo); vacío = sin
# medir.
var _forearm_radii: Array = []
#endregion


#region Public functions
## Modelo activo (null en [code]GXDK_HANDS[/code]).
func get_model() -> Node3D:
	return _model


## Esqueleto del modelo activo (null en [code]GXDK_HANDS[/code]).
func get_skeleton() -> Skeleton3D:
	return _skeleton


## Gesto breve de la mano del avatar ([param side]: 0 izquierda, 1 derecha):
## [code]&"recoil"[/code] (retroceso con la palma abierta; [param strength] 0..1) o
## [code]&"press"[/code] (palma abierta apoyada). Sin brazos no hace nada.
func gesture(side: int, type: StringName, strength := 0.0) -> void:
	if _arms_mod != null and is_instance_valid(_arms_mod):
		_arms_mod.gesture(side, type, strength)


## Escala del largo de los brazos en [code]IK_ARMS[/code] (la calibrada si hay
## [member player_arm_length]).
func get_arms_scale() -> float:
	return _arms_scale


## Marco del antebrazo [param side] (0 izquierda, 1 derecha) en el mundo, o null sin brazos:
## origen en la muñeca, -Z del codo hacia la muñeca y +Y hacia el dorso de la mano, siguiendo el
## giro del antebrazo. Sirve para montar piezas sobre el brazal (DEC-144).
func get_forearm_frame(side: int) -> Variant:
	if _arms_mod == null or not is_instance_valid(_arms_mod) or _skeleton == null:
		return null
	var m: Variant = _arms_mod.get_forearm_frame(side)
	if m == null:
		return null
	var g := _skeleton.global_transform * (m as Transform3D)
	return Transform3D(g.basis.orthonormalized(), g.origin)


## Marco de la palma del avatar [param side] (0 izquierda, 1 derecha) en el mundo, o null sin
## brazos: origen en el centro de la palma, Y hacia los dedos y X hacia el índice, como
## [method GXDKAvatarCollisionHand.get_palm_frame], pero con los gestos del avatar (el
## retroceso). Sirve para montar piezas que envuelven la mano (DEC-208).
func get_hand_frame(side: int) -> Variant:
	if _arms_mod == null or not is_instance_valid(_arms_mod) or _skeleton == null:
		return null
	var m: Variant = _arms_mod.get_hand_frame(side)
	if m == null:
		return null
	var g := _skeleton.global_transform * (m as Transform3D)
	return Transform3D(g.basis.orthonormalized(), g.origin)


## Codo [param side] (0 izquierda, 1 derecha) en el mundo, del último IK, o null sin brazos. Con
## [method get_forearm_frame] da el segmento codo→muñeca (lo usa [GXDKForearmCollision]).
func get_elbow(side: int) -> Variant:
	if _arms_mod == null or not is_instance_valid(_arms_mod) or _skeleton == null:
		return null
	var c: Variant = _arms_mod.get_elbow(side)
	if c == null:
		return null
	return _skeleton.global_transform * (c as Vector3)


## Grosor del antebrazo [param side] (0 izquierda, 1 derecha) del avatar, en m del mundo: radio
## alrededor del eje codo→muñeca que no supera la fracción [param percentile] de los vértices del
## antebrazo entre la muñeca y [param up_to] (0 la muñeca, 1 el codo). Se mide una vez en la pose
## de reposo, con los vértices cuyo hueso de más peso es el antebrazo (o un hueso suyo que no sea
## la mano); el alargado de DEC-143 no cambia el radio. 0 sin brazos o sin malla con huesos.
## Sirve para que una pieza que envuelve el antebrazo lo tape entero (DEC-208).
func get_forearm_radius(side: int, up_to := 1.0, percentile := 0.9) -> float:
	if _skeleton == null or not is_instance_valid(_skeleton) or side < 0 or side > 1:
		return 0.0
	if _forearm_radii.is_empty():
		_forearm_radii = [_measure_forearm("_l"), _measure_forearm("_r")]
	var radii: Array[float] = []
	for v in (_forearm_radii[side] as PackedVector2Array):
		if v.x >= 0.0 and v.x <= up_to:
			radii.append(v.y)
	if radii.is_empty():
		return 0.0
	radii.sort()
	return radii[clampi(int(radii.size() * percentile), 0, radii.size() - 1)] * get_model_scale()


## Escala con que se ve el modelo en el mundo (en [code]IK_ARMS[/code] la de las manos; en
## [code]FULL_BODY[/code] la que lo ajusta a la altura del jugador).
func get_model_scale() -> float:
	if _active_mode == Mode.IK_ARMS:
		return _hands_scale
	if _active_mode == Mode.FULL_BODY:
		return _scale
	return 1.0


## Geometrías de la cabeza oculta en [code]FULL_BODY[/code] con [member hide_head] (vacío si no
## hay): ni la cámara XR ni otra cámara las dibuja.
func get_head_meshes() -> Array[GeometryInstance3D]:
	return _head_meshes.duplicate()


## True si el cuerpo completo está sentado ([member posture]).
func is_seated() -> bool:
	return _seated and _active_mode == Mode.FULL_BODY


## Escala del modelo de brazos en [code]IK_ARMS[/code] (la de las manos); el resto hasta
## [method get_arms_scale] es alargado de brazo y antebrazo.
func get_hands_scale() -> float:
	return _hands_scale
#endregion


#region Private functions
func _ready() -> void:
	_request_rebuild()


func _process(delta: float) -> void:
	if _model and _camera:
		_place(delta)


func _request_rebuild() -> void:
	if not is_inside_tree() or _rebuild_pending:
		return
	_rebuild_pending = true
	# Diferido: las manos de GXDK crean su esqueleto en su _ready.
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_pending = false
	if _model:
		_model.queue_free()
		_model = null
	_skeleton = null
	_body_mod = null
	_arms_mod = null
	_head_meshes = []
	_shadow_settings = {}
	_yaw_started = false
	_scale_started = false
	_arms_scale = arms_scale
	_hands_scale = arms_scale
	_lengthen = 1.0
	_bones = {}
	_forearm_radii = []
	_camera = get_node_or_null(camera_path)
	_hands = [get_node_or_null(left_hand_path), get_node_or_null(right_hand_path)]

	_active_mode = mode
	var scene: PackedScene = arms_scene if mode == Mode.IK_ARMS \
		else (body_scene if mode == Mode.FULL_BODY else null)
	if mode != Mode.GXDK_HANDS and not scene:
		push_warning("GXDKPlayerAvatar: falta el modelo para %s; se usan las manos de GXDK"
			% Mode.keys()[mode])
		_active_mode = Mode.GXDK_HANDS
	if not Engine.is_editor_hint():
		for h in _hands:
			_use_gxdk_hand(h, _active_mode == Mode.GXDK_HANDS)
	else:
		# En el editor se ve lo mismo que en juego: con brazos o cuerpo no salen las manos de
		# GXDK (sin cambiar propiedades que se guardarían en la escena).
		for h in _hands:
			if h != null and h.has_method("preview_external"):
				h.preview_external(_active_mode != Mode.GXDK_HANDS)
	if _active_mode == Mode.GXDK_HANDS:
		mode_changed.emit(_active_mode)
		return

	_model = scene.instantiate()
	add_child(_model)
	_skeleton = _find_skeleton(_model)
	if not _skeleton:
		push_error("GXDKPlayerAvatar: el modelo no tiene Skeleton3D")
		_apply_shadows()
		return
	var bones := bone_profile.resolve(_skeleton) if bone_profile \
		else GXDKBoneProfile.detect(_skeleton)
	# Del espacio del esqueleto al del modelo (el esqueleto puede venir girado o escalado).
	var rel := _relative(_model, _skeleton)
	var meter := 1.0 / maxf(rel.basis.get_scale().x, 1e-6)
	_bones = bones
	_meter = meter
	var rest := func(role: String) -> Vector3:
		return rel * _skeleton.get_bone_global_rest(bones[role]).origin
	var forward := model_forward
	if forward == Vector3.ZERO:
		forward = Vector3.BACK
		if bones.has("foot_l") and bones.has("toes_l"):
			var f: Vector3 = rest.call("toes_l") - rest.call("foot_l")
			f.y = 0.0
			if f.length_squared() > 1e-6:
				forward = f
	forward.y = 0.0
	forward = forward.normalized()
	_model_angle = atan2(forward.x, forward.z)
	if bones.has("upper_arm_l") and bones.has("upper_arm_r"):
		_model_shoulders = (rest.call("upper_arm_l") + rest.call("upper_arm_r")) * 0.5
	if player_arm_length > 0.0 and scale_by_arm_length:
		var model_length := _model_arm_length(bones) / meter
		if model_length > 0.0:
			_arms_scale = clampf(player_arm_length / model_length, 0.5, 2.0)
	_hands_scale = _arms_scale
	if _active_mode == Mode.IK_ARMS:
		_split_scale(bones, meter)
	var to_skeleton := rel.basis.inverse()
	var forward_s := (to_skeleton * forward).normalized()
	var up_s := (to_skeleton * Vector3.UP).normalized()

	if _active_mode == Mode.FULL_BODY:
		_body_mod = GXDKFullBodyModifier3D.new()
		_body_mod.name = "GXDKFullBodyModifier3D"
		_body_mod.floor_mask = floor_mask
		_body_mod.camera = _camera
		_body_mod.seated = _seated
		_seat_anchored = false
		_body_mod.exclude = _excluded_rids()
		_body_mod.configure(_skeleton, bones, forward_s, up_s, meter)
		_model_eyes = _body_mod.rest_eye_height(_skeleton) / meter
	if Engine.is_editor_hint():
		if _body_mod:
			_body_mod.free()
			_body_mod = null
		_apply_shadows()
		_place(0.0)
		return
	if _body_mod:
		_skeleton.add_child(_body_mod)
		if hide_head:
			_hide_head(bones)

	var references: Array[Transform3D] = [Transform3D(), Transform3D()]
	for s in 2:
		var h := _hands[s]
		if h is GXDKAvatarCollisionHand:
			references[s] = (h as GXDKAvatarCollisionHand).get_palm_frame()
		else:
			var hand_scene: PackedScene = h.alternative_hand_scene \
				if h and "alternative_hand_scene" in h and h.alternative_hand_scene \
				else load(GXDK_HAND_SCENES[s])
			references[s] = GXDKAvatarCollisionHand.palm_frame_from_scene(hand_scene, s)
	_arms_mod = GXDKArmsModifier3D.new()
	_arms_mod.name = "GXDKArmsModifier3D"
	_arms_mod.hands = _hands
	_arms_mod.lengthen = _lengthen if _active_mode == Mode.IK_ARMS else 1.0
	# Los desplazamientos del IK van en metros del mundo: con los brazos escalados, un metro del
	# mundo es menos espacio del esqueleto.
	var arms_meter := meter / _hands_scale if _active_mode == Mode.IK_ARMS else meter
	_arms_mod.configure(_skeleton, bones, references, forward_s, up_s, arms_meter)
	_skeleton.add_child(_arms_mod)
	if _arms_mod.has_signal(&"modification_processed"):
		_arms_mod.connect(&"modification_processed", forearms_placed.emit)
	_apply_shadows()
	mode_changed.emit(_active_mode)


func _place(delta: float) -> void:
	if not _camera:
		return
	var head_yaw := _yaw_of(_camera.global_basis, Vector3.UP)
	if _active_mode == Mode.IK_ARMS:
		if not _yaw_started or delta == 0.0:
			_yaw = head_yaw
			_yaw_started = true
		else:
			_yaw = lerp_angle(_yaw, head_yaw, 1.0 - exp(-yaw_follow_speed * delta))
		var torso := Basis(Vector3.UP, _yaw)
		var base := (torso * Basis(Vector3.UP, PI - _model_angle)).scaled(Vector3.ONE * _hands_scale)
		var shoulders := _camera.global_position \
			+ torso * Vector3(0.0, -shoulder_drop, shoulder_back)
		# Se mueve el modelo y no este nodo para no ensuciar la escena en el editor.
		_model.global_transform = Transform3D(base, shoulders - base * _model_shoulders)
		return

	# Cuerpo completo: en el marco del jugador (CharacterBody3D), de pie en su suelo.
	var frame := _player_frame()
	var cam := frame.affine_inverse() * _camera.global_transform
	head_yaw = _yaw_of(cam.basis, Vector3.UP)
	if not _yaw_started or delta == 0.0:
		_yaw = head_yaw
		_yaw_started = true
	else:
		var dif := angle_difference(_yaw, head_yaw)
		if absf(dif) > torso_turn_threshold:
			_yaw += dif - signf(dif) * torso_turn_threshold
		_yaw = lerp_angle(_yaw, head_yaw, 1.0 - exp(-torso_recenter_speed * delta))
	# Suelo real bajo la cámara (el cuerpo de GXDK puede flotar o hundirse unos cm).
	var floor_y := _floor_below(frame, cam.origin)
	if not Engine.is_editor_hint():
		if cam.origin.y - floor_y > 0.5 and not _seated:
			_auto_height = maxf(_auto_height, cam.origin.y - floor_y)
		_update_posture(cam.origin.y - floor_y, delta)
	if match_eye_height and not Engine.is_editor_hint():
		var h := _standing_eye_height()
		if h > 0.0 and _model_eyes > 0.0:
			var target := clampf(h / _model_eyes, 0.8, 1.3)
			_scale = target if not _scale_started \
				else lerpf(_scale, target, 1.0 - exp(-2.0 * delta))
			_scale_started = true
	var torso := Basis(Vector3.UP, _yaw)
	var base := (torso * Basis(Vector3.UP, PI - _model_angle)).scaled(Vector3.ONE * _scale)
	var pos := Vector3(cam.origin.x, floor_y, cam.origin.z) \
		- torso * Vector3(0.0, 0.0, -0.1 * _scale)
	if _seated:
		# El asiento no se mueve al inclinarse: solo si la cabeza se va lejos. Se guarda en el
		# espacio del XROrigin3D, porque GXDK mueve el cuerpo del jugador bajo la cabeza.
		var to_origin := _origin_frame().affine_inverse() * frame
		var here := to_origin * pos
		if not _seat_anchored or Vector2(here.x - _seat_anchor.x, here.z - _seat_anchor.z) \
				.length() > seat_recenter_distance:
			_seat_anchor = here
			_seat_anchored = true
		var seat := to_origin.affine_inverse() * _seat_anchor
		pos = Vector3(seat.x, floor_y, seat.z)
	_model.global_transform = frame * Transform3D(base, pos)


## Marco del padre (el XROrigin3D) en el mundo.
func _origin_frame() -> Transform3D:
	var p := get_parent() as Node3D
	return p.global_transform.orthonormalized() if p else Transform3D()


## Altura de ojos del jugador de pie (m): [member player_eye_height], la que fuerza GXDK o la
## máxima medida de pie (0 si no se sabe).
func _standing_eye_height() -> float:
	if player_eye_height > 0.0:
		return player_eye_height
	var h := _gxdk_eye_height()
	return h if h > 0.0 else _auto_height


## Decide si el cuerpo va sentado ([member posture]) con los ojos a [param eye] m del suelo.
func _update_posture(eye: float, delta: float) -> void:
	var want := false
	if posture == Posture.SEATED:
		want = true
	elif posture == Posture.AUTO:
		var standing := _standing_eye_height()
		var r := eye / standing if standing > 0.0 else 1.0
		if _seated:
			# Con margen, para no levantarse y sentarse en el borde.
			want = r < seated_eye_ratio + 0.05 and r > seated_min_ratio - 0.05
		else:
			var low := r < seated_eye_ratio and r > seated_min_ratio
			_seated_time = _seated_time + delta if low else 0.0
			want = _seated_time >= seated_detect_time
	if want == _seated:
		return
	_seated = want
	_seated_time = 0.0
	_seat_anchored = false
	if _body_mod != null and is_instance_valid(_body_mod):
		_body_mod.seated = want
	seated_changed.emit(want)


## Separa la cabeza (y el cuello) del modelo en mallas aparte y las apaga (KIT-13).
func _hide_head(bones: Dictionary) -> void:
	var hidden := GXDKHeadMeshSplitter.head_bones(_skeleton, bones, hide_neck)
	_head_meshes = GXDKHeadMeshSplitter.split(_model, _skeleton, hidden, head_cut_weight)
	if _head_meshes.is_empty():
		push_warning("GXDKPlayerAvatar: no hay malla de cabeza que ocultar en %s"
			% body_scene.resource_path)


## Sombras del modelo según [member cast_shadows]. La cabeza oculta no se dibuja nunca: sin
## sombras se apaga y con sombras queda solo para el pase de sombras (KIT-13).
func _apply_shadows() -> void:
	for n in _model.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not _shadow_settings.has(g):
			_shadow_settings[g] = g.cast_shadow
		var original: int = _shadow_settings[g]
		var casts := cast_shadows and original != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _head_meshes.has(g):
			g.visible = casts
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if casts \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			g.cast_shadow = original as GeometryInstance3D.ShadowCastingSetting if cast_shadows \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Largo medio hombro→muñeca de los dos brazos del modelo, en espacio del esqueleto (0 si no
## tiene brazos).
func _model_arm_length(bones: Dictionary) -> float:
	var total := 0.0
	var n := 0
	for suffix in ["_l", "_r"]:
		if bones.has("upper_arm" + suffix) and bones.has("lower_arm" + suffix) \
				and bones.has("hand" + suffix):
			var l := GXDKTwoBoneIK.lengths(_skeleton, bones["upper_arm" + suffix],
				bones["lower_arm" + suffix], bones["hand" + suffix])
			total += l.x + l.y
			n += 1
	return total / n if n > 0 else 0.0


## (t, radio) de cada vértice del antebrazo [param suffix] en reposo: t de la muñeca (0) al codo
## (1) y radio en m del modelo.
func _measure_forearm(suffix: String) -> PackedVector2Array:
	var points := PackedVector2Array()
	if not _bones.has("lower_arm" + suffix) or not _bones.has("hand" + suffix):
		return points
	var lower_arm: int = _bones["lower_arm" + suffix]
	var hand_bone: int = _bones["hand" + suffix]
	var elbow := _skeleton.get_bone_global_rest(lower_arm).origin
	var axis := _skeleton.get_bone_global_rest(hand_bone).origin - elbow
	var length := axis.length()
	if length < 1e-6:
		return points
	axis /= length
	# Huesos del antebrazo: él y los que cuelgan de él sin pasar por la mano (giro del antebrazo).
	var of_forearm := {}
	for b in _skeleton.get_bone_count():
		var p := b
		while p >= 0 and p != hand_bone and p != lower_arm:
			p = _skeleton.get_bone_parent(p)
		of_forearm[b] = p == lower_arm
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		var skin := (mi as MeshInstance3D).skin
		if mesh == null:
			continue
		var to_skeleton := _skeleton.global_transform.affine_inverse() \
			* (mi as MeshInstance3D).global_transform if mi.is_inside_tree() \
			else _relative(_model, _skeleton).affine_inverse() * _relative(_model, mi as Node3D)
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if arr[Mesh.ARRAY_BONES] == null or vs.is_empty():
				continue
			var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var k := bo.size() / vs.size()
			for i in vs.size():
				var best := -1
				var weight := 0.0
				for j in k:
					if we[i * k + j] > weight:
						weight = we[i * k + j]
						best = bo[i * k + j]
				if best < 0:
					continue
				var bone := best
				var q: Vector3
				if skin != null and best < skin.get_bind_count():
					bone = skin.get_bind_bone(best)
					if bone < 0:
						bone = _skeleton.find_bone(skin.get_bind_name(best))
					if bone < 0 or not of_forearm.get(bone, false):
						continue
					q = _skeleton.get_bone_global_rest(bone) * skin.get_bind_pose(best) * vs[i]
				else:
					if not of_forearm.get(bone, false):
						continue
					q = to_skeleton * vs[i]
				var t := (q - elbow).dot(axis)
				points.append(Vector2(1.0 - t / length, ((q - elbow) - axis * t).length() / _meter))
	return points


## Reparte [code]_arms_scale[/code] entre la escala del modelo (que fija el tamaño de las manos) y
## un alargado a lo largo del brazo y el antebrazo, para que unas manos grandes en el modelo, o un
## brazo calibrado largo, no dejen manos gigantes (DEC-143).
func _split_scale(bones: Dictionary, meter: float) -> void:
	if hand_ratio <= 0.0 and player_hand_length <= 0.0:
		return
	var model_hand := _model_hand_length(bones) / meter
	var model_arm := _model_arm_length(bones) / meter
	if model_hand <= 0.0 or model_arm <= 0.0:
		return
	var target := player_hand_length
	if target <= 0.0:
		target = model_arm * _arms_scale * hand_ratio
	_hands_scale = clampf(target / model_hand, _arms_scale / maxf(max_arm_lengthen, 1.0),
		_arms_scale)
	_lengthen = _arms_scale / _hands_scale


## Largo medio muñeca→punta del dedo corazón (la última falange se toma igual que la del medio),
## en espacio del esqueleto (0 si faltan los huesos).
func _model_hand_length(bones: Dictionary) -> float:
	var total := 0.0
	var n := 0
	for suffix in ["_l", "_r"]:
		if bones.has("hand" + suffix) and bones.has("middle" + suffix + "2") \
				and bones.has("middle" + suffix + "3"):
			var m := _skeleton.get_bone_global_rest(bones["hand" + suffix]).origin
			var c2 := _skeleton.get_bone_global_rest(bones["middle" + suffix + "2"]).origin
			var c3 := _skeleton.get_bone_global_rest(bones["middle" + suffix + "3"]).origin
			total += m.distance_to(c3 + (c3 - c2))
			n += 1
	return total / n if n > 0 else 0.0


## Guiñada de una base (hacia dónde mira -Z) alrededor de [param up], como ángulo de
## [code]Basis(UP, a)[/code].
func _yaw_of(b: Basis, up: Vector3) -> float:
	var f := -b.z
	f -= up * up.dot(f)
	if f.length_squared() < 1e-6:
		f = b.y if b.y.dot(up) < 0.0 else -b.y   # mirando arriba o abajo: vale la coronilla
		f -= up * up.dot(f)
	return atan2(-f.x, -f.z)


## Altura de ojos que fuerza [GXDKPhysicalMovementHandler] (0 si deja la altura física).
func _gxdk_eye_height() -> float:
	var origin := get_parent()
	if not origin:
		return 0.0
	for n in origin.get_children():
		if n is GXDKPhysicalMovementHandler:
			return maxf((n as GXDKPhysicalMovementHandler).player_target_eye_height, 0.0)
	return 0.0


## Altura del suelo bajo [param cam_local] en el marco del jugador (0 si no hay suelo cerca).
func _floor_below(frame: Transform3D, cam_local: Vector3) -> float:
	if Engine.is_editor_hint() or not is_inside_tree():
		return 0.0
	var from := frame * cam_local
	var to := frame * Vector3(cam_local.x, -0.6, cam_local.z)
	var q := PhysicsRayQueryParameters3D.create(from, to, floor_mask, _excluded_rids())
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return (frame.affine_inverse() * (hit.position as Vector3)).y


func _player_frame() -> Transform3D:
	var n := get_parent()
	while n:
		if n is CharacterBody3D or n is RigidBody3D:
			return (n as Node3D).global_transform.orthonormalized()
		n = n.get_parent()
	var p := get_parent() as Node3D
	return p.global_transform.orthonormalized() if p else Transform3D()


func _excluded_rids() -> Array[RID]:
	var rids: Array[RID] = []
	var n := get_parent()
	while n:
		if n is CollisionObject3D:
			rids.append((n as CollisionObject3D).get_rid())
			break
		n = n.get_parent()
	for h in _hands:
		if h is CollisionObject3D:
			rids.append((h as CollisionObject3D).get_rid())
	return rids


func _use_gxdk_hand(hand: Node3D, use: bool) -> void:
	if not hand:
		return
	if hand is GXDKAvatarCollisionHand:
		(hand as GXDKAvatarCollisionHand).external_representation = not use
		return
	if not "show_hand_mesh" in hand:
		return
	if not use and not _previous_meshes.has(hand):
		_previous_meshes[hand] = [hand.show_hand_mesh, hand.enable_ghost_hand]
		hand.show_hand_mesh = false
		hand.enable_ghost_hand = false
	elif use and _previous_meshes.has(hand):
		hand.show_hand_mesh = _previous_meshes[hand][0]
		hand.enable_ghost_hand = _previous_meshes[hand][1]
		_previous_meshes.erase(hand)


static func _relative(ancestor: Node, node: Node3D) -> Transform3D:
	var t := Transform3D()
	var n: Node = node
	while n and n != ancestor:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null
#endregion
