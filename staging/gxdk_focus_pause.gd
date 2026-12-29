#-------------------------------------------------------------------------------
# gxdk_focus_pause.gd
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

class_name GXDKFocusPause
extends Node


## Reacts when the app loses input focus and when it gets it back.
##
## On the Quest the app loses input focus when the system menu opens (the Meta button), when a
## system dialog shows up or when the headset is taken off: the OpenXR session goes from
## [i]focused[/i] to [i]visible[/i] and the runtime stops sending input. This node tells that
## loss from the [i]visible[/i] state the session goes through before its first focus, and
## meanwhile:[br]
## - hides the mesh and the ghost hand of every [GXDKCollisionHand] and the [GXDKPlayerAvatar] that
##   draws them ([member hide_hands]), and the nodes in the [constant HIDDEN_GROUP] group;[br]
## - pauses the [SceneTree] if [member pause_tree] is on.[br]
## It emits [signal focus_lost] and [signal focus_regained] in any case. A game with its own pause
## menu leaves [member pause_tree] off and opens that menu on [signal focus_lost], so the player
## decides when to go on. Without a headset no signal comes: [method notify_focus] does the same
## from code (tests, a key in the desktop simulator).[br][br]
## Nothing changes for a game that does not add this node. Add one per game, under the staging or
## an autoload. GXDK Advance (fork issue #116).


## Emitted when the app loses input focus after having had it.
signal focus_lost

## Emitted when the app gets input focus back after a [signal focus_lost].
signal focus_regained


## Nodes ([Node3D] or [CanvasItem]) hidden while the app has no focus, besides the hands.
const HIDDEN_GROUP := &"gxdk_hidden_without_focus"


## Hides the mesh and the ghost hand of every [GXDKCollisionHand], and every [GXDKPlayerAvatar]
## (its arms or its body), while there is no focus, also the ones that enter the tree meanwhile.
## Collisions, tracking and what the hand holds do not change.
@export var hide_hands : bool = true:
	set(value):
		hide_hands = value
		if _lost:
			_hide_hands(value)

## Pauses the [SceneTree] while there is no focus. A tree the game had already paused is left
## as it is, and stays paused when focus comes back.
@export var pause_tree : bool = false

## With [member pause_tree], unpauses the tree when focus comes back. Off, the tree stays paused
## until [method resume].
@export var resume_on_focus : bool = true


# True between a focus_lost and the next focus_regained.
var _lost : bool = false

# True once the runtime has reported focus (the session is visible before its first focus).
var _had_focus : bool = false

# True while the tree is paused by this node.
var _paused_tree : bool = false

# Instance id -> visible before hiding, of the avatars and nodes of HIDDEN_GROUP this node hid.
var _hidden_nodes : Dictionary[int, bool] = {}

# Instance ids of the hands this node hid.
var _hidden_hands : Array[int] = []

# The OpenXR interface whose signals are connected, or null.
var _openxr : OpenXRInterface


## Returns [code]true[/code] between [signal focus_lost] and [signal focus_regained].
func is_focus_lost() -> bool:
	return _lost


## Handles a change of focus as if the runtime had reported it after the app had focus: without
## a headset (tests, the desktop) no signal comes.
func notify_focus(focused : bool) -> void:
	_had_focus = true
	_set_focus(focused)


## Unpauses the tree if this node paused it, for [member resume_on_focus] off. It does nothing
## while there is no focus.
func resume() -> void:
	if _lost or not _paused_tree:
		return
	_paused_tree = false
	get_tree().paused = false


func _enter_tree() -> void:
	# Created once XR has focus (a stage, a late autoload): a later visible state is a loss.
	_had_focus = GXDKStartXR.is_xr_active()
	_openxr = XRServer.find_interface("OpenXR") as OpenXRInterface
	if _openxr:
		_openxr.session_visible.connect(_on_session_visible)
		_openxr.session_focussed.connect(_on_session_focussed)
		# Safety net: stopping comes after visible.
		_openxr.session_stopping.connect(_on_session_visible)


func _exit_tree() -> void:
	if _openxr:
		_openxr.session_visible.disconnect(_on_session_visible)
		_openxr.session_focussed.disconnect(_on_session_focussed)
		_openxr.session_stopping.disconnect(_on_session_visible)
		_openxr = null

	# Leave nothing hidden or paused behind.
	if _lost:
		_lost = false
		_set_hidden(false)
	if _paused_tree:
		_paused_tree = false
		get_tree().paused = false


func _on_session_visible() -> void:
	# Before the first focus the session is visible too: that is not a loss.
	if _had_focus:
		_set_focus(false)


func _on_session_focussed() -> void:
	_had_focus = true
	_set_focus(true)


func _set_focus(focused : bool) -> void:
	if focused != _lost:
		return
	_lost = not focused

	if _lost:
		_set_hidden(true)
		if pause_tree and not get_tree().paused:
			_paused_tree = true
			get_tree().paused = true
		focus_lost.emit()
	else:
		_set_hidden(false)
		if _paused_tree and resume_on_focus:
			_paused_tree = false
			get_tree().paused = false
		focus_regained.emit()


# Hides, or shows again, the hands and the nodes of HIDDEN_GROUP. Meanwhile, the ones that enter
# the tree (a stage loaded without focus) are hidden too.
func _set_hidden(hidden : bool) -> void:
	if hidden:
		get_tree().node_added.connect(_on_node_added)
		for node in get_tree().get_nodes_in_group(HIDDEN_GROUP):
			_hide_node(node)
	else:
		get_tree().node_added.disconnect(_on_node_added)
		for id : int in _hidden_nodes.keys():
			_show_node(id)

	_hide_hands(hidden and hide_hands)


func _hide_hands(hidden : bool) -> void:
	if hidden:
		for node in get_tree().root.find_children("*", "Node3D", true, false):
			if node is GXDKCollisionHand:
				_hide_hand(node)
			elif node is GXDKPlayerAvatar:
				_hide_node(node)
		return

	for id in _hidden_hands:
		if is_instance_id_valid(id):
			(instance_from_id(id) as GXDKCollisionHand).set_visuals_hidden_by(self, false)
	_hidden_hands.clear()

	for id : int in _hidden_nodes.keys():
		var node := instance_from_id(id) as GXDKPlayerAvatar if is_instance_id_valid(id) else null
		if node and not node.is_in_group(HIDDEN_GROUP):
			_show_node(id)


func _hide_hand(hand : GXDKCollisionHand) -> void:
	var id := hand.get_instance_id()
	if not _hidden_hands.has(id):
		_hidden_hands.push_back(id)
		hand.set_visuals_hidden_by(self, true)


func _hide_node(node : Node) -> void:
	if not (node is Node3D or node is CanvasItem):
		return
	var id := node.get_instance_id()
	if not _hidden_nodes.has(id):
		_hidden_nodes[id] = node.get(&"visible")
		node.set(&"visible", false)


func _show_node(id : int) -> void:
	# The game may have freed it, or shown it by itself.
	var node : Node = instance_from_id(id) if is_instance_id_valid(id) else null
	if node and not node.get(&"visible"):
		node.set(&"visible", _hidden_nodes[id])
	_hidden_nodes.erase(id)


func _on_node_added(node : Node) -> void:
	if hide_hands and node is GXDKCollisionHand:
		_hide_hand(node)
	elif node.is_in_group(HIDDEN_GROUP) or (hide_hands and node is GXDKPlayerAvatar):
		_hide_node(node)
