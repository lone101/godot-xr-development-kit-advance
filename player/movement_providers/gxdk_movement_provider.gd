#-------------------------------------------------------------------------------
# gxdk_movement_provider.gd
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
class_name GXDKMovementProvider
extends Node3D

## GXDKMovementProvider is a base class for nodes that provide movement
## functionality.
##
## These nodes are designed to work together with a GXDKLocomotionHandler node.

#region Export variables
## If ticked, this movement function is enabled
@export var enabled : bool = true

## Priority of this provider (GXDK Advance): it pauses while another node with a
## higher priority has control of the [GXDKLocomotionHandler], and it uses it
## when it takes control itself with [method take_control].
@export var priority : int = 0

## If ticked, this provider pauses while a node with a higher priority has
## control, or while [member GXDKLocomotionHandler.locomotion_enabled] is off.
@export var pauses_for_others : bool = true
#endregion

#region Private variables
var _character_body : CharacterBody3D
var _locomotion_handler : GXDKLocomotionHandler
#endregion

#region Private functions
# Find the locomotion handler related to this character body
func _get_locomotion_handler(character_body : CharacterBody3D) -> GXDKLocomotionHandler:
	if character_body:
		for child in character_body.get_children():
			if child is GXDKLocomotionHandler:
				return child

	return null


# Verifies if we have a valid configuration.
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()

	var character_body : CharacterBody3D = GXDK.get_character_body(self)
	var locomotion_handler : GXDKLocomotionHandler = _get_locomotion_handler(character_body)

	if not character_body:
		warnings.append("This node must have an CharacterBody3D ancestor")
	elif not locomotion_handler:
		warnings.append("Our ancestor CharacterBody3D node must have a GXDKLocomotionHandler node")

	# Return warnings
	return warnings


# Node was added to our scene tree
func _enter_tree():
	_character_body = GXDK.get_character_body(self)
	_locomotion_handler = _get_locomotion_handler(_character_body)


# Node was removed from our scene tree
func _exit_tree():
	release_control()
	_character_body = null
	_locomotion_handler = null


## Takes control of the locomotion with our [member priority]: the providers with
## a lower priority pause until [method release_control] (GXDK Advance).
func take_control() -> void:
	if _locomotion_handler:
		_locomotion_handler.request_control(self, priority)


## Releases the control taken with [method take_control].
func release_control() -> void:
	if _locomotion_handler:
		_locomotion_handler.release_control(self)


## Returns true if this provider has control of the locomotion now.
func has_control() -> bool:
	return _locomotion_handler != null and _locomotion_handler.get_active_provider() == self


## Returns true if this provider is paused now: another node with a higher
## priority has control, or locomotion is disabled in the handler.
func is_paused() -> bool:
	return _locomotion_handler != null and _locomotion_handler.is_provider_paused(self)


## Called by our locomotion handler.
func _process_locomotion(delta : float) -> void:
	# Virtual, on purpose not @abstract (GXDK Advance, P48): on Godot 4.8 an @abstract method
	# makes every extended class that does not implement it a parse error, and the base class
	# cannot be instanced; GDScript has no @virtual (KIT-54).

	# Implement on extended class.
	# Note: locomotion handler will perform move_and_slide and handle gravity,
	# you should implement code that further adjust velocity for this movement.
	pass
#endregion
