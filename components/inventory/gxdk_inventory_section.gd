#-------------------------------------------------------------------------------
# gxdk_inventory_section.gd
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
class_name GXDKInventorySection
extends Resource

## One section of a [GXDKInventory]: its id, name, icon, how many tiles it has and what it accepts.
##
## An item is accepted when its [member GXDKItemDefinition.tags] share a tag with
## [member accept_tags], or the root of its scene (or the body being stored) is in one of
## [member accept_groups]. With both lists empty the section accepts anything.

## Unique id of the section within its inventory.
@export var id: StringName = &""

## Name shown in the tab of the inventory view.
@export var display_name: String = ""

## Icon shown in the tab of the inventory view.
@export var icon: Texture2D

## Number of tiles (a stack of a [member GXDKItemDefinition.stackable] item takes one tile).
@export_range(1, 99, 1) var capacity: int = 6

## Tags of the items it accepts ([member GXDKItemDefinition.tags]).
@export var accept_tags: Array[StringName] = []

## Groups of the bodies it accepts (the body being stored, or the root of the item's scene).
@export var accept_groups: Array[StringName] = []

## If true, an item taken out of this section cannot be left in the world: dropped anywhere but in
## a [GXDKSnapZone] or a body slot that stores it, it comes back to the inventory.
@export var keep_until_placed: bool = false


## True if [param item] (and, when given, the body [param body]) is accepted by this section.
func accepts(item: GXDKItemDefinition, body: Node = null) -> bool:
	if not item:
		return false
	if accept_tags.is_empty() and accept_groups.is_empty():
		return true
	for tag in item.tags:
		if accept_tags.has(tag):
			return true
	for group in accept_groups:
		if body and body.is_in_group(group):
			return true
		if item.get_scene_groups().has(group):
			return true
	return false
