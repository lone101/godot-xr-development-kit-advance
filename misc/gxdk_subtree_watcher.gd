#-------------------------------------------------------------------------------
# gxdk_subtree_watcher.gd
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
class_name GXDKSubtreeWatcher
extends RefCounted

## Tells when a node enters or leaves a subtree, without listening to the whole [SceneTree].
##
## [method watch] connects [signal Node.child_entered_tree] and [signal Node.child_exiting_tree]
## of a root node and of every node below it (internal children included); the nodes that enter
## later are connected as they arrive. [signal changed] is emitted for each node that enters or
## leaves, so a node can keep a cache of what is below the player (hands, pickups, the camera) and
## rebuild it only when something changes, instead of scanning the subtree every frame.
## [SceneTree.node_added] would do the same, but it is called for every node of the game
## (bullets, particles).

## Emitted when [param node] enters or leaves the watched subtree (once per node, also for the
## children of a subtree that is added or removed at once).
signal changed(node: Node)

#region Private variables
var _root: Node
#endregion


#region Public functions
## Starts watching [param root] and everything below it (stops watching the previous root).
func watch(root: Node) -> void:
	unwatch()
	_root = root
	if is_instance_valid(root):
		_connect(root)


## Stops watching.
func unwatch() -> void:
	if is_instance_valid(_root):
		_disconnect(_root)
	_root = null


## The node being watched, or null.
func get_root() -> Node:
	return _root if is_instance_valid(_root) else null
#endregion


#region Private functions
func _connect(node: Node) -> void:
	if not node.child_entered_tree.is_connected(_on_child_entered):
		node.child_entered_tree.connect(_on_child_entered)
		node.child_exiting_tree.connect(_on_child_exiting)
	for child in node.get_children(true):
		_connect(child)


func _disconnect(node: Node) -> void:
	if node.child_entered_tree.is_connected(_on_child_entered):
		node.child_entered_tree.disconnect(_on_child_entered)
		node.child_exiting_tree.disconnect(_on_child_exiting)
	for child in node.get_children(true):
		_disconnect(child)


func _on_child_entered(node: Node) -> void:
	# Its own children enter after it and report to it.
	_connect(node)
	changed.emit(node)


func _on_child_exiting(node: Node) -> void:
	# It may be moved somewhere else: forget it (it reconnects if it comes back).
	_disconnect(node)
	changed.emit(node)
#endregion
