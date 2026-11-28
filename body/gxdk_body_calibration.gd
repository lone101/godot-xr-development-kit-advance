#-------------------------------------------------------------------------------
# gxdk_body_calibration.gd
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

class_name GXDKBodyCalibration
extends Node

## GXDK Body Calibration
##
## Mide al jugador con el casco y los mandos y deja el resultado en un [GXDKBodyMeasurements]
## (de DEC-132 del juego). Solo mide: las instrucciones, la cuenta atrás en pantalla y dónde se
## guarda el resultado los pone cada juego, escuchando las señales.[br]
## Pasos, en orden:[br]
## 1. [code]ARMS_FORWARD[/code]: de pie y recto, los dos brazos estirados al frente a la altura de
##    los hombros. Da la altura de los ojos y el largo de cada brazo (hombro→muñeca).[br]
## 2. [code]ARMS_OUT[/code] (si [member measure_span]): los brazos en cruz, a los lados a la
##    altura de los hombros. Da la envergadura de muñeca a muñeca.[br]
## Cada paso emite [signal step_started], cuenta [member countdown_time] segundos
## ([signal countdown]) para que el jugador se coloque y promedia [member sample_time] segundos de
## muestras ([signal sample_taken]). Si una muestra no vale o el jugador se mueve, emite
## [signal cancelled] con el motivo; si todo va bien, [signal finished].[br]
## Lee los trackers del [XRServer] ([code]head[/code], [code]left_hand[/code],
## [code]right_hand[/code]) en el espacio de seguimiento, con el suelo real en y = 0: el ajuste de
## altura de [GXDKPhysicalMovementHandler] no cambia la medida. Funciona igual con
## [GXDKDesktopSimulator].[br]
## El hombro no se ve: se estima desde los ojos con [member shoulder_drop],
## [member shoulder_back] y [member shoulder_half_width], los mismos valores que usa
## [GXDKPlayerAvatar] para colocar los brazos.


#region Signals
## Empieza una calibración.
signal started
## Empieza el paso [param step]: es el momento de enseñar sus instrucciones.
signal step_started(step: Step)
## Faltan [param seconds_left] segundos para medir el paso [param step] (una vez por segundo).
signal countdown(step: Step, seconds_left: int)
## Una muestra buena del paso [param step] (las claves de [method evaluate]).
signal sample_taken(step: Step, sample: Dictionary)
## Calibración terminada: [param measurements] ya tiene las medidas nuevas.
signal finished(measurements: GXDKBodyMeasurements)
## Calibración cancelada por [param reason]; [member measurements] no cambia.
signal cancelled(reason: Failure)
#endregion


#region Enums
## Pasos de la calibración.
enum Step { ARMS_FORWARD, ARMS_OUT }
## Por qué se cancela una calibración o no vale una muestra.
enum Failure {
	NONE,            ## Sin fallo.
	NO_HEADSET,      ## No hay tracker de cabeza con datos.
	NO_CONTROLLERS,  ## Falta algún mando.
	NOT_STANDING,    ## Ojos fuera de [member eye_height_range]: sentado, agachado o tumbado.
	BAD_POSE,        ## Los brazos no están donde pide el paso o el largo no es creíble.
	MOVED,           ## Las muestras varían más de [member max_spread].
	CANCELLED,       ## Lo canceló el juego con [method cancel].
}
#endregion


#region Constants
const HEAD_TRACKER := &"head"
const HAND_TRACKERS: Array[StringName] = [&"left_hand", &"right_hand"]
#endregion


#region Export variables
## Dónde se dejan las medidas. Si está vacío, se crea uno al terminar.
@export var measurements: GXDKBodyMeasurements
## Si mide también la envergadura (paso [code]ARMS_OUT[/code]).
@export var measure_span := true
## Segundos para colocarse antes de medir cada paso.
@export_range(0.0, 10.0, 0.1, "suffix:s") var countdown_time := 3.0
## Segundos de muestras que se promedian en cada paso.
@export_range(0.1, 5.0, 0.1, "suffix:s") var sample_time := 1.0
## Lo más que pueden variar las muestras de un paso (largo de brazo o envergadura, m).
@export_range(0.0, 0.3, 0.005, "suffix:m") var max_spread := 0.05
## Nodos a los que pasar las medidas al terminar y, con [member apply_on_ready], al empezar
## ([method GXDKBodyMeasurements.apply_to]): un [GXDKPlayerAvatar] o un
## [GXDKPhysicalMovementHandler].
@export var apply_targets: Array[NodePath] = []
## Si pasa a [member apply_targets] las medidas ya calibradas al entrar en el árbol.
@export var apply_on_ready := true

@export_group("Body model")
## Distancia vertical de los ojos a los hombros (m).
@export var shoulder_drop := 0.27
## Cuánto quedan los hombros por detrás de los ojos (m).
@export var shoulder_back := 0.07
## Del centro de los hombros a cada hombro (m).
@export var shoulder_half_width := 0.18
## De la pose del mando (la palma) a la muñeca, a lo largo del brazo (m).
@export var palm_to_wrist := 0.07
## Poses del tracker de cada mando que se prueban, en orden: la primera con datos manda.
@export var hand_poses: Array[StringName] = [&"palm_pose", &"palm", &"grip", &"grip_pose",
	&"default"]

@export_group("Limits")
## Altura de ojos de pie aceptada (m).
@export var eye_height_range := Vector2(1.0, 2.1)
## Largo de brazo aceptado (m).
@export var arm_length_range := Vector2(0.35, 0.9)
## Lo más que pueden diferir los dos brazos (m).
@export var max_arm_difference := 0.12
## Envergadura de muñeca a muñeca aceptada (m).
@export var span_range := Vector2(0.8, 2.2)
## Lo más que puede quedar cada mano por encima o por debajo de su hombro (m).
@export var max_height_offset := 0.3
## Lo menos que tiene que alejarse cada mano de su hombro en la dirección del paso (m).
@export var min_reach := 0.3
#endregion


#region Private variables
var _running := false
var _steps: Array[Step] = []
var _step_index := 0
var _time := 0.0
var _last_tick := -1
var _samples: Array[Dictionary] = []
var _result := {}
#endregion


#region Public functions
## Empieza (o vuelve a empezar) la calibración.
func start() -> void:
	_steps = [Step.ARMS_FORWARD]
	if measure_span:
		_steps.append(Step.ARMS_OUT)
	_step_index = 0
	_result = {}
	_running = true
	set_process(true)
	started.emit()
	_begin_step()


## Cancela la calibración en curso ([signal cancelled] con [code]CANCELLED[/code]).
func cancel() -> void:
	if _running:
		_fail(Failure.CANCELLED)


## Si hay una calibración en curso.
func is_running() -> bool:
	return _running


## Paso en curso (el último si no hay calibración en curso).
func get_step() -> Step:
	return _steps[_step_index] if _step_index < _steps.size() else Step.ARMS_FORWARD


## Pasa [member measurements] a cada nodo de [member apply_targets] que sepa usarlas.
func apply() -> void:
	if not measurements:
		return
	for path in apply_targets:
		var node := get_node_or_null(path)
		if node:
			measurements.apply_to(node)


## Una muestra del paso [param step] con los trackers de ahora ([method evaluate]).
func measure(step: Step) -> Dictionary:
	var head: Variant = _tracker_pose(HEAD_TRACKER, [&"default"])
	if head == null:
		return {"failure": Failure.NO_HEADSET}
	var hands: Array[Transform3D] = []
	for t in HAND_TRACKERS:
		var pose: Variant = _tracker_pose(t, hand_poses)
		if pose == null:
			return {"failure": Failure.NO_CONTROLLERS}
		hands.append(pose)
	return evaluate(step, head, hands[0], hands[1])


## Mide el paso [param step] con la cabeza [param head] y los mandos [param left] y
## [param right], en el espacio de seguimiento (suelo en y = 0). Devuelve
## [code]{"failure": Failure}[/code] si la pose no vale; si no, [code]eye_height[/code] y, en
## [code]ARMS_FORWARD[/code], [code]left_arm_length[/code], [code]right_arm_length[/code] y
## [code]arm_length[/code] o, en [code]ARMS_OUT[/code], [code]arm_span[/code].
func evaluate(step: Step, head: Transform3D, left: Transform3D, right: Transform3D) -> Dictionary:
	var eyes := head.origin
	if eyes.y < eye_height_range.x or eyes.y > eye_height_range.y:
		return {"failure": Failure.NOT_STANDING}
	# Torso con la guiñada de la cabeza.
	var forward := -head.basis.z
	forward.y = 0.0
	if forward.length_squared() < 1e-4:
		return {"failure": Failure.BAD_POSE}
	forward = forward.normalized()
	var side := forward.cross(Vector3.UP)
	var hands: Array[Vector3] = [left.origin, right.origin]
	var lengths: Array[float] = []
	for s in 2:
		var dir := -1.0 if s == 0 else 1.0
		var shoulder := eyes + Vector3.DOWN * shoulder_drop - forward * shoulder_back \
			+ side * shoulder_half_width * dir
		var v := hands[s] - shoulder
		var reach := v.dot(forward) if step == Step.ARMS_FORWARD else v.dot(side) * dir
		if reach < min_reach or absf(v.y) > max_height_offset:
			return {"failure": Failure.BAD_POSE}
		lengths.append(v.length() - palm_to_wrist)
	var result := _arms_out(hands) if step == Step.ARMS_OUT else _arms_forward(lengths)
	if result.is_empty():
		return {"failure": Failure.BAD_POSE}
	result["eye_height"] = eyes.y
	return result
#endregion


#region Private functions
func _ready() -> void:
	set_process(false)
	if apply_on_ready and measurements and measurements.is_calibrated():
		apply.call_deferred()


func _process(delta: float) -> void:
	if not _running:
		set_process(false)
		return
	_time += delta
	var step := get_step()
	if _time < countdown_time:
		var left := ceili(countdown_time - _time)
		if left != _last_tick:
			_last_tick = left
			countdown.emit(step, left)
		return
	var sample := measure(step)
	if sample.has("failure"):
		_fail(sample["failure"])
		return
	_samples.append(sample)
	sample_taken.emit(step, sample)
	if _time >= countdown_time + sample_time:
		_finish_step()


func _begin_step() -> void:
	_time = 0.0
	_last_tick = -1
	_samples.clear()
	step_started.emit(get_step())


func _finish_step() -> void:
	var step := get_step()
	var key := "arm_length" if step == Step.ARMS_FORWARD else "arm_span"
	var lo := INF
	var hi := -INF
	var sums := {}
	for sample in _samples:
		lo = minf(lo, sample[key])
		hi = maxf(hi, sample[key])
		for k: String in sample:
			sums[k] = float(sums.get(k, 0.0)) + float(sample[k])
	# Si se ha movido mucho mientras se medía, no vale.
	if hi - lo > max_spread:
		_fail(Failure.MOVED)
		return
	for k: String in sums:
		# La altura de ojos sale del primer paso (de pie y recto).
		if k == "eye_height" and _result.has(k):
			continue
		_result[k] = float(sums[k]) / _samples.size()
	_step_index += 1
	if _step_index < _steps.size():
		_begin_step()
	else:
		_complete()


func _complete() -> void:
	_running = false
	set_process(false)
	if not measurements:
		measurements = GXDKBodyMeasurements.new()
	var data := _result.duplicate()
	var span: float = data.get("arm_span", 0.0)
	data["shoulder_width"] = maxf(span - 2.0 * float(data["arm_length"]), 0.0) \
		if span > 0.0 else 0.0
	data["calibrated_at"] = int(Time.get_unix_time_from_system())
	measurements.from_dictionary(data)
	apply()
	finished.emit(measurements)


func _fail(reason: Failure) -> void:
	_running = false
	set_process(false)
	cancelled.emit(reason)


# Envergadura de muñeca a muñeca; vacío si no es creíble.
func _arms_out(hands: Array[Vector3]) -> Dictionary:
	var span := hands[0].distance_to(hands[1]) - 2.0 * palm_to_wrist
	if span < span_range.x or span > span_range.y:
		return {}
	return {"arm_span": span}


# Largo de cada brazo y el medio; vacío si no es creíble.
func _arms_forward(lengths: Array[float]) -> Dictionary:
	var arm := (lengths[0] + lengths[1]) * 0.5
	if arm < arm_length_range.x or arm > arm_length_range.y \
			or absf(lengths[0] - lengths[1]) > max_arm_difference:
		return {}
	return {"left_arm_length": lengths[0], "right_arm_length": lengths[1],
		"arm_length": arm}


func _tracker_pose(tracker_name: StringName, poses: Array) -> Variant:
	var tracker := XRServer.get_tracker(tracker_name) as XRPositionalTracker
	if tracker == null:
		return null
	for p: StringName in poses:
		var pose := tracker.get_pose(p)
		if pose and pose.has_tracking_data:
			return pose.get_adjusted_transform()
	return null
#endregion
