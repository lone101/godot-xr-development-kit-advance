#-------------------------------------------------------------------------------
# test_body_calibration.gd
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

## Prueba sin casco de [GXDKBodyCalibration] con [GXDKDesktopSimulator] y el jugador del avatar
## (brazos con IK): pone la cabeza y los mandos en posiciones conocidas y comprueba las medidas
## (altura de ojos, cada brazo, envergadura y ancho de hombros), el orden de las señales, que el
## resultado llegue a [GXDKPlayerAvatar] y a [GXDKPhysicalMovementHandler], que el
## [GXDKBodyMeasurements] se guarde y se lea, y los fallos: brazos caídos, agachado, moverse al
## medir y cancelar.
## Uso: [code]res://tests/test_body_calibration.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const STEP := GXDKBodyCalibration.Step
const FAILURE := GXDKBodyCalibration.Failure
const LEFT := GXDKDesktopSimulator.LEFT
const RIGHT := GXDKDesktopSimulator.RIGHT
const HEAD_HEIGHT := 1.62
const LEFT_ARM := 0.58
const RIGHT_ARM := 0.60
const SPAN := 1.55
const TOLERANCE := 0.005
const SAVE_PATH := "user://test_body_measurements.tres"

var _sim: GXDKDesktopSimulator
var _player: Node3D
var _avatar: GXDKPlayerAvatar
var _handler: GXDKPhysicalMovementHandler
var _cal: GXDKBodyCalibration
var _failures: Array[String] = []
var _events: Array[String] = []
var _done := false
var _reason: GXDKBodyCalibration.Failure = FAILURE.NONE
var _wiggle := 0


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	# Antes que el jugador, como un autoload: así el jugador encuentra el tracker de cabeza.
	_sim = GXDKDesktopSimulator.new()
	_sim.head_height = HEAD_HEIGHT
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("el simulador no se activa sin XR")
		Bench.finish(get_tree(), "body_calibration", _failures)
		return
	_player = Bench.make_player(1)
	add_child(_player)
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	var handlers := _player.find_children("*", "GXDKPhysicalMovementHandler", true, false)
	_handler = handlers[0] as GXDKPhysicalMovementHandler if handlers.size() > 0 else null
	_cal = GXDKBodyCalibration.new()
	_cal.countdown_time = 0.3
	_cal.sample_time = 0.3
	add_child(_cal)
	_cal.apply_targets = [_cal.get_path_to(_avatar)]
	if _handler:
		_cal.apply_targets.append(_cal.get_path_to(_handler))
	_cal.started.connect(func() -> void: _events.append("started"))
	_cal.step_started.connect(_on_step_started)
	_cal.countdown.connect(func(step: GXDKBodyCalibration.Step, s: int) -> void:
		_events.append("countdown %d %d" % [step, s]))
	_cal.sample_taken.connect(_on_sample)
	_cal.finished.connect(func(_m: GXDKBodyMeasurements) -> void:
		_events.append("finished")
		_done = true)
	_cal.cancelled.connect(func(reason: GXDKBodyCalibration.Failure) -> void:
		_events.append("cancelled %d" % reason)
		_reason = reason
		_done = true)
	await _frames(10)

	_check_evaluate()
	await _check_full_run()
	_check_saving()
	await _check_failures()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	Bench.finish(get_tree(), "body_calibration", _failures)


## Mano [param hand] en la pose del paso [param step], en el espacio de la cabeza (mirando a −Z):
## la palma a [code]largo + palm_to_wrist[/code] del hombro estimado.
func _hand_pose(hand: int, step: GXDKBodyCalibration.Step) -> Transform3D:
	var dir := -1.0 if hand == LEFT else 1.0
	var shoulder := Vector3(dir * _cal.shoulder_half_width, -_cal.shoulder_drop,
		_cal.shoulder_back)
	if step == STEP.ARMS_FORWARD:
		var arm := LEFT_ARM if hand == LEFT else RIGHT_ARM
		return Transform3D(Basis(), shoulder + Vector3(0, 0, -(arm + _cal.palm_to_wrist)))
	# En cruz: muñeca a muñeca = SPAN.
	var reach := SPAN * 0.5 + _cal.palm_to_wrist - _cal.shoulder_half_width
	return Transform3D(Basis(), shoulder + Vector3(dir * reach, 0, 0))


func _pose_hands(step: GXDKBodyCalibration.Step) -> void:
	for h in 2:
		_sim.set_hand_transform(h, _hand_pose(h, step))


func _on_step_started(step: GXDKBodyCalibration.Step) -> void:
	_events.append("step %d" % step)
	_pose_hands(step)


func _on_sample(step: GXDKBodyCalibration.Step, _sample: Dictionary) -> void:
	if _events.is_empty() or not _events[-1].begins_with("sample %d" % step):
		_events.append("sample %d" % step)
	if _wiggle != 0:
		# Mueve las dos manos ±8 cm a lo largo del brazo entre muestras.
		_wiggle = -_wiggle
		for h in 2:
			var pose := _hand_pose(h, step)
			pose.origin.z += 0.08 * _wiggle
			_sim.set_hand_transform(h, pose)


## La medida pura, sin trackers: la misma pose con la cabeza girada 90° da lo mismo.
func _check_evaluate() -> void:
	var head := Transform3D(Basis(), Vector3(0, HEAD_HEIGHT, 0))
	for yaw_deg in [0.0, 90.0]:
		var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3.ZERO)
		var h := turn * head
		var r := _cal.evaluate(STEP.ARMS_FORWARD, h, h * _hand_pose(LEFT, STEP.ARMS_FORWARD),
			h * _hand_pose(RIGHT, STEP.ARMS_FORWARD))
		_expect(r, "left_arm_length", LEFT_ARM, "evaluate %d°" % yaw_deg)
		_expect(r, "right_arm_length", RIGHT_ARM, "evaluate %d°" % yaw_deg)
		r = _cal.evaluate(STEP.ARMS_OUT, h, h * _hand_pose(LEFT, STEP.ARMS_OUT),
			h * _hand_pose(RIGHT, STEP.ARMS_OUT))
		_expect(r, "arm_span", SPAN, "evaluate %d°" % yaw_deg)
	# Brazos al frente evaluados como en cruz: no vale.
	var bad := _cal.evaluate(STEP.ARMS_OUT, head, head * _hand_pose(LEFT, STEP.ARMS_FORWARD),
		head * _hand_pose(RIGHT, STEP.ARMS_FORWARD))
	if bad.get("failure", FAILURE.NONE) != FAILURE.BAD_POSE:
		_failures.append("brazos al frente aceptados como en cruz (%s)" % bad)


func _check_full_run() -> void:
	var scale_before := _avatar.get_arms_scale()
	_events.clear()
	await _run()
	print("señales: ", ", ".join(_events))
	if _reason != FAILURE.NONE:
		_failures.append("la calibración se cancela (%s)" % FAILURE.keys()[_reason])
		return
	var m := _cal.measurements
	print("medidas: ", m.to_dictionary())
	_expect(m.to_dictionary(), "eye_height", HEAD_HEIGHT, "altura de ojos")
	_expect(m.to_dictionary(), "left_arm_length", LEFT_ARM, "brazo izquierdo")
	_expect(m.to_dictionary(), "right_arm_length", RIGHT_ARM, "brazo derecho")
	_expect(m.to_dictionary(), "arm_length", (LEFT_ARM + RIGHT_ARM) * 0.5, "brazo medio")
	_expect(m.to_dictionary(), "arm_span", SPAN, "envergadura")
	_expect(m.to_dictionary(), "shoulder_width", SPAN - LEFT_ARM - RIGHT_ARM, "hombros")
	if not m.is_calibrated() or m.calibrated_at <= 0:
		_failures.append("las medidas no quedan como calibradas")
	var order := ["started", "step 0", "countdown 0 1", "sample 0", "step 1", "countdown 1 1",
		"sample 1", "finished"]
	if _events != order:
		_failures.append("señales en otro orden: %s" % ", ".join(_events))
	# Conexión con body/: el avatar escala sus brazos al largo medido.
	await _frames(3)
	var scale_after := _avatar.get_arms_scale()
	print("avatar: player_arm_length %.3f, escala de brazos %.3f -> %.3f" % [
		_avatar.player_arm_length, scale_before, scale_after])
	if not is_equal_approx(_avatar.player_arm_length, m.arm_length) \
			or is_equal_approx(scale_after, scale_before):
		_failures.append("el avatar no recibe el brazo medido")
	if not is_equal_approx(_avatar.player_eye_height, HEAD_HEIGHT):
		_failures.append("el avatar no recibe la altura de ojos")
	if _handler and not is_equal_approx(_handler.player_target_eye_height, HEAD_HEIGHT):
		_failures.append("GXDKPhysicalMovementHandler no recibe la altura de ojos (%.3f)" %
			_handler.player_target_eye_height)


func _check_saving() -> void:
	var m := _cal.measurements
	if ResourceSaver.save(m, SAVE_PATH) != OK:
		_failures.append("no se guarda el recurso")
		return
	var loaded := ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKBodyMeasurements
	if loaded == null or not _same(loaded.to_dictionary(), m.to_dictionary()):
		_failures.append("el recurso guardado no se lee igual")
	var copy := GXDKBodyMeasurements.new()
	copy.from_dictionary(m.to_dictionary())
	if not _same(copy.to_dictionary(), m.to_dictionary()):
		_failures.append("to_dictionary/from_dictionary no dan lo mismo")


func _check_failures() -> void:
	if not _cal.measurements:
		_cal.measurements = GXDKBodyMeasurements.new()
	var before := _cal.measurements.to_dictionary()
	# Brazos caídos a los lados.
	_cal.step_started.disconnect(_on_step_started)
	_sim.set_hand_transform(LEFT, Transform3D(Basis(), Vector3(-0.25, -0.8, 0)))
	_sim.set_hand_transform(RIGHT, Transform3D(Basis(), Vector3(0.25, -0.8, 0)))
	await _run()
	_expect_failure(FAILURE.BAD_POSE, "brazos caídos")
	_cal.step_started.connect(_on_step_started)
	# Agachado: los ojos a 0,97 m.
	_sim.crouched = true
	await _run()
	_sim.crouched = false
	_expect_failure(FAILURE.NOT_STANDING, "agachado")
	# Moverse mientras se mide.
	_wiggle = 1
	await _run()
	_wiggle = 0
	_expect_failure(FAILURE.MOVED, "moverse al medir")
	# Cancelar desde el juego.
	_done = false
	_reason = FAILURE.NONE
	_cal.start()
	await _frames(2)
	_cal.cancel()
	_expect_failure(FAILURE.CANCELLED, "cancel()")
	if _cal.is_running():
		_failures.append("sigue en marcha tras cancel()")
	if not _same(_cal.measurements.to_dictionary(), before):
		_failures.append("un fallo cambia las medidas")


func _run() -> void:
	_done = false
	_reason = FAILURE.NONE
	_cal.start()
	var t := 0.0
	while not _done and t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	if not _done:
		_failures.append("la calibración no termina en 5 s")
		_cal.cancel()


func _expect(result: Dictionary, key: String, expected: float, what: String) -> void:
	if not result.has(key):
		_failures.append("%s: sin %s (%s)" % [what, key, result])
	elif absf(float(result[key]) - expected) > TOLERANCE:
		_failures.append("%s: %s = %.4f, se esperaba %.4f" % [what, key, result[key], expected])


func _expect_failure(reason: GXDKBodyCalibration.Failure, what: String) -> void:
	print("%s: %s" % [what, FAILURE.keys()[_reason]])
	if _reason != reason:
		_failures.append("%s da %s, no %s" % [what, FAILURE.keys()[_reason],
			FAILURE.keys()[reason]])


# Mismas claves y valores (a 1e-5: el .tres guarda los float con menos cifras).
func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.keys() != b.keys():
		return false
	for k: String in a:
		if absf(float(a[k]) - float(b[k])) > 1e-5:
			return false
	return true


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
