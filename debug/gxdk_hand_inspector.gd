#-------------------------------------------------------------------------------
# gxdk_hand_inspector.gd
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

class_name GXDKHandInspector
extends Node

## Shows what each hand points at, would grab, holds and snaps, to debug interactions.
##
## Every [member update_interval] seconds it walks the scene and builds a report: per
## [GXDKCollisionHand], the node its [GXDKPointer] has in focus, the body its [GXDKPickup] would
## grab now (the highlighted one), the body it holds and its [GXDKGrabPoint], whether it climbs,
## and the hand's active target overrides (with their priority); and every [GXDKSnapZone] with
## what it holds. It shows the report:[br]
## - in Godot's debugger, [i]GXDK Hands[/i] tab (the plugin's debugger view), also with the game
## on the Quest and the remote debugger;[br]
## - as numbers in the [i]Monitors[/i] tab, [code]GXDK[/code] group, next to the
## [GXDKPhysicsMonitor] ones: [code]hands_pointing[/code], [code]hands_near[/code],
## [code]hands_holding[/code], [code]snap_zones_total[/code] and [code]snap_zones_filled[/code];
## [br]
## - optionally in the headset ([member show_overlay]): a text in front of the camera;[br]
## - with [signal report_changed] and [method get_report] / [method get_text] for other code.[br]
## Add it to the scene or as an autoload.

## Emitted when the report changes (see [method get_report]).
signal report_changed(report: Dictionary)

## Group of the monitors in the debugger (the same as [GXDKPhysicsMonitor]).
const MONITOR_PREFIX := "GXDK/"
## Prefix of the messages to the editor's debugger.
const DEBUGGER_PREFIX := "gxdk_hands"
## Message with the report.
const DEBUGGER_MESSAGE := "gxdk_hands:report"
const _MONITORS := ["hands_pointing", "hands_near", "hands_holding", "snap_zones_total",
	"snap_zones_filled"]

#region Export variables
## Inspect or not. Off, it neither walks the scene nor sends anything.
@export var enabled: bool = true

## Seconds between reports. Walking the scene costs, so it is best not to do it every frame.
@export_range(0.05, 10.0, 0.05, "suffix:s") var update_interval: float = 0.25

## Node to inspect from. Empty: the tree's root (the whole scene, autoloads included).
@export var root_path: NodePath

## Send the report to the editor's debugger ([i]GXDK Hands[/i] tab) while it is attached.
@export var send_to_debugger: bool = true

@export_group("Overlay", "overlay_")

## Shows the report as a text in front of the camera (in the headset).
@export var show_overlay: bool = false:
	set(value):
		show_overlay = value
		if is_inside_tree():
			_update_overlay()

## Position of the text in the camera's space.
@export var overlay_offset: Vector3 = Vector3(0.0, -0.22, -0.6)

## Size of a pixel of the text, in metres.
@export_range(0.0001, 0.01, 0.0001, "suffix:m") var overlay_pixel_size: float = 0.0007

## Render layers of the text.
@export_flags_3d_render var overlay_layers: int = 1
#endregion

#region Private variables
var _report: Dictionary = _empty_report()
var _numbers: Dictionary = {}
var _elapsed: float = 0.0
var _overlay: Label3D
#endregion


#region Public functions
## Last report: [code]hands[/code] (an array with a dictionary per hand: [code]side[/code]
## ("left" or "right"), [code]hand[/code], [code]pointing_at[/code], [code]near[/code],
## [code]holding[/code], [code]grab_point[/code], [code]climbing[/code] and
## [code]overrides[/code], an array of [code]{target, priority}[/code], first the active one) and
## [code]snap_zones[/code] (an array of [code]{zone, holding}[/code]). Nodes go as their names;
## an empty string is nothing.
func get_report() -> Dictionary:
	return _report


## The report as text, one line per hand and one for the snap zones.
func get_text() -> String:
	return report_to_text(_report)


## Inspects now (without waiting for [member update_interval]) and returns the report.
func update_report() -> Dictionary:
	var root: Node = get_node_or_null(root_path) if not root_path.is_empty() else get_tree().root
	var report := inspect(root)
	_numbers = report_numbers(report)
	if report != _report:
		_report = report
		report_changed.emit(_report)
		if send_to_debugger and EngineDebugger.is_active():
			EngineDebugger.send_message(DEBUGGER_MESSAGE, [_report])
	_update_overlay()
	return _report


## Builds the report of the hands and snap zones hanging from [param root].
static func inspect(root: Node) -> Dictionary:
	var report := _empty_report()
	if not root:
		return report
	for node in root.find_children("*", "GXDKCollisionHand", true, false):
		var hand := node as GXDKCollisionHand
		if hand.is_inside_tree():
			report.hands.append(_inspect_hand(hand))
	report.hands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.side < b.side)
	for node in root.find_children("*", "GXDKSnapZone", true, false):
		var zone := node as GXDKSnapZone
		if zone.is_inside_tree():
			report.snap_zones.append({
				"zone": str(zone.name),
				"holding": _name_of(zone.get_captured_node()),
			})
	return report


## The numbers of the monitors of [param report].
static func report_numbers(report: Dictionary) -> Dictionary:
	var numbers := {}
	for key: String in _MONITORS:
		numbers[key] = 0
	for hand: Dictionary in report.get("hands", []):
		if hand.pointing_at != "":
			numbers.hands_pointing += 1
		if hand.near != "":
			numbers.hands_near += 1
		if hand.holding != "":
			numbers.hands_holding += 1
	for zone: Dictionary in report.get("snap_zones", []):
		numbers.snap_zones_total += 1
		if zone.holding != "":
			numbers.snap_zones_filled += 1
	return numbers


## [param report] as text, one line per hand and one for the snap zones.
static func report_to_text(report: Dictionary) -> String:
	var lines: PackedStringArray = []
	for hand: Dictionary in report.get("hands", []):
		var parts: PackedStringArray = []
		parts.append("points at " + _or_none(hand.pointing_at))
		parts.append("near " + _or_none(hand.near))
		var holds := "holds " + _or_none(hand.holding)
		if hand.grab_point != "":
			holds += " by " + hand.grab_point
		if hand.climbing:
			holds += " (climbing)"
		parts.append(holds)
		var overrides: PackedStringArray = []
		for o: Dictionary in hand.overrides:
			overrides.append("%s [%d]" % [o.target, o.priority])
		parts.append("overrides " + (", ".join(overrides) if not overrides.is_empty() else "-"))
		lines.append("%s hand: %s" % [str(hand.side).capitalize(), " · ".join(parts)])
	var zones: PackedStringArray = []
	for zone: Dictionary in report.get("snap_zones", []):
		zones.append("%s: %s" % [zone.zone, _or_none(zone.holding)])
	lines.append("Snap zones: " + (", ".join(zones) if not zones.is_empty() else "-"))
	return "\n".join(lines)
#endregion


#region Private functions
func _enter_tree() -> void:
	for key: String in _MONITORS:
		var id: String = MONITOR_PREFIX + key
		if not Performance.has_custom_monitor(id):
			Performance.add_custom_monitor(id, _get_number.bind(key))


func _exit_tree() -> void:
	for key: String in _MONITORS:
		var id: String = MONITOR_PREFIX + key
		if Performance.has_custom_monitor(id):
			Performance.remove_custom_monitor(id)
	if _overlay:
		_overlay.queue_free()
		_overlay = null


func _process(delta: float) -> void:
	if not enabled or Engine.is_editor_hint():
		return
	_elapsed += delta
	if _elapsed >= update_interval:
		_elapsed = 0.0
		update_report()


func _get_number(key: String) -> int:
	return _numbers.get(key, 0)


func _update_overlay() -> void:
	if not show_overlay or Engine.is_editor_hint():
		if _overlay:
			_overlay.visible = false
		return
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	if not _overlay or _overlay.get_parent() != camera:
		if _overlay:
			_overlay.queue_free()
		_overlay = Label3D.new()
		_overlay.name = "GXDKHandInspectorOverlay"
		_overlay.no_depth_test = true
		_overlay.render_priority = 10
		_overlay.font_size = 32
		_overlay.outline_size = 8
		_overlay.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_overlay.width = 1600.0
		_overlay.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		camera.add_child(_overlay, false, Node.INTERNAL_MODE_BACK)
	_overlay.position = overlay_offset
	_overlay.pixel_size = overlay_pixel_size
	_overlay.layers = overlay_layers
	_overlay.text = get_text()
	_overlay.visible = true


static func _inspect_hand(hand: GXDKCollisionHand) -> Dictionary:
	var result := {
		"side": "left" if hand.hand == 0 else "right",
		"hand": str(hand.name),
		"pointing_at": "",
		"near": "",
		"holding": "",
		"grab_point": "",
		"climbing": false,
		"overrides": [],
	}
	var pointers := hand.find_children("*", "GXDKPointer", true, false)
	if not pointers.is_empty():
		var pointer := pointers[0] as GXDKPointer
		if pointer.enabled:
			result.pointing_at = _name_of(pointer.get_focused())
	var pickups := hand.find_children("*", "GXDKPickup", true, false)
	if not pickups.is_empty():
		var pickup := pickups[0] as GXDKPickup
		result.holding = _name_of(pickup.get_picked_up())
		result.grab_point = _name_of(pickup.get_picked_up_grab_point())
		result.climbing = pickup.is_climbing()
		if result.holding == "" and pickup.enabled:
			result.near = _name_of(pickup.get_closest_body())
	for o: Dictionary in hand.get_target_overrides():
		result.overrides.append({"target": _name_of(o.target), "priority": o.priority})
	return result


static func _name_of(node: Object) -> String:
	if node is Node and is_instance_valid(node):
		return str((node as Node).name)
	return ""


static func _or_none(text: String) -> String:
	return text if text != "" else "-"


static func _empty_report() -> Dictionary:
	return {"hands": [], "snap_zones": []}
#endregion
