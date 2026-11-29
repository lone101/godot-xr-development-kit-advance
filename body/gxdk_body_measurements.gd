#-------------------------------------------------------------------------------
# gxdk_body_measurements.gd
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
class_name GXDKBodyMeasurements
extends Resource

## GXDK Body Measurements
##
## Measurements of the player's body left by [GXDKBodyCalibration]: standing eye height, arm
## length (shoulder→wrist) and arm span (wrist to wrist with the arms in a cross).[br]
## It is a normal resource: the game saves it wherever it wants, with
## [code]ResourceSaver.save(measurements, "user://body.tres")[/code] or, if it already has a
## [ConfigFile], with [method to_dictionary] and [method from_dictionary].[br]
## It does not depend on the avatar: [method apply_to] passes the measurements to a
## [GXDKPlayerAvatar] or a [GXDKPhysicalMovementHandler] if given one, and the game can read the
## properties and use them as it likes. 0 in a measurement = not measured.


#region Export variables
## Standing eye height, above the real floor (m). 0 = not calibrated.
@export_range(0.0, 2.5, 0.005, "suffix:m") var eye_height := 0.0
## Average arm length, from the shoulder to the wrist (m). It is the one
## [member GXDKPlayerAvatar.player_arm_length] uses. 0 = not calibrated.
@export_range(0.0, 1.0, 0.005, "suffix:m") var arm_length := 0.0
## Left arm length, from the shoulder to the wrist (m).
@export_range(0.0, 1.0, 0.005, "suffix:m") var left_arm_length := 0.0
## Right arm length, from the shoulder to the wrist (m).
@export_range(0.0, 1.0, 0.005, "suffix:m") var right_arm_length := 0.0
## Wrist-to-wrist arm span with the arms in a cross (m). The fingertip to fingertip one is this
## plus two hand lengths. 0 = not measured.
@export_range(0.0, 2.5, 0.005, "suffix:m") var arm_span := 0.0
## Shoulder width that comes from the span and the arm (m): [code]arm_span − 2 ×
## arm_length[/code]. 0 = the span was not measured.
@export_range(0.0, 1.0, 0.005, "suffix:m") var shoulder_width := 0.0
## When it was measured (Unix seconds). 0 = never.
@export var calibrated_at := 0
#endregion


#region Public functions
## Whether it has eye height and arm length.
func is_calibrated() -> bool:
	return eye_height > 0.0 and arm_length > 0.0


## Back to "not calibrated".
func clear() -> void:
	eye_height = 0.0
	arm_length = 0.0
	left_arm_length = 0.0
	right_arm_length = 0.0
	arm_span = 0.0
	shoulder_width = 0.0
	calibrated_at = 0
	emit_changed()


## Copies the measurements of [param other].
func copy_from(other: GXDKBodyMeasurements) -> void:
	from_dictionary(other.to_dictionary())


## The measurements in a dictionary (for a [ConfigFile] or JSON).
func to_dictionary() -> Dictionary:
	return {
		"eye_height": eye_height,
		"arm_length": arm_length,
		"left_arm_length": left_arm_length,
		"right_arm_length": right_arm_length,
		"arm_span": arm_span,
		"shoulder_width": shoulder_width,
		"calibrated_at": calibrated_at,
	}


## Reads the measurements from a [method to_dictionary] dictionary; missing keys stay at 0.
func from_dictionary(data: Dictionary) -> void:
	eye_height = float(data.get("eye_height", 0.0))
	arm_length = float(data.get("arm_length", 0.0))
	left_arm_length = float(data.get("left_arm_length", 0.0))
	right_arm_length = float(data.get("right_arm_length", 0.0))
	arm_span = float(data.get("arm_span", 0.0))
	shoulder_width = float(data.get("shoulder_width", 0.0))
	calibrated_at = int(data.get("calibrated_at", 0))
	emit_changed()


## Passes the measurements to [param target] if it can use them and returns whether it did:[br]
## - [GXDKPlayerAvatar]: [member GXDKPlayerAvatar.player_arm_length] and
##   [member GXDKPlayerAvatar.player_eye_height];[br]
## - [GXDKPhysicalMovementHandler]: [member GXDKPhysicalMovementHandler.player_target_eye_height]
##   (it only makes sense playing standing: seated, the game leaves 0 there).[br]
## Without calibration, it leaves 0 in the avatar's properties (it uses its defaults) and does not
## touch the [GXDKPhysicalMovementHandler].
func apply_to(target: Object) -> bool:
	if target is GXDKPlayerAvatar:
		var avatar := target as GXDKPlayerAvatar
		if not is_equal_approx(avatar.player_arm_length, arm_length):
			avatar.player_arm_length = arm_length
		avatar.player_eye_height = eye_height
		return true
	if target is GXDKPhysicalMovementHandler:
		if eye_height > 0.0:
			(target as GXDKPhysicalMovementHandler).player_target_eye_height = eye_height
		return true
	return false
#endregion
