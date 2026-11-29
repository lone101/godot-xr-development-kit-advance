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
## Measures the player with the headset and the controllers and leaves the result in a
## [GXDKBodyMeasurements] (from the game's DEC-132). It only measures: each game provides the
## instructions, the on-screen countdown and where the result is saved, listening to the
## signals.[br]
## Steps, in order:[br]
## 1. [code]ARMS_FORWARD[/code]: standing straight, both arms stretched forwards at shoulder
##    height. Gives the eye height and the length of each arm (shoulder→wrist).[br]
## 2. [code]ARMS_OUT[/code] (if [member measure_span]): arms in a cross, to the sides at shoulder
##    height. Gives the wrist-to-wrist arm span.[br]
## Each step emits [signal step_started], counts [member countdown_time] seconds
## ([signal countdown]) for the player to get into position and averages [member sample_time]
## seconds of samples ([signal sample_taken]). If a sample is not valid or the player moves, it
## emits [signal cancelled] with the reason; if all goes well, [signal finished].[br]
## It reads the [XRServer] trackers ([code]head[/code], [code]left_hand[/code],
## [code]right_hand[/code]) in tracking space, with the real floor at y = 0: the height
## adjustment of [GXDKPhysicalMovementHandler] does not change the measurement. It works the same
## with [GXDKDesktopSimulator].[br]
## The shoulder cannot be seen: it is estimated from the eyes with [member shoulder_drop],
## [member shoulder_back] and [member shoulder_half_width], the same values [GXDKPlayerAvatar]
## uses to place the arms.


#region Signals
## A calibration starts.
signal started
## Step [param step] starts: the moment to show its instructions.
signal step_started(step: Step)
## [param seconds_left] seconds left to measure step [param step] (once per second).
signal countdown(step: Step, seconds_left: int)
## A good sample of step [param step] (the keys of [method evaluate]).
signal sample_taken(step: Step, sample: Dictionary)
## Calibration finished: [param measurements] already has the new measurements.
signal finished(measurements: GXDKBodyMeasurements)
## Calibration cancelled because of [param reason]; [member measurements] does not change.
signal cancelled(reason: Failure)
#endregion


#region Enums
## Calibration steps.
enum Step { ARMS_FORWARD, ARMS_OUT }
## Why a calibration is cancelled or a sample is not valid.
enum Failure {
	NONE,            ## No failure.
	NO_HEADSET,      ## No head tracker with data.
	NO_CONTROLLERS,  ## A controller is missing.
	NOT_STANDING,    ## Eyes outside [member eye_height_range]: seated, crouched or lying down.
	BAD_POSE,        ## The arms are not where the step asks or the length is not credible.
	MOVED,           ## The samples vary more than [member max_spread].
	CANCELLED,       ## The game cancelled it with [method cancel].
}
#endregion


#region Constants
const HEAD_TRACKER := &"head"
const HAND_TRACKERS: Array[StringName] = [&"left_hand", &"right_hand"]
#endregion


#region Export variables
## Where the measurements are left. If empty, one is created at the end.
@export var measurements: GXDKBodyMeasurements
## Whether it also measures the arm span (step [code]ARMS_OUT[/code]).
@export var measure_span := true
## Seconds to get into position before measuring each step.
@export_range(0.0, 10.0, 0.1, "suffix:s") var countdown_time := 3.0
## Seconds of samples averaged in each step.
@export_range(0.1, 5.0, 0.1, "suffix:s") var sample_time := 1.0
## How much a step's samples may vary at most (arm length or span, m).
@export_range(0.0, 0.3, 0.005, "suffix:m") var max_spread := 0.05
## Nodes the measurements are passed to at the end and, with [member apply_on_ready], at the
## start ([method GXDKBodyMeasurements.apply_to]): a [GXDKPlayerAvatar] or a
## [GXDKPhysicalMovementHandler].
@export var apply_targets: Array[NodePath] = []
## Whether it passes the already calibrated measurements to [member apply_targets] on entering
## the tree.
@export var apply_on_ready := true

@export_group("Body model")
## Vertical distance from the eyes to the shoulders (m).
@export var shoulder_drop := 0.27
## How far behind the eyes the shoulders are (m).
@export var shoulder_back := 0.07
## From the centre of the shoulders to each shoulder (m).
@export var shoulder_half_width := 0.18
## From the controller pose (the palm) to the wrist, along the arm (m).
@export var palm_to_wrist := 0.07
## Tracker poses of each controller that are tried, in order: the first one with data rules.
@export var hand_poses: Array[StringName] = [&"palm_pose", &"palm", &"grip", &"grip_pose",
	&"default"]

@export_group("Limits")
## Accepted standing eye height (m).
@export var eye_height_range := Vector2(1.0, 2.1)
## Accepted arm length (m).
@export var arm_length_range := Vector2(0.35, 0.9)
## How much the two arms may differ at most (m).
@export var max_arm_difference := 0.12
## Accepted wrist-to-wrist arm span (m).
@export var span_range := Vector2(0.8, 2.2)
## How far above or below its shoulder each hand may be at most (m).
@export var max_height_offset := 0.3
## How far each hand has to be at least from its shoulder in the step's direction (m).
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
## Starts (or restarts) the calibration.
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


## Cancels the calibration in progress ([signal cancelled] with [code]CANCELLED[/code]).
func cancel() -> void:
	if _running:
		_fail(Failure.CANCELLED)


## Whether a calibration is in progress.
func is_running() -> bool:
	return _running


## Step in progress (the last one if no calibration is in progress).
func get_step() -> Step:
	return _steps[_step_index] if _step_index < _steps.size() else Step.ARMS_FORWARD


## Passes [member measurements] to every node of [member apply_targets] that can use them.
func apply() -> void:
	if not measurements:
		return
	for path in apply_targets:
		var node := get_node_or_null(path)
		if node:
			measurements.apply_to(node)


## A sample of step [param step] with the current trackers ([method evaluate]).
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


## Measures step [param step] with the head [param head] and the controllers [param left] and
## [param right], in tracking space (floor at y = 0). Returns
## [code]{"failure": Failure}[/code] if the pose is not valid; otherwise [code]eye_height[/code]
## and, in [code]ARMS_FORWARD[/code], [code]left_arm_length[/code], [code]right_arm_length[/code]
## and [code]arm_length[/code] or, in [code]ARMS_OUT[/code], [code]arm_span[/code].
func evaluate(step: Step, head: Transform3D, left: Transform3D, right: Transform3D) -> Dictionary:
	var eyes := head.origin
	if eyes.y < eye_height_range.x or eyes.y > eye_height_range.y:
		return {"failure": Failure.NOT_STANDING}
	# Torso with the head's yaw.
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
	# If it moved a lot while measuring, it is not valid.
	if hi - lo > max_spread:
		_fail(Failure.MOVED)
		return
	for k: String in sums:
		# The eye height comes from the first step (standing straight).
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


# Wrist-to-wrist arm span; empty if not credible.
func _arms_out(hands: Array[Vector3]) -> Dictionary:
	var span := hands[0].distance_to(hands[1]) - 2.0 * palm_to_wrist
	if span < span_range.x or span > span_range.y:
		return {}
	return {"arm_span": span}


# Length of each arm and the average; empty if not credible.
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
