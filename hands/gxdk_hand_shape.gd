#-------------------------------------------------------------------------------
# gxdk_hand_shape.gd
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
class_name GXDKHandShape
extends Resource

## A pose of a tracked hand for [GXDKHandPoseSignals].
##
## Which fingers must be extended or curled, where the palm and the thumb must point, how long the
## hand must hold it before it counts and, optionally, an action the hand reports pressed while the
## pose lasts (so a pose can drive anything that reads the hand's input, like the
## [GXDKTeleport]'s [member GXDKTeleport.teleport_action]). The kit brings five in
## [code]hands/shapes/[/code]: open palm, fist, point, thumbs up and palm towards the head.

## What a finger must do.
enum FingerState {
	ANY, ## Anything.
	EXTENDED, ## Straight: its curl below [member GXDKHandPoseSignals.extended_below].
	CURLED, ## Closed: its curl above [member GXDKHandPoseSignals.curled_above].
}

## Where the palm or the thumb must point.
enum Direction {
	ANY, ## Anywhere.
	TOWARD_HEAD, ## Towards the head.
	AWAY_FROM_HEAD, ## Away from the head.
	UP, ## Up (the [XROrigin3D]'s up).
	DOWN, ## Down.
}

## Name of the pose in the signals of [GXDKHandPoseSignals].
@export var pose_name: StringName

@export_group("Fingers")

## The thumb.
@export var thumb: FingerState = FingerState.ANY

## The index finger.
@export var index: FingerState = FingerState.ANY

## The middle finger.
@export var middle: FingerState = FingerState.ANY

## The ring finger.
@export var ring: FingerState = FingerState.ANY

## The little finger.
@export var little: FingerState = FingerState.ANY

@export_group("Directions")

## Where the palm points.
@export var palm: Direction = Direction.ANY

## Where the thumb points (from its first joint to its tip).
@export var thumb_direction: Direction = Direction.ANY

## Largest angle between the palm or the thumb and its [enum Direction].
@export_range(5.0, 90.0, 1.0, "radians_as_degrees") var max_angle: float = deg_to_rad(45.0)

@export_group("Timing")

## Seconds the hand must hold the pose before it starts.
@export_range(0.0, 2.0, 0.01, "suffix:s") var hold_time: float = 0.1

## Seconds the hand must leave the pose before it ends.
@export_range(0.0, 2.0, 0.01, "suffix:s") var release_time: float = 0.1

@export_group("")

## Action the hand reports pressed while the pose lasts
## ([method GXDKCollisionHand.set_virtual_input]); empty, none.
@export var action: String = ""


## What finger [param finger] must do ([enum GXDKHandPoseSignals.Finger]).
func get_finger_state(finger: int) -> FingerState:
	match finger:
		0:
			return thumb
		1:
			return index
		2:
			return middle
		3:
			return ring
		4:
			return little
	return FingerState.ANY
