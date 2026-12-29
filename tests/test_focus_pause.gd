#-------------------------------------------------------------------------------
# test_focus_pause.gd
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

## Headless test of [GXDKFocusPause] (fork issue #116). The OpenXR signals are simulated: the
## handlers they are connected to, and [method GXDKFocusPause.notify_focus].[br]
## - start-up: the session is visible before its first focus, which is not a loss;[br]
## - each loss and return gives one signal, also when the runtime reports it twice (visible, then
##   stopping) or both come in the same frame;[br]
## - the hands' meshes, the avatar that draws them and the nodes of the group hide and come
##   back as they were, with the ones that enter the tree or are freed meanwhile, and
##   [member GXDKFocusPause.hide_hands] changed;[br]
## - by default the tree is not paused; with [member GXDKFocusPause.pause_tree] it is, and it
##   goes on by itself or with [method GXDKFocusPause.resume]; a tree the game had paused stays
##   paused;[br]
## - a node removed without focus leaves nothing hidden or paused.[br]
## Usage: [code]res://tests/test_focus_pause.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var _pause: GXDKFocusPause
var _hands: Array[GXDKCollisionHand] = []
var _avatar: Node3D
var _failures: Array[String] = []
var _lost := 0
var _regained := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Bench.add_environment(self)
	var player := Bench.make_player(0)
	add_child(player)
	for side: String in ["Left", "Right"]:
		_hands.push_back(player.get_node("XROrigin3D/%sCollisionHand" % side))
	_avatar = player.get_node("XROrigin3D/GXDKPlayerAvatar")
	await Bench.physics_frames(get_tree(), 5)

	_pause = _new_pause()
	_test_start_up()
	_test_signals()
	await _test_hidden()
	_test_pause_tree()
	_test_removed()
	Bench.finish(get_tree(), "focus_pause", _failures)


func _test_start_up() -> void:
	_pause._on_session_visible()
	_expect_state("visible before the first focus", false, 0, 0)
	_pause._on_session_focussed()
	_expect_state("first focus", false, 0, 0)


func _test_signals() -> void:
	_pause._on_session_visible()
	_expect_state("visible", true, 1, 0)
	_pause._on_session_visible()
	_expect_state("visible and stopping", true, 1, 0)
	_expect(not get_tree().paused, "the tree is paused by default")
	_pause._on_session_focussed()
	_expect_state("focused again, same frame", false, 1, 1)
	_pause._on_session_focussed()
	_expect_state("focused twice", false, 1, 1)
	_pause.notify_focus(false)
	_expect_state("notify_focus(false)", true, 2, 1)
	_pause.notify_focus(true)
	_expect_state("notify_focus(true)", false, 2, 2)


func _test_hidden() -> void:
	var shown := _grouped(true)
	var not_shown := _grouped(false)
	var freed := _grouped(true)
	add_child(shown)
	add_child(not_shown)
	add_child(freed)
	_expect_hands("with focus", true)

	_pause.notify_focus(false)
	_expect_hands("without focus", false)
	_expect(not shown.visible, "a node of the group is still visible")
	freed.free()
	var late := _grouped(true)
	add_child(late)
	_expect(not late.visible, "a node of the group added without focus is visible")
	var late_player := Bench.make_player(0)
	add_child(late_player)
	await Bench.physics_frames(get_tree(), 5)
	var late_hand: GXDKCollisionHand = late_player.get_node("XROrigin3D/LeftCollisionHand")
	_expect(not _mesh_visible(late_hand), "a hand added without focus is visible")
	var late_avatar: Node3D = late_player.get_node("XROrigin3D/GXDKPlayerAvatar")
	_expect(not late_avatar.visible, "an avatar added without focus is visible")
	_pause.hide_hands = false
	_expect_hands("hide_hands off without focus", true)
	_pause.hide_hands = true
	_expect_hands("hide_hands on without focus", false)

	_pause.notify_focus(true)
	_expect_hands("focus back", true)
	_expect(_mesh_visible(late_hand) and late_avatar.visible,
		"a hand or an avatar added without focus stays hidden")
	_expect(shown.visible and late.visible, "a node of the group stays hidden")
	_expect(not not_shown.visible, "a node hidden by the game is shown")
	late_player.free()

	_pause.hide_hands = false
	_pause.notify_focus(false)
	_expect_hands("hide_hands off", true)
	_pause.notify_focus(true)
	_pause.hide_hands = true


func _test_pause_tree() -> void:
	_pause.pause_tree = true
	_pause.notify_focus(false)
	_expect(get_tree().paused, "pause_tree does not pause")
	_pause.notify_focus(true)
	_expect(not get_tree().paused, "the tree does not go on with resume_on_focus")

	_pause.resume_on_focus = false
	_pause.notify_focus(false)
	_pause.resume()
	_expect(get_tree().paused, "resume() goes on without focus")
	_pause.notify_focus(true)
	_expect(get_tree().paused, "the tree goes on with resume_on_focus off")
	_pause.resume()
	_expect(not get_tree().paused, "resume() does not unpause")

	_pause.resume_on_focus = true
	get_tree().paused = true
	_pause.notify_focus(false)
	_pause.notify_focus(true)
	_pause.resume()
	_expect(get_tree().paused, "a tree paused by the game goes on")
	get_tree().paused = false


func _test_removed() -> void:
	_pause.notify_focus(false)
	_expect(get_tree().paused, "pause_tree does not pause before removing the node")
	_pause.free()
	_expect(not get_tree().paused, "a removed node leaves the tree paused")
	_expect_hands("node removed", true)


func _new_pause() -> GXDKFocusPause:
	var pause := GXDKFocusPause.new()
	pause.focus_lost.connect(func() -> void: _lost += 1)
	pause.focus_regained.connect(func() -> void: _regained += 1)
	add_child(pause)
	return pause


func _grouped(shown: bool) -> Node3D:
	var node := Node3D.new()
	node.visible = shown
	node.add_to_group(GXDKFocusPause.HIDDEN_GROUP)
	return node


func _mesh_visible(hand: GXDKCollisionHand) -> bool:
	return hand._hand_mesh != null and hand._hand_mesh.visible


func _expect_hands(label: String, shown: bool) -> void:
	_expect(_avatar.visible == shown,
		"%s: the avatar is %s" % [label, "hidden" if shown else "visible"])
	for hand in _hands:
		_expect(_mesh_visible(hand) == shown,
			"%s: %s is %s" % [label, hand.name, "hidden" if shown else "visible"])


func _expect_state(label: String, lost: bool, losses: int, returns: int) -> void:
	_expect(_pause.is_focus_lost() == lost and _lost == losses and _regained == returns,
		"%s: lost %s, %d losses, %d returns" % [label, _pause.is_focus_lost(), _lost, _regained])


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures.push_back(message)
