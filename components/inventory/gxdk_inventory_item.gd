#-------------------------------------------------------------------------------
# gxdk_inventory_item.gd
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
class_name GXDKInventoryItem
extends Node

## Marks a grabbable body as an inventory item, so it can be stored in a [GXDKInventory].
##
## A child of a [RigidBody3D] (usually the root of [member GXDKItemDefinition.scene]). Without it
## a body dropped in a body slot is not stored. The body may save its own state when stored with
## [code]_xr_inventory_save() -> Dictionary[/code] and get it back when taken out with
## [code]_xr_inventory_load(state: Dictionary)[/code]; an item with state takes a tile of its own.
## [br][br]
## In the item's own scene ([member GXDKItemDefinition.scene]) use [member item_id] instead of
## [member item]: the definition already points at the scene, and a scene and a resource that load
## each other cannot be loaded. The id is looked up in the inventory
## ([method GXDKInventory.find_item], so the definition must be in its
## [member GXDKInventory.item_library]).

## What this body is.
@export var item: GXDKItemDefinition:
	set(value):
		item = value
		update_configuration_warnings()

## Id of the definition, looked up in the inventory when [member item] is empty.
@export var item_id: StringName = &"":
	set(value):
		item_id = value
		update_configuration_warnings()

## If disabled, the body cannot be stored.
@export var enabled: bool = true


## The enabled [GXDKInventoryItem] child of [param body], or null.
static func get_item_node(body: Node) -> GXDKInventoryItem:
	if not is_instance_valid(body):
		return null
	for child in body.get_children():
		if child is GXDKInventoryItem and (child as GXDKInventoryItem).enabled:
			return child
	return null


## The definition of this body: [member item], or [member item_id] found in [param inventory].
func get_definition(inventory: GXDKInventory = null) -> GXDKItemDefinition:
	if item:
		return item
	if inventory and item_id != &"":
		return inventory.find_item(item_id)
	return null


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not item and item_id == &"":
		warnings.append("Set the item definition (or its id).")
	if not get_parent() is PhysicsBody3D:
		warnings.append("GXDKInventoryItem must be a child of a grabbable PhysicsBody3D.")
	return warnings
