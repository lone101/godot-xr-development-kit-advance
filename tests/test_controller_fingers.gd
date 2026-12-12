#-------------------------------------------------------------------------------
# test_controller_fingers.gd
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

## Headless test of the controller-driven fingers ([GXDKControllerFingersModifier3D]) with
## [GXDKDesktopSimulator]: the hands in front of the chest, with nothing to grab, and the simulator
## sends analog trigger and grip, proximity and capacitive touches ([member STATES]). In each state
## it checks:[br]
## - the closure of each finger (thumb, index and the other three) against the expected curve with
##   the default values, also the half-closed thumb and the index that follows the grip while the
##   controller has not reported the touch yet;[br]
## - that the tips of the index and middle get closer to the palm, step by step, when pressing the
##   trigger and the grip, and that the thumb moves when touching and no further with the grip;[br]
## - that on a sudden input change the finger goes through intermediate values (no jumps);[br]
## - that with the controller model visible the fingers are the same as without it;[br]
## - with an avatar, that its index, middle and thumb close too.[br]
## It is repeated with the GXDK hands alone and with the avatar (IK arms), with the controller model
## hidden and visible. With a folder (and without [code]--headless[/code]) it saves a picture of
## each
## state. [code]TWO_HANDS=1[/code] also puts the left hand in front and takes a picture of both from
## above. [code]CONTROLLER_HAND=1[/code] adds the hand the Quest derives from the controller
## ([XRHandTracker] with source [code]CONTROLLER[/code]): the fingers must follow the controller the
## same.
## Usage: [code]res://tests/test_controller_fingers.tscn -- [mode 0|1|2|-1 = 0 and 1]
## [folder][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const RIGHT := GXDKDesktopSimulator.RIGHT
const REST := GXDKDesktopSimulator.FingerRest
## States: name, forced inputs on the right controller
## ([method GXDKDesktopSimulator.set_hand_input]), fixed trigger and grip
## ([member GXDKDesktopSimulator.analog_levels]), fingers on the controller
## ([member GXDKDesktopSimulator.finger_rest]), and expected closure of thumb, index and the other
## three. The first one comes before any trigger touch.
const STATES := [
	["grip_no_touch", {}, Vector2(0.0, 1.0), REST.OFF, [0.25, 0.35, 1.0]],
	["relaxed", {}, Vector2.ZERO, REST.OFF, [0.0, 0.0, 0.0]],
	["near", {}, Vector2.ZERO, REST.NEAR, [0.25, 0.25, 0.0]],
	["touching", {}, Vector2.ZERO, REST.TOUCHING, [0.5, 0.5, 0.0]],
	["trigger_0", {"trigger_touch": true}, Vector2(0.0, 0.0), REST.OFF, [0.0, 0.5, 0.0]],
	["trigger_25", {"trigger_touch": true}, Vector2(0.25, 0.0), REST.OFF, [0.0, 0.625, 0.0]],
	["trigger_50", {"trigger_touch": true}, Vector2(0.5, 0.0), REST.OFF, [0.0, 0.75, 0.0]],
	["trigger_75", {"trigger_touch": true}, Vector2(0.75, 0.0), REST.OFF, [0.0, 0.875, 0.0]],
	["trigger_100", {"trigger_touch": true}, Vector2(1.0, 0.0), REST.OFF, [0.0, 1.0, 0.0]],
	["trigger_curl", {"trigger_curl": 0.6}, Vector2.ZERO, REST.OFF, [0.0, 0.3, 0.0]],
	["grip_25", {}, Vector2(0.0, 0.25), REST.OFF, [0.0625, 0.0, 0.25]],
	["grip_50", {}, Vector2(0.0, 0.5), REST.OFF, [0.125, 0.0, 0.5]],
	["grip_75", {}, Vector2(0.0, 0.75), REST.OFF, [0.1875, 0.0, 0.75]],
	["grip_100", {}, Vector2(0.0, 1.0), REST.OFF, [0.25, 0.0, 1.0]],
	["thumb_stick", {"primary_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_ax", {"ax_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_by", {"by_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_rest", {"thumbrest_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_touch", {"thumb_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_near", {"thumb_proximity": true}, Vector2.ZERO, REST.OFF, [0.25, 0.0, 0.0]],
	["thumb_grip", {"thumb_touch": true}, Vector2(0.0, 1.0), REST.OFF, [0.5, 0.0, 1.0]],
	["all", {"trigger_touch": true, "thumb_touch": true}, Vector2(1.0, 1.0), REST.OFF,
		[0.5, 1.0, 1.0]],
]
## Time for the fingers to reach their closure (the thumb goes at 10/s).
const SETTLE := 0.55
## Allowed difference between the measured and the expected closure.
const CLOSURE_TOLERANCE := 0.02
## Allowed difference in the finger tips with the controller model visible and hidden (m).
const MODEL_TOLERANCE := 0.002
## How much the avatar's finger tip has to get closer to the palm when closing it (m).
const MIN_CLOSE := 0.01
## How much the GXDK thumb tip has to move when touching the controller (m).
const MIN_THUMB_MOVE := 0.005

var _failures: Array[String] = []
var _sim: GXDKDesktopSimulator
var _controller_hands: Array[XRHandTracker] = []
var _player: Node3D
var _origin: XROrigin3D
var _hand: GXDKAvatarCollisionHand
var _avatar: GXDKPlayerAvatar
var _mod: GXDKControllerFingersModifier3D
var _model: XRController3D
var _folder := ""
# "mode/state" -> {"gxdk": [tips in wrist space], "avatar": [distances]}
var _results := {}


func _ready() -> void:
	var only := Bench.arg_int(0, -1)
	_folder = Bench.arg_str(1, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.4, 0.4, 0.42))
	# Before the player, like an autoload: that way the player finds the trackers.
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "controller_fingers", _failures)
		return
	_sim.view = GXDKDesktopSimulator.View.FREE
	_sim.show_hud = false
	if OS.has_environment("CONTROLLER_HAND"):
		for side in 2:
			var h := XRHandTracker.new()
			h.name = &"/user/hand_tracker/left" if side == 0 else &"/user/hand_tracker/right"
			h.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
				else XRPositionalTracker.TRACKER_HAND_RIGHT
			h.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
			h.has_tracking_data = true
			XRServer.add_tracker(h)
			_controller_hands.append(h)
	var modes := [0, 1] if only < 0 else [only]
	for mode: int in modes:
		for model_visible: bool in [false, true]:
			await _run(mode, model_visible)
		_compare_model(mode)
	Bench.finish(get_tree(), "controller_fingers", _failures)


## One pass through all the states with a new player.
func _run(mode: int, model_visible: bool) -> void:
	var run := "%s/%s" % [Bench.MODE_NAMES[mode], "model" if model_visible else "no_model"]
	_player = Bench.make_player(mode)
	add_child(_player)
	_origin = _player.get_node("XROrigin3D") as XROrigin3D
	_hand = _player.get_node("XROrigin3D/RightCollisionHand") as GXDKAvatarCollisionHand
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	_model = _add_controller_model(model_visible)
	_place_hands()
	_set_inputs({}, Vector2.ZERO, REST.OFF)
	await _wait(0.4)
	_mod = _hand.get_controller_fingers_modifier()
	if _mod == null:
		_failures.append("%s: the hand has no GXDKControllerFingersModifier3D" % run)
	else:
		for s: Array in STATES:
			_set_inputs(s[1], s[2], s[3])
			await _wait(SETTLE)
			await _measure(run, s)
			await _photos(run, s[0])
		_check_curves(run)
		await _check_smooth(run, "index", {"trigger_touch": true}, Vector2(1.0, 0.0))
		await _check_smooth(run, "thumb", {"thumb_touch": true}, Vector2.ZERO)
		await _check_smooth(run, "middle", {}, Vector2(0.0, 1.0))
	_player.queue_free()
	_player = null
	await get_tree().physics_frame


## A fake controller model on the right hand (without collision, like the OpenXR one): it must not
## change the fingers.
func _add_controller_model(model_visible: bool) -> XRController3D:
	var c := XRController3D.new()
	c.name = "ControllerModel"
	c.tracker = &"right_hand"
	c.pose = &"grip"
	var body := Bench.box_mesh(Vector3(0.04, 0.045, 0.11), Color(0.15, 0.15, 0.17))
	body.position = Vector3(0.0, -0.01, 0.03)
	body.rotation_degrees = Vector3(-20.0, 0.0, 0.0)
	c.add_child(body)
	var face := Bench.box_mesh(Vector3(0.05, 0.02, 0.06), Color(0.2, 0.2, 0.22))
	face.position = Vector3(0.0, 0.03, -0.02)
	c.add_child(face)
	c.visible = model_visible
	_origin.add_child(c)
	return c


## The hands in front of the chest, as if holding the controllers (palm inwards and fingers
## forwards and down). Without [code]TWO_HANDS[/code], the left one is kept away.
func _place_hands() -> void:
	var both := OS.has_environment("TWO_HANDS")
	for side in 2:
		var b := Basis.from_euler(Vector3(deg_to_rad(-25.0), 0.0, 0.0))
		var x := 0.12 if side == 1 else (-0.12 if both else -0.6)
		var pose := Transform3D(b, Vector3(x, 1.05, -0.38))
		_sim.set_hand_global_transform(side, pose)
		if side < _controller_hands.size():
			_controller_hands[side].set_pose(&"default",
				_origin.global_transform.affine_inverse() * pose, Vector3(), Vector3(),
				XRPose.XR_TRACKING_CONFIDENCE_HIGH)


func _set_inputs(inputs: Dictionary, analog: Vector2, rest: int) -> void:
	_sim.analog_levels[RIGHT] = analog
	_sim.finger_rest[RIGHT] = rest as GXDKDesktopSimulator.FingerRest
	_sim.clear_hand_inputs(RIGHT)
	for k: String in inputs:
		_sim.set_hand_input(RIGHT, StringName(k), inputs[k])


# Waits [param seconds] of simulated time.
func _wait(seconds: float) -> void:
	await Bench.physics_frames(get_tree(), Bench.seconds_to_frames(seconds))


## Closures of the modifier and finger tips of the GXDK hand and of the avatar.
func _measure(run: String, s: Array) -> void:
	var state_name: String = s[0]
	var expected: Array = s[4]
	var got := [_mod.get_finger_closure("thumb"), _mod.get_finger_closure("index"),
		_mod.get_finger_closure("middle")]
	var labels := ["thumb", "index", "middle"]
	for i in 3:
		if absf(got[i] - expected[i]) > CLOSURE_TOLERANCE:
			_failures.append("%s/%s: %s closure %.3f, expected %.3f" % [
				run, state_name, labels[i], got[i], expected[i]])
	for f: String in ["ring", "little"]:
		if absf(_mod.get_finger_closure(f) - _mod.get_finger_closure("middle")) > 1e-4:
			_failures.append("%s/%s: the %s does not go with the middle" % [run, state_name, f])
	var r := {"closure": got, "gxdk": await _gxdk_tips()}
	if _avatar.get_skeleton() != null:
		r["avatar"] = await _avatar_tip_distances()
	_results[run + "/" + state_name] = r
	print("%-28s %-13s closure thumb %.2f index %.2f middle %.2f" % [run, state_name, got[0],
		got[1], got[2]])


## Curves: the index gets closer to the palm at each trigger step and the middle at each grip step;
## the thumb moves when touching, less when near, and the grip does not close it further.
func _check_curves(run: String) -> void:
	var index := []
	for n: String in ["trigger_0", "trigger_25", "trigger_50", "trigger_75", "trigger_100"]:
		index.append(_palm_distance(run, n, 1))
	_expect_decreasing(run, "index with the trigger", index)
	var middle := []
	for n: String in ["relaxed", "grip_25", "grip_50", "grip_75", "grip_100"]:
		middle.append(_palm_distance(run, n, 2))
	_expect_decreasing(run, "middle with the grip", middle)
	var touch := _thumb_move(run, "touching")
	var near := _thumb_move(run, "near")
	if touch < MIN_THUMB_MOVE:
		_failures.append("%s: the thumb only moves %.4f m when touching" % [run, touch])
	if near <= 0.0 or near >= touch:
		_failures.append("%s: the near thumb (%.4f m) is not between loose and touching (%.4f m)"
			% [run, near, touch])
	var tips_touch: Array = _results[run + "/thumb_touch"]["gxdk"]
	var tips_grip: Array = _results[run + "/thumb_grip"]["gxdk"]
	if (tips_touch[0] as Vector3).distance_to(tips_grip[0]) > MODEL_TOLERANCE:
		_failures.append("%s: the grip closes further the thumb that was touching" % run)
	if _results[run + "/relaxed"].has("avatar"):
		_expect_avatar_closer(run, "trigger_100", 0, "index")
		_expect_avatar_closer(run, "grip_100", 1, "middle")
		_expect_avatar_closer(run, "touching", 2, "pulgar", 0.003)


func _expect_decreasing(run: String, what: String, values: Array) -> void:
	for i in range(1, values.size()):
		if values[i] > values[i - 1] - 0.0005:
			_failures.append("%s: %s does not close step by step (%s)" % [run, what,
				", ".join(values.map(func(v: float) -> String: return "%.4f" % v))])
			return


func _expect_avatar_closer(run: String, state: String, finger: int, finger_name: String,
		minimum := MIN_CLOSE) -> void:
	var closed: float = _results[run + "/relaxed"]["avatar"][finger] \
		- _results[run + "/" + state]["avatar"][finger]
	if closed < minimum:
		_failures.append("%s/%s: the avatar's %s only closes %.3f m" % [run, state,
			finger_name, closed])


func _palm_distance(run: String, state: String, finger: int) -> float:
	return (_results[run + "/" + state]["gxdk"][finger] as Vector3).length()


func _thumb_move(run: String, state: String) -> float:
	return (_results[run + "/" + state]["gxdk"][0] as Vector3).distance_to(
		_results[run + "/relaxed"]["gxdk"][0])


## From the loose hand, switches suddenly to [param inputs] and checks that the closure of
## [param finger] rises without jumps: always upwards and going through intermediate values.
func _check_smooth(run: String, finger: String, inputs: Dictionary, analog: Vector2) -> void:
	_set_inputs({}, Vector2.ZERO, REST.OFF)
	await _wait(SETTLE)
	var start := _mod.get_finger_closure(finger)
	_set_inputs(inputs, analog, REST.OFF)
	var samples: Array[float] = []
	for i in Bench.seconds_to_frames(SETTLE):
		await get_tree().process_frame
		samples.append(_mod.get_finger_closure(finger))
	var target := _mod.get_target_closure(finger)
	var gap := target - start
	var middle := 0
	var first := -1.0
	var previous := start
	for v in samples:
		if v < previous - 1e-5:
			_failures.append("%s: the %s closure goes down while rising" % [run, finger])
			return
		if first < 0.0 and absf(v - start) > 1e-5:
			first = v
		var f := (v - start) / gap if absf(gap) > 1e-4 else 1.0
		if f > 0.1 and f < 0.9:
			middle += 1
		previous = v
	if absf(gap) < 0.2 or middle < 2 or absf(first - start) > 0.9 * absf(gap) \
			or absf(samples[-1] - target) > CLOSURE_TOLERANCE:
		_failures.append("%s: the %s jumps from %.2f to %.2f (%d intermediate in %d frames)"
			% [run, finger, start, target, middle, samples.size()])
	_set_inputs({}, Vector2.ZERO, REST.OFF)


## With the controller model visible, the closures and the tips must be the same.
func _compare_model(mode: int) -> void:
	var a := "%s/no_model/" % Bench.MODE_NAMES[mode]
	var b := "%s/model/" % Bench.MODE_NAMES[mode]
	for s: Array in STATES:
		if not _results.has(a + s[0]) or not _results.has(b + s[0]):
			continue
		var ra: Dictionary = _results[a + s[0]]
		var rb: Dictionary = _results[b + s[0]]
		for i in 3:
			if absf(ra["closure"][i] - rb["closure"][i]) > CLOSURE_TOLERANCE * 0.5 \
					or (ra["gxdk"][i] as Vector3).distance_to(rb["gxdk"][i]) > MODEL_TOLERANCE:
				_failures.append("%s%s: the fingers change with the controller model" % [b, s[0]])
				break
		if ra.has("avatar") and rb.has("avatar"):
			for i in 3:
				if absf(ra["avatar"][i] - rb["avatar"][i]) > MODEL_TOLERANCE:
					_failures.append("%s%s: the avatar's fingers change with the controller model"
						% [b, s[0]])
					break


## Tips of the right thumb, index and middle of the GXDK hand (its ghost skeleton, the one the
## modifier moves and that is copied to the hand and to the avatar), in wrist space.
func _gxdk_tips() -> Array:
	var skel := _hand.get("_ghost_skeleton") as Skeleton3D
	var names := ["RightHand", "RightThumbTip", "RightIndexTip", "RightMiddleTip"]
	var ids := []
	for n: String in names:
		ids.append(skel.find_bone(n) if skel else -1)
	if ids.has(-1):
		_failures.append("no GXDK hand bones")
		return [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var out := []
	var read := func() -> void:
		if out.is_empty():
			var palm := skel.get_bone_global_pose(ids[0])
			for k in range(1, ids.size()):
				out.append(palm.affine_inverse() * skel.get_bone_global_pose(ids[k]).origin)
	skel.skeleton_updated.connect(read)
	await get_tree().process_frame
	await get_tree().process_frame
	skel.skeleton_updated.disconnect(read)
	return out if out.size() == 3 else [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


## Distance from the avatar's right index, middle and thumb tips to the centre of its
## palm.
func _avatar_tip_distances() -> Array[float]:
	var skel := _avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	var ids := []
	for r: String in ["index_r3", "middle_r3", "thumb_r3"]:
		ids.append(bones.get(r, -1))
	if ids.has(-1):
		return [0.0, 0.0, 0.0]
	var pos: Dictionary = await Bench.read_bones(get_tree(), skel, ids)
	var palm := (_avatar.get_hand_frame(1) as Transform3D).origin
	var out: Array[float] = []
	for id: int in ids:
		out.append((pos[id] as Vector3).distance_to(palm))
	return out


## The right hand from the thumb side and from above (and both with TWO_HANDS).
func _photos(run: String, state: String) -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var cam := _sim.get_free_camera()
	var prefix := run.replace("/", "_") + "_" + state
	var center := _hand.global_position
	cam.look_from(center + Vector3(-0.22, 0.04, 0.0), center)
	await Bench.capture(get_tree(), _folder, prefix + "_side")
	cam.look_from(center + Vector3(0.02, 0.24, 0.1), center)
	await Bench.capture(get_tree(), _folder, prefix + "_back")
	if OS.has_environment("TWO_HANDS"):
		cam.look_from(Vector3(0.0, 1.45, -0.25), Vector3(0.0, 1.05, -0.43))
		await Bench.capture(get_tree(), _folder, prefix + "_both")
