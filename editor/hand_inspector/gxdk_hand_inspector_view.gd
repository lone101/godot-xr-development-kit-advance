#-------------------------------------------------------------------------------
# gxdk_hand_inspector_view.gd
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

extends VBoxContainer

## View of the "GXDK Hands" tab of Godot's debugger: shows the last report of a
## [GXDKHandInspector] in a tree (a branch per hand, one for the snap zones).
## Created by [code]gxdk_hand_inspector_debugger.gd[/code]; it is a plain [Control], so it also
## works outside the editor (the tests feed it a report).

var _status: Label
var _tree: Tree


func _init() -> void:
	name = "GXDK Hands"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_status = Label.new()
	_status.text = "Waiting for a GXDKHandInspector in the running game..."
	add_child(_status)
	_tree = Tree.new()
	_tree.columns = 2
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.set_column_expand(0, false)
	_tree.set_column_custom_minimum_width(0, 160)
	add_child(_tree)


## Shows [param report] (what [method GXDKHandInspector.get_report] returns).
func set_report(report: Dictionary) -> void:
	_tree.clear()
	var root := _tree.create_item()
	var hands: Array = report.get("hands", [])
	for hand: Dictionary in hands:
		var item := _row(root, "%s hand" % str(hand.get("side", "")).capitalize(),
			str(hand.get("hand", "")))
		_row(item, "Points at", hand.get("pointing_at", ""))
		_row(item, "Near (would grab)", hand.get("near", ""))
		var holding: String = hand.get("holding", "")
		if holding != "" and hand.get("grab_point", "") != "":
			holding += " by " + str(hand.grab_point)
		if hand.get("climbing", false):
			holding += " (climbing)"
		_row(item, "Holds", holding)
		var overrides: PackedStringArray = []
		for o: Dictionary in hand.get("overrides", []):
			overrides.append("%s [%d]" % [o.get("target", ""), o.get("priority", 0)])
		_row(item, "Target overrides", ", ".join(overrides))
	var zones := _row(root, "Snap zones", str(report.get("snap_zones", []).size()))
	for zone: Dictionary in report.get("snap_zones", []):
		_row(zones, str(zone.get("zone", "")), zone.get("holding", ""))
	_status.text = "%d hands, %d snap zones" % [hands.size(), report.get("snap_zones", []).size()]


## The tree as text, one row per line (for tests and copying).
func get_text() -> String:
	var lines: PackedStringArray = []
	var item := _tree.get_root()
	while item:
		if item != _tree.get_root():
			lines.append("%s: %s" % [item.get_text(0), item.get_text(1)])
		item = item.get_next_in_tree()
	return "\n".join(lines)


func _row(parent: TreeItem, label: String, value: String) -> TreeItem:
	var item := _tree.create_item(parent)
	item.set_text(0, label)
	item.set_text(1, value if value != "" else "-")
	return item
