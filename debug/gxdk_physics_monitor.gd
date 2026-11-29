#-------------------------------------------------------------------------------
# gxdk_physics_monitor.gd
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

class_name GXDKPhysicsMonitor
extends Node

## Counts the scene's awake [RigidBody3D]s, to watch it on the headset (KIT-09).
##
## With Jolt, [code]PhysicsServer3D.get_process_info(INFO_ACTIVE_OBJECTS)[/code] always returns 0,
## so this node walks the scene every [member update_interval] seconds and counts the bodies by
## state. The numbers show in Godot's debugger, [i]Monitors[/i] tab, [code]GXDK[/code] group
## (also with the game on the Quest and the remote debugger), with the [signal counts_changed]
## signal and, if [member print_to_console] is on, in the console.[br]
## Add it to the scene or as an autoload. To count by hand there is [method count_bodies].[br]
## It also says whether the project uses Jolt ([method is_jolt]); the plugin uses it to warn in
## the editor.

## Emitted when a number changes: [param counts] is what [method count_bodies] returns.
signal counts_changed(counts: Dictionary)

## The 3D physics engine setting and the value that enables Jolt.
const PHYSICS_ENGINE_SETTING := "physics/3d/physics_engine"
const JOLT := "Jolt Physics"
## Group of the monitors in the debugger.
const MONITOR_PREFIX := "GXDK/"

## Count or not. Off, it neither walks the scene nor updates the monitors.
@export var enabled: bool = true

## Seconds between counts. Walking the scene costs, so it is best not to do it every frame.
@export_range(0.1, 10.0, 0.1, "suffix:s") var update_interval: float = 0.5

## Node to count from. Empty: the tree's root (the whole scene, autoloads included).
@export var root_path: NodePath

## Print the numbers to the console every time they change.
@export var print_to_console: bool = false

## Last count (see [method count_bodies]).
var counts: Dictionary = _empty_counts()

var _elapsed: float = 0.0


## [code]true[/code] if the project asks for Jolt. With [code]DEFAULT[/code], Godot 4.7 uses Godot
## Physics, where an awake body costs three times as much and stacks never sleep (KIT-09).
static func is_jolt() -> bool:
	return str(ProjectSettings.get_setting(PHYSICS_ENGINE_SETTING, "DEFAULT")) == JOLT


## Text of the warning when the project does not use Jolt, or empty if it does.
static func get_engine_warning() -> String:
	if is_jolt():
		return ""
	return ("GXDK: the 3D physics engine is \"%s\", not Jolt. GXDK is tuned for Jolt: set "
		+ "Project Settings > Physics > 3D > Physics Engine to \"Jolt Physics\".") \
		% ProjectSettings.get_setting(PHYSICS_ENGINE_SETTING, "DEFAULT")


## Counts the [RigidBody3D]s hanging from [param root] (included) and returns a dictionary with
## [code]total[/code], [code]awake[/code] (neither sleeping nor frozen), [code]sleeping[/code],
## [code]frozen[/code] and [code]cannot_sleep[/code] (with [member RigidBody3D.can_sleep] off and
## not frozen). [PhysicalBone3D]s do not count.
static func count_bodies(root: Node) -> Dictionary:
	var result := _empty_counts()
	if not root:
		return result
	var bodies: Array[Node] = root.find_children("*", "RigidBody3D", true, false)
	if root is RigidBody3D:
		bodies.append(root)
	for node in bodies:
		var body := node as RigidBody3D
		if not body.is_inside_tree():
			continue
		result.total += 1
		if body.freeze:
			result.frozen += 1
		elif body.sleeping:
			result.sleeping += 1
		else:
			result.awake += 1
			if not body.can_sleep:
				result.cannot_sleep += 1
	return result


func _enter_tree() -> void:
	for key: String in counts:
		var id: String = MONITOR_PREFIX + "rigid_bodies_" + key
		if not Performance.has_custom_monitor(id):
			Performance.add_custom_monitor(id, _get_count.bind(key))


func _exit_tree() -> void:
	for key: String in counts:
		var id: String = MONITOR_PREFIX + "rigid_bodies_" + key
		if Performance.has_custom_monitor(id):
			Performance.remove_custom_monitor(id)


func _ready() -> void:
	if not Engine.is_editor_hint() and not is_jolt():
		push_warning(get_engine_warning())
	update_counts()


func _process(delta: float) -> void:
	if not enabled or Engine.is_editor_hint():
		return
	_elapsed += delta
	if _elapsed >= update_interval:
		_elapsed = 0.0
		update_counts()


## Counts now (without waiting for [member update_interval]) and returns the count.
func update_counts() -> Dictionary:
	var root: Node = get_node_or_null(root_path) if not root_path.is_empty() else get_tree().root
	var new_counts := count_bodies(root)
	if new_counts != counts:
		counts = new_counts
		counts_changed.emit(counts)
		if print_to_console:
			print("GXDK physics: %d rigid bodies, %d awake (%d can't sleep), %d sleeping, %d frozen"
				% [counts.total, counts.awake, counts.cannot_sleep, counts.sleeping, counts.frozen])
	return counts


func _get_count(key: String) -> int:
	return counts.get(key, 0)


static func _empty_counts() -> Dictionary:
	return {"total": 0, "awake": 0, "sleeping": 0, "frozen": 0, "cannot_sleep": 0}
