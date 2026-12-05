#-------------------------------------------------------------------------------
# gxdk_item_definition.gd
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
class_name GXDKItemDefinition
extends Resource

## What an inventory item is: its id, name, icon, the scene taken out to the hand and how it stacks.
##
## One resource per kind of item, shared by every copy. [GXDKInventory] keeps how many there are;
## a [GXDKInventoryItem] on a grabbable body says which definition the body is, so it can be stored.
## The sections that accept it are decided by [member tags] and by the groups of the root of
## [member scene] (see [member GXDKInventorySection.accept_tags] and
## [member GXDKInventorySection.accept_groups]).

## Unique id, used to save and restore the inventory ([method GXDKInventory.to_dict]).
@export var id: StringName = &""

## Name shown in the inventory view.
@export var display_name: String = ""

## Icon shown in the tiles of the inventory view.
@export var icon: Texture2D

## Scene instantiated in the hand when the item is taken out. Its root should be a grabbable
## [RigidBody3D] with a [GXDKInventoryItem] child (so it can be stored again).
@export var scene: PackedScene

## If true, several copies share one tile up to [member max_stack].
@export var stackable: bool = false:
	set(value):
		stackable = value
		notify_property_list_changed()

## Copies per tile when [member stackable].
@export_range(1, 9999, 1) var max_stack: int = 1

## Tags matched by [member GXDKInventorySection.accept_tags].
@export var tags: Array[StringName] = []

## Section tried first by [method GXDKInventory.add] when no section is given (empty: the first
## section that accepts it).
@export var default_section: StringName = &""

var _scene_groups: Array[StringName] = []
var _scene_groups_read: bool = false


## Copies per tile: [member max_stack] if [member stackable], else 1.
func get_stack_size() -> int:
	return maxi(max_stack, 1) if stackable else 1


## Groups of the root of [member scene] (read once from the packed scene, without instancing it).
func get_scene_groups() -> Array[StringName]:
	if not _scene_groups_read:
		_scene_groups_read = true
		_scene_groups.clear()
		if scene:
			var state := scene.get_state()
			if state.get_node_count() > 0:
				for group in state.get_node_groups(0):
					_scene_groups.push_back(StringName(group))
	return _scene_groups


func _validate_property(property: Dictionary) -> void:
	if property.name == "max_stack" and not stackable:
		property.usage = PROPERTY_USAGE_NO_EDITOR | PROPERTY_USAGE_STORAGE
