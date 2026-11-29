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

## Headless test of [GXDKBodyCalibration] with [GXDKDesktopSimulator] and the avatar's player
## (IK arms): it puts the head and the controllers in known positions and checks the measurements
## (eye height, each arm, wingspan and shoulder width), the order of the signals, that the result
## reaches [GXDKPlayerAvatar] and [GXDKPhysicalMovementHandler], that the
## [GXDKBodyMeasurements] is saved and loaded, and the failures: arms down, crouched, moving while
## measuring and cancelling.
## Usage: [code]res://tests/test_body_calibration.tscn[/code]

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
	# Before the player, like an autoload: that way the player finds the head tracker.
	_sim = GXDKDesktopSimulator.new()
	_sim.head_height = HEAD_HEIGHT
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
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


## Hand [param hand] in the pose of step [param step], in head space (looking at −Z): the palm at
## [code]length + palm_to_wrist[/code] from the estimated shoulder.
func _hand_pose(hand: int, step: GXDKBodyCalibration.Step) -> Transform3D:
	var dir := -1.0 if hand == LEFT else 1.0
	var shoulder := Vector3(dir * _cal.shoulder_half_width, -_cal.shoulder_drop,
		_cal.shoulder_back)
	if step == STEP.ARMS_FORWARD:
		var arm := LEFT_ARM if hand == LEFT else RIGHT_ARM
		return Transform3D(Basis(), shoulder + Vector3(0, 0, -(arm + _cal.palm_to_wrist)))
	# T pose: wrist to wrist = SPAN.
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
		# Moves both hands ±8 cm along the arm between samples.
		_wiggle = -_wiggle
		for h in 2:
			var pose := _hand_pose(h, step)
			pose.origin.z += 0.08 * _wiggle
			_sim.set_hand_transform(h, pose)


## The pure measurement, without trackers: the same pose with the head turned 90° gives the same.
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
	# Arms forwards evaluated as a T pose: not valid.
	var bad := _cal.evaluate(STEP.ARMS_OUT, head, head * _hand_pose(LEFT, STEP.ARMS_FORWARD),
		head * _hand_pose(RIGHT, STEP.ARMS_FORWARD))
	if bad.get("failure", FAILURE.NONE) != FAILURE.BAD_POSE:
		_failures.append("arms forwards accepted as a T pose (%s)" % bad)


func _check_full_run() -> void:
	var scale_before := _avatar.get_arms_scale()
	_events.clear()
	await _run()
	print("signals: ", ", ".join(_events))
	if _reason != FAILURE.NONE:
		_failures.append("the calibration is cancelled (%s)" % FAILURE.keys()[_reason])
		return
	var m := _cal.measurements
	print("medidas: ", m.to_dictionary())
	_expect(m.to_dictionary(), "eye_height", HEAD_HEIGHT, "eye height")
	_expect(m.to_dictionary(), "left_arm_length", LEFT_ARM, "left arm")
	_expect(m.to_dictionary(), "right_arm_length", RIGHT_ARM, "right arm")
	_expect(m.to_dictionary(), "arm_length", (LEFT_ARM + RIGHT_ARM) * 0.5, "average arm")
	_expect(m.to_dictionary(), "arm_span", SPAN, "envergadura")
	_expect(m.to_dictionary(), "shoulder_width", SPAN - LEFT_ARM - RIGHT_ARM, "hombros")
	if not m.is_calibrated() or m.calibrated_at <= 0:
		_failures.append("the measurements are not marked as calibrated")
	var order := ["started", "step 0", "countdown 0 1", "sample 0", "step 1", "countdown 1 1",
		"sample 1", "finished"]
	if _events != order:
		_failures.append("signals in another order: %s" % ", ".join(_events))
	# Link with body/: the avatar scales its arms to the measured length.
	await _frames(3)
	var scale_after := _avatar.get_arms_scale()
	print("avatar: player_arm_length %.3f, arm scale %.3f -> %.3f" % [
		_avatar.player_arm_length, scale_before, scale_after])
	if not is_equal_approx(_avatar.player_arm_length, m.arm_length) \
			or is_equal_approx(scale_after, scale_before):
		_failures.append("the avatar does not get the measured arm")
	if not is_equal_approx(_avatar.player_eye_height, HEAD_HEIGHT):
		_failures.append("the avatar does not get the eye height")
	if _handler and not is_equal_approx(_handler.player_target_eye_height, HEAD_HEIGHT):
		_failures.append("GXDKPhysicalMovementHandler does not get the eye height (%.3f)" %
			_handler.player_target_eye_height)


func _check_saving() -> void:
	var m := _cal.measurements
	if ResourceSaver.save(m, SAVE_PATH) != OK:
		_failures.append("the resource is not saved")
		return
	var loaded := ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKBodyMeasurements
	if loaded == null or not _same(loaded.to_dictionary(), m.to_dictionary()):
		_failures.append("the saved resource does not load the same")
	var copy := GXDKBodyMeasurements.new()
	copy.from_dictionary(m.to_dictionary())
	if not _same(copy.to_dictionary(), m.to_dictionary()):
		_failures.append("to_dictionary/from_dictionary do not give the same")


func _check_failures() -> void:
	if not _cal.measurements:
		_cal.measurements = GXDKBodyMeasurements.new()
	var before := _cal.measurements.to_dictionary()
	# Arms down at the sides.
	_cal.step_started.disconnect(_on_step_started)
	_sim.set_hand_transform(LEFT, Transform3D(Basis(), Vector3(-0.25, -0.8, 0)))
	_sim.set_hand_transform(RIGHT, Transform3D(Basis(), Vector3(0.25, -0.8, 0)))
	await _run()
	_expect_failure(FAILURE.BAD_POSE, "arms down")
	_cal.step_started.connect(_on_step_started)
	# Crouched: the eyes at 0.97 m.
	_sim.crouched = true
	await _run()
	_sim.crouched = false
	_expect_failure(FAILURE.NOT_STANDING, "agachado")
	# Moving while measuring.
	_wiggle = 1
	await _run()
	_wiggle = 0
	_expect_failure(FAILURE.MOVED, "moving while measuring")
	# Cancelling from the game.
	_done = false
	_reason = FAILURE.NONE
	_cal.start()
	await _frames(2)
	_cal.cancel()
	_expect_failure(FAILURE.CANCELLED, "cancel()")
	if _cal.is_running():
		_failures.append("still running after cancel()")
	if not _same(_cal.measurements.to_dictionary(), before):
		_failures.append("a failure changes the measurements")


func _run() -> void:
	_done = false
	_reason = FAILURE.NONE
	_cal.start()
	var t := 0.0
	while not _done and t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	if not _done:
		_failures.append("the calibration does not finish in 5 s")
		_cal.cancel()


func _expect(result: Dictionary, key: String, expected: float, what: String) -> void:
	if not result.has(key):
		_failures.append("%s: no %s (%s)" % [what, key, result])
	elif absf(float(result[key]) - expected) > TOLERANCE:
		_failures.append("%s: %s = %.4f, expected %.4f" % [what, key, result[key], expected])


func _expect_failure(reason: GXDKBodyCalibration.Failure, what: String) -> void:
	print("%s: %s" % [what, FAILURE.keys()[_reason]])
	if _reason != reason:
		_failures.append("%s da %s, no %s" % [what, FAILURE.keys()[_reason],
			FAILURE.keys()[reason]])


# Same keys and values (to 1e-5: the .tres stores floats with fewer digits).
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
