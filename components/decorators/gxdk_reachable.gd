#-------------------------------------------------------------------------------
# gxdk_reachable.gd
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
class_name GXDKReachable
extends Node

## Lets a [GXDKLongReach] take this body from afar.
##
## A child of a [RigidBody3D]. Without it, the long reach ignores the body (opt-in per object).
## [member mode] says what the grip does when the hand aims at it: the body flies to the hand and
## becomes a normal grab ([constant PULL], with its [GXDKGrabPoint] and finger poses), or it is
## held where it is and moved along the ray ([constant HOLD_AT_RANGE]).

## What the long reach does with the body.
enum Mode {
	PULL, ## It flies to the hand and the [GXDKPickup] grabs it.
	HOLD_AT_RANGE, ## It stays at its distance and follows the ray.
}

## If disabled, the long reach ignores this body.
@export var enabled: bool = true

## What the long reach does with the body.
@export var mode: Mode = Mode.PULL

## Maximum distance from the hand, in metres. 0 uses the [member GXDKLongReach.max_distance] of
## the hand.
@export_range(0.0, 50.0, 0.1, "or_greater") var max_distance: float = 0.0


## The [GXDKReachable] child of [param body], or null.
static func get_reachable(body: Node) -> GXDKReachable:
	if not is_instance_valid(body):
		return null
	for child in body.get_children():
		if child is GXDKReachable:
			return child
	return null


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not get_parent() is RigidBody3D:
		warnings.push_back("This node must be a child of a RigidBody3D.")
	return warnings


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED:
		update_configuration_warnings()
