#-------------------------------------------------------------------------------
# gxdk_body_slot.gd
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
class_name GXDKBodySlot
extends GXDKHandZone

## A spot on the player's body (a hip, the back, the chest, a shoulder) where items are kept.
##
## A child of a [GXDKBodyInventory], which moves it with the body every physics frame: to the
## avatar's bone when there is a full-body [GXDKPlayerAvatar], else to a point of a torso
## estimated from the head. It is a [GXDKHandZone]: a hand coming within
## [member GXDKHandZone.radius] emits [signal GXDKHandZone.hand_entered] (a [GXDKCues] child gives
## the soft pulse with [constant GXDKCues.HAND_ENTERED]).[br][br]
## A [GXDKInventoryHand] in the slot takes items out of its [member sections] (grip, then pull
## [member pull_distance] away); a held [GXDKInventoryItem] let go in it is stored in the first of
## them that accepts it.

## Where on the body.
enum Anchor {
	HIP_LEFT, ## Left hip.
	HIP_RIGHT, ## Right hip.
	BACK, ## Between the shoulder blades (over the shoulder).
	CHEST, ## In front of the chest.
	SHOULDER_LEFT, ## On top of the left shoulder.
	SHOULDER_RIGHT, ## On top of the right shoulder.
	BONE, ## On [member bone_name] of the avatar (the estimated torso without one).
	FREE, ## Where it is placed under the [GXDKBodyInventory]: not moved.
}

## Group of every body slot (the desktop simulator moves a hand to them with [kbd]B[/kbd]).
const GROUP := &"gxdk_body_slot"

## Where on the body.
@export var anchor: Anchor = Anchor.HIP_RIGHT:
	set(value):
		anchor = value
		notify_property_list_changed()
		update_configuration_warnings()

## Bone (name in the model's skeleton) for [constant BONE].
@export var bone_name: String = ""

## Extra transform in the torso's space (X right, Y up, -Z forward), applied on top of the
## anchor's point.
@export var offset: Transform3D = Transform3D()

## Ids of the [GXDKInventorySection]s kept here, in the order they are tried when storing.
@export var sections: Array[StringName] = []:
	set(value):
		sections = value
		update_configuration_warnings()

## Distance (m) the gripping hand has to go beyond [member GXDKHandZone.radius] to take the item
## out or open the view.
@export_range(0.02, 0.5, 0.01, "suffix:m") var pull_distance: float = 0.15


func _init() -> void:
	radius = 0.1
	hold_time = 0.0


func _ready() -> void:
	super()
	add_to_group(GROUP)


## The [GXDKBodyInventory] this slot belongs to (its parent), or null.
func get_body_inventory() -> GXDKBodyInventory:
	return get_parent() as GXDKBodyInventory


## The tiles of this slot's sections, as [method GXDKInventory.get_all_entries] gives them.
func get_entries() -> Array[Dictionary]:
	var body := get_body_inventory()
	if not body or not body.get_inventory():
		return []
	return body.get_inventory().get_all_entries(sections)


## True if [param point] is [member pull_distance] beyond the edge of the slot.
func is_pulled_out(point: Vector3) -> bool:
	return global_position.distance_to(point) > radius + pull_distance


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not get_parent() is GXDKBodyInventory:
		warnings.append("GXDKBodySlot must be a child of a GXDKBodyInventory.")
	if sections.is_empty():
		warnings.append("List the ids of the sections kept in this slot.")
	if anchor == Anchor.BONE and bone_name.is_empty():
		warnings.append("Set the bone name for the BONE anchor.")
	return warnings


func _validate_property(property: Dictionary) -> void:
	if property.name == "bone_name" and anchor != Anchor.BONE:
		property.usage = PROPERTY_USAGE_NO_EDITOR | PROPERTY_USAGE_STORAGE
