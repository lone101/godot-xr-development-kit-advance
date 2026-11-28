#-------------------------------------------------------------------------------
# gxdk_full_body_modifier3d.gd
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

class_name GXDKFullBodyModifier3D
extends SkeletonModifier3D

## GXDK Full Body Modifier
##
## Cuerpo completo de cualquier humanoide en primera persona (DEC-108).
##
## Va como hijo del [Skeleton3D] del avatar, antes de [GXDKArmsModifier3D] (lo crea
## [GXDKPlayerAvatar], que pone la raíz del modelo en el suelo bajo la cabeza y con la guiñada
## del torso). Cada frame, en espacio del esqueleto:[br]
## 1. Cabeza en la pose de la cámara (los ojos en [member eye_offset]), caderas bajo la cabeza
##    (bajan si el jugador se agacha) y columna y cuello doblados para llegar a ella, con parte
##    del giro de la cabeza repartido por el tronco.[br]
## 2. Piernas con [GXDKTwoBoneIK] hacia pies plantados en el suelo (rayo hacia abajo). Un pie da
##    un paso cuando el cuerpo se aleja de él o gira demasiado, y nunca los dos a la vez. Sin
##    suelo debajo (vuelo, caída) las piernas cuelgan en reposo.[br]
## 3. Sentado ([member seated], lo decide [GXDKPlayerAvatar]): caderas en el asiento con el
##    tronco hacia la cabeza, muslos hacia delante y pies en el suelo delante de las rodillas.[br]
## La cabeza no se toca: la oculta [GXDKPlayerAvatar] separando su malla
## ([GXDKHeadMeshSplitter], KIT-13), no escalando el hueso.


#region Export variables
## Ojos respecto al hueso de la cabeza en reposo, en metros y en el marco del avatar
## (x = izquierda, y = arriba, z = adelante).
@export var eye_offset := Vector3(0.0, 0.08, 0.09)
## Cuánto de la inclinación de la cabeza absorbe la columna en vez de mover las caderas (0..1).
@export_range(0.0, 1.0, 0.05) var tilt_share := 0.6
## Parte del giro de la cabeza respecto al torso que se reparte por la columna.
@export_range(0.0, 1.0, 0.05) var spine_twist := 0.4

@export_group("Legs")
## Capas del suelo sobre el que se plantan los pies.
@export_flags_3d_physics var floor_mask := 1
## Distancia (m) entre el pie y su sitio ideal a partir de la cual da un paso.
@export var step_threshold := 0.22
## Giro del cuerpo respecto al pie a partir del cual da un paso.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var foot_turn_threshold := deg_to_rad(35.0)
## Duración de un paso (s).
@export var step_duration := 0.22
## Altura a la que se levanta el pie en un paso (m).
@export var step_height := 0.07
## Separación entre los pies al estar de pie (m), sea cual sea la del modelo en reposo.
@export var stance_width := 0.22
## Hacia dónde apunta la rodilla en el marco del avatar (x = fuera, y = arriba, z = adelante).
@export var knee_direction := Vector3(0.12, 0.0, 1.0)

@export_group("Seated")
## Altura del asiento sobre el suelo (m). 0 = deducirla de la cabeza: las caderas quedan bajo los
## ojos con el tronco erguido (la más alta desde que se sentó, para que inclinarse no las baje).
@export var seat_height := 0.0
## Cuánto pueden deslizarse las caderas por el asiento para que la cabeza llegue a la cámara (m).
@export var seat_slide := 0.12
## Separación de las rodillas sentado (m).
@export var seated_knee_width := 0.24
## Cuánto adelanta el pie a la rodilla sentado (m).
@export var seated_foot_forward := 0.06
#endregion


#region Public variables
## Cámara XR (la asigna [GXDKPlayerAvatar]).
var camera: Node3D
## Cuerpos que el rayo del suelo ignora (el jugador y sus manos).
var exclude: Array[RID] = []
## Sentado: caderas en el asiento y piernas dobladas delante (lo pone [GXDKPlayerAvatar]). Al
## cambiar se vuelve a medir el asiento y los pies se vuelven a plantar.
var seated := false:
	set(value):
		if value != seated:
			_seat_level = -INF
			for f: Dictionary in _feet:
				f["planted"] = false
		seated = value
#endregion


#region Private variables
var _ready_to_pose := false
var _bones := {}
var _up := Vector3.UP
var _forward := Vector3.BACK
var _left := Vector3.RIGHT
var _meter := 1.0                # metros -> unidades del esqueleto
var _spine: Array[int] = []      # de las caderas (excluidas) a la cabeza (excluida)
var _legs := [false, false]
var _leg_length: Array[Vector2] = [Vector2(), Vector2()]
var _feet := [{}, {}]
var _last_us := 0
var _knee_height := 0.0          # rodillas en reposo sobre el suelo (unidades del esqueleto)
var _seat_level := -INF          # caderas sentado sobre el suelo (unidades del esqueleto)
#endregion


#region Public functions
## [param bones]: papel -> índice ([method GXDKBoneProfile.resolve]). [param forward] y
## [param up]: del avatar, en el espacio del esqueleto. [param meter]: un metro en unidades del
## esqueleto.
func configure(skel: Skeleton3D, bones: Dictionary, forward: Vector3, up: Vector3,
		meter: float) -> void:
	_bones = bones
	_up = up.normalized()
	_forward = forward.normalized()
	_left = _up.cross(_forward).normalized()
	_meter = meter
	if not _bones.has("hips") or not _bones.has("head"):
		push_warning("GXDKFullBodyModifier3D: el esqueleto no tiene caderas o cabeza")
		return
	_spine.clear()
	for p in ["spine", "chest", "upper_chest", "neck"]:
		if _bones.has(p):
			_spine.append(_bones[p])
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		_legs[s] = _bones.has("upper_leg" + suffix) and _bones.has("lower_leg" + suffix) \
			and _bones.has("foot" + suffix)
		if _legs[s]:
			_leg_length[s] = GXDKTwoBoneIK.lengths(skel, _bones["upper_leg" + suffix],
				_bones["lower_leg" + suffix], _bones["foot" + suffix])
		_feet[s] = {"planted": false, "pos": Vector3(), "yaw": 0.0, "t": 1.0, "wait": 0.0,
			"from": Vector3(), "to": Vector3()}
	var knees: Array[float] = []
	for suffix in ["_l", "_r"]:
		if _bones.has("lower_leg" + suffix):
			knees.append(_up.dot(skel.get_bone_global_rest(_bones["lower_leg" + suffix]).origin))
	_knee_height = (knees[0] + knees[-1]) * 0.5 if not knees.is_empty() \
		else 0.5 * _up.dot(skel.get_bone_global_rest(_bones["hips"]).origin)
	_ready_to_pose = true


## Altura de los ojos del avatar en reposo sobre la raíz, en unidades del esqueleto.
func rest_eye_height(skel: Skeleton3D) -> float:
	if not _bones.has("head"):
		return 0.0
	var head := skel.get_bone_global_rest(_bones["head"]).origin
	var floor_level := 0.0
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		if _bones.has("foot" + suffix):
			floor_level = minf(floor_level,
				_up.dot(skel.get_bone_global_rest(_bones["foot" + suffix]).origin))
	return _up.dot(head) + eye_offset.y * _meter - floor_level
#endregion


#region Private functions
func _process_modification() -> void:
	var skel := get_skeleton()
	if not _ready_to_pose or not skel or not camera or not camera.is_inside_tree():
		return
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_us) / 1e6, 0.0, 0.1) if _last_us > 0 else 0.0
	_last_us = now

	var inv := skel.global_transform.affine_inverse()
	var cam := inv * camera.global_transform
	var cam_b := cam.basis.orthonormalized()
	# Giro que lleva el avatar en reposo (mirando a _forward) a mirar como la cámara (-Z).
	var turn := Basis(Quaternion(_forward, -cam_b.z)) if _forward.dot(-cam_b.z) > -0.999 \
		else Basis(_up, PI)
	turn = _align_up(turn, cam_b.y)
	var eye_frame := eye_offset.x * _left + eye_offset.y * _up + eye_offset.z * _forward
	var head_target := cam.origin - turn * (eye_frame * _meter)

	# 1. Tronco: dos pasadas para que la cabeza acabe donde está la cámara.
	var hips_rest := skel.get_bone_global_rest(_bones["hips"])
	var head_rest := skel.get_bone_global_rest(_bones["head"]).origin
	var d_rest := head_rest - hips_rest.origin
	var hips := head_target - d_rest
	var vertical := _up * _up.dot(hips - hips_rest.origin)
	var horizontal := (hips - hips_rest.origin) - vertical
	hips = hips_rest.origin + horizontal * (1.0 - tilt_share) \
		+ _up * minf(_up.dot(vertical), 0.02 * _meter)
	var relative_yaw := _yaw_around(turn, _up)
	if seated:
		hips = _seated_hips(skel, hips_rest, d_rest, head_target, relative_yaw)
	else:
		for _pass in 2:
			var head_now := _pose_torso(skel, hips, hips_rest.basis, head_target, relative_yaw)
			var error := head_target - head_now
			# Solo se corrige en horizontal y hacia abajo: con las piernas estiradas, no sube más.
			var ev := _up * minf(_up.dot(error), 0.0)
			hips += error - _up * _up.dot(error) + ev
	var head_pos := _pose_torso(skel, hips, hips_rest.basis, head_target, relative_yaw)
	var head_b := turn * skel.get_bone_global_rest(_bones["head"]).basis.orthonormalized()
	skel.set_bone_global_pose(_bones["head"], Transform3D(head_b, head_pos))

	# 2. Piernas.
	for s in 2:
		if not _legs[s]:
			continue
		if seated:
			_pose_seated_leg(skel, s)
		else:
			_pose_leg(skel, s, hips, dt)


## Caderas sentado: en el asiento, bajo la cabeza con el tronco erguido, y deslizándose hasta
## [member seat_slide] para que la cabeza llegue a la cámara. Solo suben (medio de pie), nunca
## bajan del asiento.
func _seated_hips(skel: Skeleton3D, hips_rest: Transform3D, d_rest: Vector3,
		head_target: Vector3, relative_yaw: float) -> Vector3:
	if seat_height > 0.0:
		_seat_level = seat_height / maxf(skel.global_transform.basis.get_scale().x, 1e-6)
	else:
		_seat_level = maxf(_seat_level, _up.dot(head_target - d_rest))
	var level := clampf(_seat_level, _knee_height * 0.7, _knee_height * 1.6)
	var seat := hips_rest.origin + _up * (level - _up.dot(hips_rest.origin))
	var hips := seat
	for _pass in 2:
		var head_now := _pose_torso(skel, hips, hips_rest.basis, head_target, relative_yaw)
		var error := head_target - head_now
		hips += error - _up * _up.dot(error) + _up * maxf(_up.dot(error), 0.0)
		var off := hips - seat
		var rise := maxf(_up.dot(off), 0.0)
		var slide := (off - _up * _up.dot(off)).limit_length(seat_slide * _meter)
		hips = seat + slide + _up * rise
	return hips


## Pierna sentada: muslo hacia delante desde la cadera y pie en el suelo delante de la rodilla.
func _pose_seated_leg(skel: Skeleton3D, s: int) -> void:
	var suffix := "_l" if s == 0 else "_r"
	var upper_leg: int = _bones["upper_leg" + suffix]
	var foot: int = _bones["foot" + suffix]
	var foot_rest := skel.get_bone_global_rest(foot)
	var outward := _left * (1.0 if s == 0 else -1.0)
	var root := skel.get_bone_global_pose(upper_leg).origin
	var hips := skel.get_bone_global_pose(_bones["hips"]).origin
	# Rodilla delante de la cadera, a la altura de la cadera y con las rodillas separadas.
	var knee := root + _forward * _leg_length[s].x
	knee += outward * (0.5 * seated_knee_width * _meter - _left.dot(knee - hips) \
		* (1.0 if s == 0 else -1.0))
	var ankle_height := _up.dot(foot_rest.origin)
	var target := knee + _forward * seated_foot_forward * _meter
	target += _up * (ankle_height - _up.dot(target))
	# El suelo real, si lo hay a menos de medio metro de la planta del modelo.
	var g_skel := skel.global_transform
	var up_g := (g_skel.basis * _up).normalized()
	var sc := g_skel.basis.get_scale().x
	var from_g := g_skel * (target + _up * (_up.dot(knee) - _up.dot(target)))
	var hit := _ray(skel, from_g, g_skel * target - up_g * 0.5)
	if not hit.is_empty():
		target = g_skel.affine_inverse() * ((hit.position as Vector3) + up_g * ankle_height * sc)
	(_feet[s] as Dictionary)["planted"] = false
	var pole := _forward + _up * 0.2 + outward * knee_direction.x
	GXDKTwoBoneIK.solve(skel, upper_leg, _bones["lower_leg" + suffix], foot, _leg_length[s],
		target, pole, false)
	_orient_foot(skel, foot, foot_rest, 0.0)


## Pone caderas y columna; devuelve dónde queda el hueso de la cabeza.
func _pose_torso(skel: Skeleton3D, hips: Vector3, hips_b: Basis, head_target: Vector3,
		relative_yaw: float) -> Vector3:
	skel.set_bone_global_pose(_bones["hips"], Transform3D(hips_b, hips))
	for i in _spine:
		skel.set_bone_pose_rotation(i, skel.get_bone_rest(i).basis.get_rotation_quaternion())
	var head_now := skel.get_bone_global_pose(_bones["head"]).origin
	var from := (head_now - hips).normalized()
	var to := (head_target - hips).normalized()
	var total := Quaternion(from, to) * Quaternion(_up, relative_yaw * spine_twist) \
		if from.dot(to) > -0.999 else Quaternion()
	if not _spine.is_empty():
		var part := Quaternion().slerp(total, 1.0 / _spine.size())
		for i in _spine:
			var g := skel.get_bone_global_pose(i)
			skel.set_bone_global_pose(i, Transform3D(Basis(part) * g.basis, g.origin))
	return skel.get_bone_global_pose(_bones["head"]).origin


func _pose_leg(skel: Skeleton3D, s: int, hips: Vector3, dt: float) -> void:
	var suffix := "_l" if s == 0 else "_r"
	var upper_leg: int = _bones["upper_leg" + suffix]
	var foot: int = _bones["foot" + suffix]
	var foot_rest := skel.get_bone_global_rest(foot)
	var hips_rest := skel.get_bone_global_rest(_bones["hips"]).origin
	var length := _leg_length[s].x + _leg_length[s].y
	# Sitio ideal del pie: bajo la cadera, a `stance_width` del otro y tan adelantado como en
	# reposo.
	var rel := foot_rest.origin - hips_rest
	var side := _left * (0.5 * stance_width * _meter * (1.0 if s == 0 else -1.0))
	var ideal := hips + side + _forward * _forward.dot(rel) \
		+ _up * (_up.dot(foot_rest.origin) - _up.dot(hips))
	var g_skel := skel.global_transform
	var up_g := (g_skel.basis * _up).normalized()
	var sc := g_skel.basis.get_scale().x   # unidades del esqueleto -> metros del mundo
	var ankle_height := _up.dot(foot_rest.origin) * sc
	var from_g := g_skel * (ideal + _up * (_up.dot(hips) - _up.dot(ideal)))
	var to_g := from_g - up_g * (length * sc + ankle_height + 0.35)
	var hit := _ray(skel, from_g, to_g)
	var state: Dictionary = _feet[s]
	var yaw_g := _global_yaw(g_skel)
	var pole := _left * (1.0 if s == 0 else -1.0) * knee_direction.x \
		+ _up * knee_direction.y + _forward * knee_direction.z
	if hit.is_empty():
		# Sin suelo: la pierna cuelga en reposo respecto a la cadera.
		state.planted = false
		var hanging := hips + side + _up * _up.dot(rel) + _forward * 0.05 * _meter
		GXDKTwoBoneIK.solve(skel, upper_leg, _bones["lower_leg" + suffix], foot, _leg_length[s],
			hanging, pole, false)
		_orient_foot(skel, foot, foot_rest, 0.0)
		return
	var target_g: Vector3 = hit.position + up_g * ankle_height
	if not state.planted:
		state.planted = true
		state.pos = target_g
		state.yaw = yaw_g
		state.t = 1.0
	var other: Dictionary = _feet[1 - s]
	if state.t >= 1.0 and (other.t >= 1.0 or not other.planted):
		# Quieto con el pie algo fuera de sitio: tras un momento, paso para recolocarlo.
		var mismatch: float = (target_g - state.pos).slide(up_g).length()
		state.wait = state.wait + dt if mismatch > step_threshold * 0.25 else 0.0
		var far: bool = mismatch > step_threshold or state.wait > 0.6
		var turned := absf(angle_difference(state.yaw, yaw_g)) > foot_turn_threshold
		if far or turned:
			state.from = state.pos
			# Un poco más allá del sitio ideal, en la dirección del paso.
			state.to = target_g + (target_g - state.pos).slide(up_g) * 0.3
			state.t = 0.0
			state.wait = 0.0
	if state.t < 1.0:
		state.t = minf(state.t + dt / maxf(step_duration, 0.01), 1.0)
		var t: float = state.t
		state.pos = (state.from as Vector3).lerp(state.to, t) + up_g * sin(PI * t) * step_height
		state.yaw = lerp_angle(state.yaw, yaw_g, t)
	var target: Vector3 = g_skel.affine_inverse() * state.pos
	GXDKTwoBoneIK.solve(skel, upper_leg, _bones["lower_leg" + suffix], foot, _leg_length[s],
		target, pole, false)
	_orient_foot(skel, foot, foot_rest, angle_difference(yaw_g, state.yaw))


func _orient_foot(skel: Skeleton3D, foot: int, foot_rest: Transform3D, yaw: float) -> void:
	var g := skel.get_bone_global_pose(foot)
	skel.set_bone_global_pose(foot,
		Transform3D(Basis(_up, yaw) * foot_rest.basis.orthonormalized(), g.origin))


func _ray(skel: Skeleton3D, from: Vector3, to: Vector3) -> Dictionary:
	var world := skel.get_world_3d()
	if not world:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from, to, floor_mask, exclude)
	return world.direct_space_state.intersect_ray(q)


func _global_yaw(g_skel: Transform3D) -> float:
	var f := g_skel.basis * _forward
	return atan2(f.x, f.z)


## Ángulo de la base [param b] alrededor de [param axis] (su componente de guiñada).
func _yaw_around(b: Basis, axis: Vector3) -> float:
	var f := b * _forward
	f = f - axis * axis.dot(f)
	if f.length_squared() < 1e-6:
		return 0.0
	return _forward.signed_angle_to(f.normalized(), axis)


## Completa el giro para que el "arriba" del avatar coincida con el de la cámara (alabeo).
func _align_up(turn: Basis, camera_up: Vector3) -> Basis:
	var f := (turn * _forward).normalized()
	var current_up := turn * _up
	var wanted_up := camera_up - f * f.dot(camera_up)
	if wanted_up.length_squared() < 1e-6:
		return turn
	current_up = (current_up - f * f.dot(current_up)).normalized()
	return Basis(f, current_up.signed_angle_to(wanted_up.normalized(), f)) * turn
#endregion
